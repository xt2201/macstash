import AppKit
import SwiftUI
import Combine
import MacStashCore

/// Manages multi-display overlay lifecycles across MacBook built-in & all external monitors
@MainActor
public final class ScreenManager: ObservableObject {
    public static let shared = ScreenManager()

    var appState: AppState = AppState.shared
    var instances: [CGDirectDisplayID: ScreenOverlayInstance] = [:]
    var cancellables = Set<AnyCancellable>()

    // Continuous Cursor Tracking & Event Monitors
    var cursorTrackingTimer: Timer?
    var globalMouseMonitor: Any?
    var localMouseMonitor: Any?
    var globalKeyMonitor: Any?
    var localKeyMonitor: Any?

    // Dwell and Hide State
    var pendingDwellCorner: CornerPosition?
    var pendingDwellDisplayID: CGDirectDisplayID?
    var dwellWorkItem: DispatchWorkItem?
    var hideWorkItem: DispatchWorkItem?

    // Right Edge Dwell and Hide State
    var pendingRightEdgeDisplayID: CGDirectDisplayID?
    var rightEdgeDwellWorkItem: DispatchWorkItem?
    var rightEdgeHideWorkItem: DispatchWorkItem?

    // Left Edge Slider Dwell and Hide State
    var pendingLeftSliderDisplayID: CGDirectDisplayID?
    var leftSliderDwellWorkItem: DispatchWorkItem?
    var leftSliderHideWorkItem: DispatchWorkItem?

    var lastMouseEvalTime: TimeInterval = 0

    private init() {}

    public func start(appState: AppState) {
        self.appState = appState
        rebuildInstances()
        observeScreenChanges()
        observeWorkspaceEvents()
        observeStateChanges()
        startCursorTracking()
        setupGlobalHotkeys()
        appState.screenshotShelf.startIfAutoPeekEnabled()
    }

    func observeStateChanges() {
        appState.$isRightSliderActive
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sliderActive in
                guard let self = self else { return }
                for (id, instance) in self.instances {
                    let shouldBeInteractive = sliderActive && (self.appState.activeDisplayID == 0 || self.appState.activeDisplayID == id)
                    instance.setRightEdgeInteractive(shouldBeInteractive)
                }
                self.updateEdgeVisualizerState()
            }
            .store(in: &cancellables)

        appState.$isLeftSliderActive
            .receive(on: DispatchQueue.main)
            .sink { [weak self] sliderActive in
                guard let self = self else { return }
                for (id, instance) in self.instances {
                    let shouldBeInteractive = sliderActive && (self.appState.activeDisplayID == 0 || self.appState.activeDisplayID == id)
                    instance.setLeftSliderInteractive(shouldBeInteractive)
                }
                self.updateEdgeVisualizerState()
            }
            .store(in: &cancellables)

