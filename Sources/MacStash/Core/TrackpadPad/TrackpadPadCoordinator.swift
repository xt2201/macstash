import AppKit
import Combine
import Foundation
import MacStashCore

@MainActor
public final class TrackpadPadCoordinator: ObservableObject {
    public static let shared = TrackpadPadCoordinator()

    @Published public private(set) var isHUDVisible: Bool = false
    @Published public private(set) var activeMode: TrackpadPadMode = .idle
    @Published public private(set) var highlightedZone: TrackpadZone? = nil
    @Published public private(set) var activeContacts: [TrackpadContact] = []
    @Published public private(set) var currentStrokePoints: [TrackpadPoint] = []
    @Published public private(set) var leftSliderValue: Double = 0.5
    @Published public private(set) var rightSliderValue: Double = 0.5
    @Published public private(set) var bottomBarValue: Double = 0.0
    @Published public private(set) var feedbackBadge: TrackpadPadActionExecutor.ExecutionFeedback? = nil
    @Published public private(set) var activeProfile: TrackpadPadProfile = .defaultGeneral
    @Published public private(set) var connectedDeviceCount: Int = 0
    @Published public private(set) var hasExternalTrackpad: Bool = false
    @Published public private(set) var isMultitouchAvailable: Bool = false
    @Published public private(set) var isMultitouchHealthy: Bool = true
    @Published public private(set) var isEventTapActive: Bool = false
    @Published public private(set) var isTriggerHeld: Bool = false

    /// Used by the Settings 3-sample gesture trainer to capture strokes directly from the physical trackpad
    /// strictly while the activation modifier is held (never hijacking ordinary mouse drags).
    public var isCapturingTrainingStroke: Bool = false
    public var onTrainingStrokeCaptured: (([TrackpadPoint]) -> Void)?
    public var onTrainingStrokeLiveUpdated: (([TrackpadPoint]) -> Void)?

    private let bridge = MultitouchBridge()
    private let interceptor = TrackpadEventInterceptor()
    private let executor = TrackpadPadActionExecutor()
    private let hudController = TrackpadPadHUDController()
    private var stateMachine = TrackpadPadStateMachine()
    private var preparedGestureLibrary = PreparedGestureLibrary(templates: TrackpadPadProfile.defaultGeneral.gestures)

    private weak var appState: AppState?
    private var cancellables = Set<AnyCancellable>()
    private var feedbackClearWorkItem: DispatchWorkItem?
    private var trainingStrokeBuffer: [TrackpadPoint] = []
    private var trainingFingerID: Int32?
    private var wakeObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var isStarted: Bool = false

    private init() {}

    public func start(appState: AppState) {
        self.appState = appState
        guard !isStarted else {
            applyCurrentSettings()
            return
        }
        isStarted = true

        bridge.onFastPathTouchStateChanged = { _, activeCount, hasMakeTouch in
            TrackpadInterceptorFastState.shared.setFastPathTouchState(activeCount: activeCount, hasMakeTouch: hasMakeTouch)
        }
        bridge.onFrame = { [weak self] frame in
            self?.handleTouchFrame(frame)
        }
        bridge.onStatusChanged = { [weak self] in
            self?.syncHardwareStatus()
        }

        interceptor.onModifierChanged = { [weak self] held, unexpected, uptime in
            self?.handleModifierChanged(held: held, unexpected: unexpected, uptime: uptime)
        }
        interceptor.onKeyDownWhileHeld = { [weak self] keyCode in
            self?.handleKeyDownWhileHeld(keyCode: keyCode)
        }
        interceptor.onStatusChanged = { [weak self] in
            self?.syncHardwareStatus()
        }

        struct SettingsSnapshot: Equatable {
            let appEnabled: Bool
            let padEnabled: Bool
            let config: TrackpadPadConfig
        }

        appState.$settings
            .map { SettingsSnapshot(appEnabled: $0.isEnabled, padEnabled: $0.isTrackpadPadEnabled, config: $0.trackpadPadConfig) }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyCurrentSettings()
            }
            .store(in: &cancellables)