        appState.$cornerDisplayTarget
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.resetAllInstances(reason: .displayConfigurationChange)
            }
            .store(in: &cancellables)
    }

    func observeScreenChanges() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildInstances()
                self?.resetAllInstances(reason: .displayConfigurationChange)
            }
        }
    }

    func observeWorkspaceEvents() {
        let wsCenter = NSWorkspace.shared.notificationCenter

        wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .spaceChange)
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .systemSleep)
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.rebuildInstances()
            }
        }

        wsCenter.addObserver(
            forName: NSWorkspace.sessionDidResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .screenLock)
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSWindow.didEnterFullScreenNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .fullscreenToggle)
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSWindow.didExitFullScreenNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .fullscreenToggle)
            }
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.resetAllInstances(reason: .appDeactivated)
            }
        }
    }

    public func resetAllInstances(reason: ResetReason) {
        AppLogger.hotcorner.debug("Resetting all overlay instances with reason: \(reason.rawValue)")
        dismissActiveDial()
        dismissRightSlider()
        dismissEdgeSlider(edge: .left)
        if !appState.screenshotShelf.isPinnedOpen {
            ScreenshotShelfPanelController.shared.dismissShelf()
        }
        for instance in instances.values {
            instance.resetAllCorners(reason: reason)
        }
    }

    public func rebuildInstances() {
        var activeIDs = Set<CGDirectDisplayID>()

        for screen in NSScreen.screens {
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                continue
            }
            activeIDs.insert(id)

            if let existing = instances[id] {
                existing.updateScreen(screen)
            } else {
                let newInstance = ScreenOverlayInstance(displayID: id, screen: screen, appState: appState)
                instances[id] = newInstance
            }
        }

        // Clean up detached displays
        for (id, instance) in instances where !activeIDs.contains(id) {
            instance.destroyPanels()
            instances.removeValue(forKey: id)
        }
    }

    // MARK: - Cursor Tracking Engine

    func startCursorTracking() {
        cursorTrackingTimer?.invalidate()
        cursorTrackingTimer = nil

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]) { [weak self] event in
            DispatchQueue.main.async { [weak self] in
                self?.evaluateMousePosition(NSEvent.mouseLocation, isClick: event.type == .leftMouseDown)
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]) { [weak self] event in
            self?.evaluateMousePosition(NSEvent.mouseLocation, isClick: event.type == .leftMouseDown)
            return event
        }
        updateWatchdogTimerState()
    }

    func updateWatchdogTimerState() {
        let needsWatchdog = appState.activeCorner != nil
            || appState.isLeftSliderActive
            || appState.isRightSliderActive
            || appState.radialLauncher.isPresented
            || pendingDwellCorner != nil
            || pendingLeftSliderDisplayID != nil
            || pendingRightEdgeDisplayID != nil

        if needsWatchdog {
            guard cursorTrackingTimer == nil else { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.evaluateMousePosition(NSEvent.mouseLocation)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            cursorTrackingTimer = timer
        } else {
            cursorTrackingTimer?.invalidate()
            cursorTrackingTimer = nil
        }
    }

    public func evaluateMousePosition(_ mouseLoc: NSPoint, isClick: Bool = false) {
        guard appState.isEnabled else {
            if appState.activeCorner != nil {
                dismissActiveDial()
            }
            return
        }

        let now = ProcessInfo.processInfo.systemUptime
        if !isClick && !appState.radialLauncher.isPresented {
            if now - lastMouseEvalTime < 0.012 {
                return
            }
        }
        lastMouseEvalTime = now

        let isDragging = (NSEvent.pressedMouseButtons != 0 && !isClick)

        if appState.radialLauncher.isPresented, let launcherFrame = radialLauncherPanel?.frame {
            let movedEnough: Bool = {
                guard let last = lastLauncherMouseLocation else { return true }
                return hypot(mouseLoc.x - last.x, mouseLoc.y - last.y) >= 1.5
            }()
            if movedEnough {
                lastLauncherMouseLocation = mouseLoc
                isLauncherKeyboardDriving = false
                updateRadialLauncherSelection(for: mouseLoc, launcherFrame: launcherFrame, emitHaptics: true)
            }
        }

        updateEdgePanelsInteractivity(mouseLoc: mouseLoc, isDragging: isDragging)

        // 1. Mouse Dragging / Pressed Suppression (only when dial is NOT already active)
        if appState.activeCorner == nil && appState.settings.suppressWhenMousePressed && isDragging {
            cancelPendingDwell()
            return
        }

        // 2. Fullscreen Suppression
        if appState.settings.suppressInFullscreen && NSApplication.shared.currentSystemPresentationOptions.contains(.fullScreen) {
            cancelPendingDwell()
            if appState.activeCorner != nil { dismissActiveDial() }
            return
        }

        // 3. Excluded Applications Suppression
        if let frontApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier {
            if appState.settings.excludedBundleIDs.contains(frontApp) {
                cancelPendingDwell()
                if appState.activeCorner != nil { dismissActiveDial() }
                return
            }
        }

        let screens = NSScreen.screens
        let allFrames = screens.map { $0.frame }
        let dialRadius = appState.settings.dialRadiusPoints
        let sensitivity = max(Defaults.HotCorner.minHitZoneSizePoints, appState.cornerSensitivityRadius)

        // 4. Check Active Dial State (keep alive while hovering dial OR expanded Quick Hub)
        if let activeCorner = appState.activeCorner, let activeInstance = instances[appState.activeDisplayID] {
            let vertex = cornerVertex(for: activeCorner, in: activeInstance.screen.frame)
            let dist = hypot(mouseLoc.x - vertex.x, mouseLoc.y - vertex.y)
            let insideHub = CornerQuickHubController.shared.containsPoint(mouseLoc)
            if dist <= dialRadius + 25 || insideHub {
                hideWorkItem?.cancel()
                hideWorkItem = nil
                activeInstance.setMouseInteractive(true, for: activeCorner)
            } else {
                if isClick {
                    dismissActiveDial()
                    return
                }
                if CornerQuickHubController.shared.isPresented {
                    // Keep hub open until the user explicitly clicks outside, presses Esc, or clicks Close
                    hideWorkItem?.cancel()
                    hideWorkItem = nil
                } else if hideWorkItem == nil {
                    scheduleHideTimer(delay: appState.settings.cornerHideDelaySeconds)
                }
            }
            return
        }

        // Outside Click Handling for Transient Panels (Edge Slider, Cursor Palette, Radial Launcher)
        if isClick {
            if appState.radialLauncher.isPresented, let launcherFrame = radialLauncherPanel?.frame {
                let center = CGPoint(x: launcherFrame.midX, y: launcherFrame.midY)
                let dist = hypot(mouseLoc.x - center.x, mouseLoc.y - center.y)
                if dist > appState.radialLauncher.config.wheelRadiusPoints + 24.0 {
                    dismissRadialLauncher()
                }
            }

            if appState.isCursorPalettePresented, let paletteFrame = cursorPalettePanel?.frame {
                if !CornerGeometry.rectContains(paletteFrame, mouseLoc) {
                    dismissCursorPalette()
                }
            }

            if appState.screenshotShelf.isPresented && !appState.screenshotShelf.isPinnedOpen {
                if !ScreenshotShelfPanelController.shared.containsScreenPoint(mouseLoc) {
                    ScreenshotShelfPanelController.shared.dismissShelf()
                }
            }

            for edge in [EdgePosition.right, EdgePosition.left] {
                let isActive = edge == .left ? appState.isLeftSliderActive : appState.isRightSliderActive
                guard isActive else { continue }
                let clickedInsideSlider = instances.values.contains { $0.isPointInActiveSlider(mouseLoc, for: edge) }
                if !clickedInsideSlider {
                    dismissEdgeSlider(edge: edge)
                }
            }
        }

        // 5. Check Hot Corner Dwell (when no dial is active)
        if appState.isCornerDialsEnabled {
            var foundCandidate = false
            for screen in screens {
                guard let sDisplayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
                    continue
                }
                guard shouldEnableCorners(on: screen, displayID: sDisplayID) else {
                    continue
                }
                for corner in CornerPosition.allCases {
                    guard appState.settings.cornerEnabled[corner] == true && appState.action(for: corner) != .none else {
                        continue
                    }
                    if appState.settings.onlyOuterCorners {
                        guard CornerGeometry.isOuterCorner(corner: corner, of: screen.frame, in: allFrames) else {
                            continue
                        }
                    }
                    let vertex = cornerVertex(for: corner, in: screen.frame)
                    let dist = hypot(mouseLoc.x - vertex.x, mouseLoc.y - vertex.y)
                    let hitDistance = isClick ? max(sensitivity, 35.0) : sensitivity
                    if dist <= hitDistance {
                        foundCandidate = true
                        if isClick {
                            cancelPendingDwell()
                            activateDial(corner: corner, displayID: sDisplayID)
                        } else if pendingDwellCorner == corner && pendingDwellDisplayID == sDisplayID {
                            // Already pending
                        } else {
                            scheduleDwellTimer(corner: corner, displayID: sDisplayID, screenFrame: screen.frame)
                        }
                        break
                    }
                }
                if foundCandidate { break }
            }
            if !foundCandidate {
                cancelPendingDwell()
            }
        }
    }


    var cursorPalettePanel: MacStashInteractivePanel?
    var paletteObserver: AnyCancellable?
    var radialLauncherPanel: MacStashInteractivePanel?
    var radialLauncherObserver: AnyCancellable?
    var isRadialLauncherHoldActive: Bool = false
    var wasLauncherModifierComboHeld: Bool = false
    var launcherModifierCooldownSuppress: Bool = false
    var lastLauncherMouseLocation: NSPoint? = nil
    var isLauncherKeyboardDriving: Bool = false
}