        AppProfileManager.shared.$currentBundleId
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] bundleID in
                self?.refreshActiveProfile(bundleID: bundleID)
            }
            .store(in: &cancellables)

        SystemPermissionService.shared.$isAccessibilityGranted
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] granted in
                guard let self, granted else { return }
                self.applyCurrentSettings()
            }
            .store(in: &cancellables)

        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.forceReset()
            }
        }

        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.forceReset()
                DispatchQueue.main.asyncAfter(deadline: .now() + Defaults.TrackpadPad.wakeReconnectDelaySeconds) { [weak self] in
                    guard let self else { return }
                    if self.isEffectivelyEnabled {
                        self.bridge.reconnectDevices()
                        self.interceptor.ensureTapAlive()
                    }
                }
            }
        }

        refreshActiveProfile(bundleID: AppProfileManager.shared.currentBundleId)
        applyCurrentSettings()
        syncHardwareStatus()
    }

    public func shutdown() {
        forceReset()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        if let sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(sleepObserver)
            self.sleepObserver = nil
        }
        hudController.hide(animated: false)
        interceptor.stop()
        bridge.shutdownForTermination()
        isStarted = false
    }

    public func reconnectHardware() {
        bridge.reconnectDevices()
        if isEffectivelyEnabled {
            interceptor.ensureTapAlive()
        }
        syncHardwareStatus()
    }

    public func forceReset() {
        guard let appState else { return }
        let config = appState.settings.trackpadPadConfig
        let effects = stateMachine.handle(
            .forceReset,
            layout: config.layout,
            buttonCount: max(1, activeProfile.topButtons.count),
            sliderMode: config.sliderMode
        )
        applyEffects(effects, appState: appState)
        activeContacts.removeAll()
        currentStrokePoints.removeAll()
        trainingStrokeBuffer.removeAll()
        trainingFingerID = nil
        interceptor.setPointerSuppressed(false)
    }

    private var isEffectivelyEnabled: Bool {
        guard let appState else { return false }
        return appState.settings.isEnabled && appState.settings.isTrackpadPadEnabled
    }

    private func applyCurrentSettings() {
        guard let appState else { return }
        let enabled = isEffectivelyEnabled
        let config = appState.settings.trackpadPadConfig
        refreshActiveProfile(bundleID: AppProfileManager.shared.currentBundleId)

        interceptor.configure(isEnabled: enabled, triggerModifier: config.triggerModifier)

        if enabled {
            bridge.start()
            _ = interceptor.start()
        } else {
            forceReset()
            bridge.stop()
            interceptor.stop()
        }
        syncHardwareStatus()
    }

    private func refreshActiveProfile(bundleID: String) {
        guard let appState else { return }
        let next = appState.settings.trackpadPadConfig.resolvedProfile(forBundleID: bundleID)
        if activeProfile != next {
            activeProfile = next
            preparedGestureLibrary = PreparedGestureLibrary(templates: next.gestures)
        }
    }

    private func syncHardwareStatus() {
        connectedDeviceCount = bridge.connectedDeviceCount
        hasExternalTrackpad = bridge.hasExternalTrackpad
        isMultitouchAvailable = bridge.isAvailable
        isMultitouchHealthy = bridge.isHealthy
        isEventTapActive = interceptor.isTapActive
    }

    private func handleModifierChanged(held: Bool, unexpected: Bool, uptime: TimeInterval) {
        guard let appState else { return }
        isTriggerHeld = held && !unexpected
        if !held {
            let hadTrainingStroke = trainingFingerID != nil || !trainingStrokeBuffer.isEmpty
            trainingStrokeBuffer.removeAll()
            trainingFingerID = nil
            if isCapturingTrainingStroke {
                interceptor.setPointerSuppressed(false)
                if hadTrainingStroke {
                    onTrainingStrokeLiveUpdated?([])
                }
            }
        }
        let previousMode = stateMachine.mode
        let config = appState.settings.trackpadPadConfig

        if held && previousMode == .idle && !unexpected {
            syncLiveSliderValues(from: appState)
        }

        let effects = stateMachine.handle(
            .modifierChanged(isTriggerHeld: held, hasUnexpectedModifiers: unexpected, uptime: uptime),
            layout: config.layout,
            buttonCount: max(1, activeProfile.topButtons.count),
            sliderMode: config.sliderMode,
            activationDelaySeconds: config.activationDelaySeconds
        )
        applyEffects(effects, appState: appState)
    }

    private func handleKeyDownWhileHeld(keyCode: UInt16) {
        guard let appState else { return }
        let config = appState.settings.trackpadPadConfig
        let effects = stateMachine.handle(
            .keyDownWhileModifierHeld(keyCode: keyCode),
            layout: config.layout,
            buttonCount: max(1, activeProfile.topButtons.count),
            sliderMode: config.sliderMode
        )
        applyEffects(effects, appState: appState)
    }

    private func handleTouchFrame(_ frame: TrackpadFrame) {
        guard let appState else { return }

        if isCapturingTrainingStroke {
            // Only route raw trackpad contacts to the trainer while the activation modifier is held.
            // Without the modifier, ordinary pointer movement and clicks must pass through untouched.
            if isTriggerHeld && activeMode.isHUDActive {
                handleTrainingFrame(frame)
            }
            return
        }

        let active = frame.activeContacts
        if activeMode.isHUDActive || !activeContacts.isEmpty {
            activeContacts = active
        }

        let config = appState.settings.trackpadPadConfig
        let effects = stateMachine.handle(
            .touchFrame(
                frame: frame,
                uptime: ProcessInfo.processInfo.systemUptime,
                currentLeftValue: leftSliderValue,
                currentRightValue: rightSliderValue,
                currentBottomValue: bottomBarValue
            ),
            layout: config.layout,
            buttonCount: max(1, activeProfile.topButtons.count),
            sliderMode: config.sliderMode,
            activationDelaySeconds: config.activationDelaySeconds
        )
        applyEffects(effects, appState: appState)
    }

    private func handleTrainingFrame(_ frame: TrackpadFrame) {
        let active = frame.activeContacts
        if let fingerID = trainingFingerID {
            if let contact = active.first(where: { $0.id == fingerID }) {
                if let last = trainingStrokeBuffer.last {
                    if contact.position.distance(to: last) >= 0.004 {
                        trainingStrokeBuffer.append(contact.position)
                        onTrainingStrokeLiveUpdated?(trainingStrokeBuffer)
                    }
                } else {
                    trainingStrokeBuffer.append(contact.position)
                    onTrainingStrokeLiveUpdated?(trainingStrokeBuffer)
                }
            } else {
                let finished = trainingStrokeBuffer
                trainingStrokeBuffer.removeAll()
                trainingFingerID = nil
                interceptor.setPointerSuppressed(false)
                if UnistrokeRecognizer.isValidStroke(finished) {
                    onTrainingStrokeCaptured?(finished)
                } else {
                    onTrainingStrokeLiveUpdated?([])
                }
            }
        } else if active.count == 1, let first = active.first, first.state == .makeTouch {
            trainingFingerID = first.id
            trainingStrokeBuffer = [first.position]
            interceptor.setPointerSuppressed(true)
            onTrainingStrokeLiveUpdated?(trainingStrokeBuffer)
        }
    }

    private func syncLiveSliderValues(from appState: AppState) {
        let displayID = activeDisplayIDUnderCursor()
        leftSliderValue = appState.getValue(for: activeProfile.leftSliderAction, displayID: displayID)
        rightSliderValue = appState.getValue(for: activeProfile.rightSliderAction, displayID: displayID)
        if activeProfile.bottomBarAction == .mediaScrub {
            bottomBarValue = Double(NowPlayingManager.shared.progressFraction)
        } else if activeProfile.bottomBarAction == .keyboardBrightness {
            bottomBarValue = appState.getValue(for: .keyboardBrightness)
        }
    }

    private func activeDisplayIDUnderCursor() -> CGDirectDisplayID {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main
        if let num = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return CGDirectDisplayID(num.uint32Value)
        }
        return CGMainDisplayID()
    }

    private func applyEffects(_ effects: [TrackpadPadEffect], appState: AppState) {
        activeMode = stateMachine.mode
        let config = appState.settings.trackpadPadConfig
        let displayID = activeDisplayIDUnderCursor()

        for effect in effects {
            switch effect {
            case .hudVisibilityChanged(let visible):
                if visible && config.showHUD && !isCapturingTrainingStroke {
                    isHUDVisible = true
                    hudController.show(coordinator: self, appState: appState)
                } else {
                    isHUDVisible = false
                    activeContacts.removeAll()
                    hudController.hide(animated: !(appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion))
                }

            case .pointerSuppressionChanged(let suppressed):
                interceptor.setPointerSuppressed(suppressed)

            case .highlightZone(let zone):
                highlightedZone = zone

            case .triggerButton(let index):
                guard activeProfile.topButtons.indices.contains(index) else { continue }
                let slot = activeProfile.topButtons[index]
                if let fb = executor.execute(slot.action, appState: appState) {
                    showFeedback(fb)
                }

            case .updateLeftSlider(let value):
                leftSliderValue = value
                appState.setValue(for: activeProfile.leftSliderAction, value: value, displayID: displayID)

            case .updateRightSlider(let value):
                rightSliderValue = value
                appState.setValue(for: activeProfile.rightSliderAction, value: value, displayID: displayID)

            case .updateBottomBar(let value, let stepDelta):
                bottomBarValue = value
                executor.executeBottomBar(
                    action: activeProfile.bottomBarAction,
                    value: value,
                    stepDelta: stepDelta,
                    appState: appState
                )

            case .strokeUpdated(let points):
                currentStrokePoints = points

            case .evaluateStroke(let points):
                evaluateGestureStroke(points, appState: appState)

            case .hapticTick:
                emitHaptic(kind: .tick, appState: appState)

            case .hapticBoundary:
                emitHaptic(kind: .boundary, appState: appState)

            case .hapticConfirm:
                emitHaptic(kind: .confirm, appState: appState)
            }
        }
    }

    private func evaluateGestureStroke(_ points: [TrackpadPoint], appState: AppState) {
        let minConfidence = appState.settings.trackpadPadConfig.gestureMinConfidence
        guard let match = UnistrokeRecognizer.recognize(
            stroke: points,
            prepared: preparedGestureLibrary,
            minConfidence: minConfidence
        ) else {
            let isVi = LocalizationService.shared.effectiveLanguage == "vi"
            showFeedback(
                TrackpadPadActionExecutor.ExecutionFeedback(
                    title: isVi ? "Chưa khớp hình mẫu" : "Shape not matched",
                    symbolName: "questionmark.circle",
                    tintHex: "#8E8E93"
                )
            )
            return
        }

        emitHaptic(kind: .confirm, appState: appState)
        if let fb = executor.execute(match.template.action, appState: appState) {
            let pct = Int((match.confidence * 100.0).rounded())
            showFeedback(
                TrackpadPadActionExecutor.ExecutionFeedback(
                    title: "\(match.template.name) (\(pct)%)",
                    symbolName: match.template.symbolName,
                    tintHex: fb.tintHex
                )
            )
        }
    }

    private enum HapticKind {
        case tick, boundary, confirm
    }

    private func emitHaptic(kind: HapticKind, appState: AppState) {
        guard appState.settings.trackpadPadConfig.hapticDetentsEnabled else { return }
        let intensity = appState.effectiveHapticIntensity
        guard intensity != .off else { return }

        if kind == .tick && bridge.triggerActuatorTap(strong: false) {
            return
        }
        if kind == .boundary && bridge.triggerActuatorTap(strong: true) {
            return
        }
        switch kind {
        case .tick:
            HapticManager.shared.performDetentTick(intensity: intensity)
        case .boundary:
            HapticManager.shared.performBoundaryClick(intensity: intensity)
        case .confirm:
            HapticManager.shared.performConfirmationPulse(intensity: intensity)
        }
    }

    private func showFeedback(_ feedback: TrackpadPadActionExecutor.ExecutionFeedback) {
        feedbackClearWorkItem?.cancel()
        feedbackBadge = feedback
        let work = DispatchWorkItem { [weak self] in
            self?.feedbackBadge = nil
        }
        feedbackClearWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Defaults.TrackpadPad.hudFeedbackDisplaySeconds, execute: work)
    }
}
