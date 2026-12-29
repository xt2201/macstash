import AppKit
import SwiftUI
import Combine
import MacStashCore

/// Manages multi-display overlay lifecycles across MacBook built-in & all external monitors
@MainActor
public final class ScreenManager: ObservableObject {
    public static let shared = ScreenManager()

    private var appState: AppState = AppState.shared
    private var instances: [CGDirectDisplayID: ScreenOverlayInstance] = [:]
    private var cancellables = Set<AnyCancellable>()

    // Continuous Cursor Tracking & Event Monitors
    private var cursorTrackingTimer: Timer?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?

    // Dwell and Hide State
    private var pendingDwellCorner: CornerPosition?
    private var pendingDwellDisplayID: CGDirectDisplayID?
    private var dwellWorkItem: DispatchWorkItem?
    private var hideWorkItem: DispatchWorkItem?

    // Right Edge Dwell and Hide State
    private var pendingRightEdgeDisplayID: CGDirectDisplayID?
    private var rightEdgeDwellWorkItem: DispatchWorkItem?
    private var rightEdgeHideWorkItem: DispatchWorkItem?

    // Left Edge Slider Dwell and Hide State
    private var pendingLeftSliderDisplayID: CGDirectDisplayID?
    private var leftSliderDwellWorkItem: DispatchWorkItem?
    private var leftSliderHideWorkItem: DispatchWorkItem?

    private var lastMouseEvalTime: TimeInterval = 0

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

    private func observeStateChanges() {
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

    private func observeScreenChanges() {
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

    private func observeWorkspaceEvents() {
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

    private func startCursorTracking() {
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

    private func updateWatchdogTimerState() {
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

    // MARK: - Edge Panels Interactivity & Gestures

    public func shouldEnableCorners(on screen: NSScreen, displayID: CGDirectDisplayID) -> Bool {
        let isBuiltIn = CGDisplayIsBuiltin(displayID) != 0
        switch appState.settings.cornerDisplayTarget {
        case .builtIn:
            let hasBuiltIn = NSScreen.screens.contains { s in
                guard let id = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else { return false }
                return CGDisplayIsBuiltin(id) != 0
            }
            if hasBuiltIn {
                return isBuiltIn
            } else {
                return screen == NSScreen.main || screen == NSScreen.screens.first
            }
        case .external:
            return !isBuiltIn
        case .all:
            return true
        }
    }

    private func updateEdgePanelsInteractivity(mouseLoc: NSPoint, isDragging: Bool) {
        guard appState.isEnabled else { return }

        // Mutual exclusion: never open or keep Edge Sliders overlapping an active Corner Dial or Quick Hub
        if appState.activeCorner != nil || CornerQuickHubController.shared.isPresented {
            cancelPendingEdgeDwell(edge: .left)
            cancelPendingEdgeDwell(edge: .right)
            if appState.isLeftSliderActive { dismissEdgeSlider(edge: .left) }
            if appState.isRightSliderActive { dismissEdgeSlider(edge: .right) }
            for instance in instances.values {
                instance.setEdgeInteractive(false, for: .left)
                instance.setEdgeInteractive(false, for: .right)
            }
            return
        }

        // Edge Slider Interactivity (Dual Edge Sliders)
        if appState.isEdgeSlidersEnabled {
            let allFrames = NSScreen.screens.map { $0.frame }
            let placement = appState.settings.edgeSliderPlacement

            for targetEdge in [EdgePosition.left, EdgePosition.right] {
                let isAllowed = (placement == .both)
                    || (targetEdge == .left && placement == .left)
                    || (targetEdge == .right && placement == .right)
                let action = targetEdge == .left ? appState.activeProfile.leftEdgeAction : appState.activeProfile.rightEdgeAction

                guard isAllowed && action != .none else {
                    cancelPendingEdgeDwell(edge: targetEdge)
                    for instance in instances.values {
                        instance.setEdgeInteractive(false, for: targetEdge)
                    }
                    continue
                }

                let isActive = targetEdge == .left ? appState.isLeftSliderActive : appState.isRightSliderActive
                if isActive {
                    var isInsideActiveSlider = false
                    for (id, instance) in instances {
                        guard appState.activeDisplayID == 0 || appState.activeDisplayID == id else {
                            instance.setEdgeInteractive(false, for: targetEdge)
                            continue
                        }
                        if instance.isPointInActiveSlider(mouseLoc, for: targetEdge) {
                            isInsideActiveSlider = true
                            cancelEdgeHideTimer(edge: targetEdge)
                            instance.setEdgeInteractive(true, for: targetEdge)
                            break
                        }
                    }
                    if !isInsideActiveSlider {
                        if isDragging || NowPlayingManager.shared.isInteractiveScrubbing {
                            cancelEdgeHideTimer(edge: targetEdge)
                        } else {
                            // Release mouse interception right away outside active bar so background app controls work immediately
                            for instance in instances.values {
                                instance.setEdgeInteractive(false, for: targetEdge)
                            }
                            scheduleEdgeHideTimer(edge: targetEdge)
                        }
                    }
                } else {
                    var candidateInstance: ScreenOverlayInstance?
                    var candidateFrame: NSRect = .zero
                    var candidateSliderRect: NSRect = .zero

                    for instance in instances.values {
                        let frame = instance.screen.frame
                        let isOuterEdge: Bool
                        if appState.settings.onlyOuterCorners {
                            isOuterEdge = targetEdge == .left
                                ? CornerGeometry.isOuterLeftEdge(screen: frame, in: allFrames)
                                : CornerGeometry.isOuterRightEdge(screen: frame, in: allFrames)
                        } else {
                            isOuterEdge = true
                        }

                        guard isOuterEdge else {
                            instance.setEdgeInteractive(false, for: targetEdge)
                            continue
                        }

                        let sRect = instance.sliderRect(for: targetEdge, in: frame)
                        let isAtEdgeX = targetEdge == .left
                            ? (mouseLoc.x <= (frame.minX + 2.5) && mouseLoc.x >= (frame.minX - 1.0))
                            : (mouseLoc.x >= (frame.maxX - 2.5) && mouseLoc.x <= (frame.maxX + 1.0))
                        let isWithinEdgeY = mouseLoc.y >= sRect.minY && mouseLoc.y <= sRect.maxY

                        if isAtEdgeX && isWithinEdgeY {
                            candidateInstance = instance
                            candidateFrame = frame
                            candidateSliderRect = sRect
                            break
                        } else {
                            instance.setEdgeInteractive(false, for: targetEdge)
                        }
                    }

                    if let candidate = candidateInstance {
                        scheduleEdgeDwellTimer(edge: targetEdge, displayID: candidate.displayID, screenFrame: candidateFrame, verticalRange: candidateSliderRect)
                    } else {
                        cancelPendingEdgeDwell(edge: targetEdge)
                    }
                }
            }
        } else {
            cancelPendingEdgeDwell(edge: .left)
            cancelPendingEdgeDwell(edge: .right)
            for instance in instances.values {
                instance.setEdgeInteractive(false, for: .left)
                instance.setEdgeInteractive(false, for: .right)
            }
        }
    }

    public func scheduleEdgeDwellTimer(edge: EdgePosition, displayID: CGDirectDisplayID, screenFrame: NSRect, verticalRange: NSRect) {
        if edge == .left {
            if pendingLeftSliderDisplayID == displayID { return }
            cancelPendingEdgeDwell(edge: .left)
            pendingLeftSliderDisplayID = displayID
        } else {
            if pendingRightEdgeDisplayID == displayID { return }
            cancelPendingEdgeDwell(edge: .right)
            pendingRightEdgeDisplayID = displayID
        }

        let delay = max(0.15, appState.cornerDwellDelay)
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if edge == .left {
                    guard self.pendingLeftSliderDisplayID == displayID else { return }
                } else {
                    guard self.pendingRightEdgeDisplayID == displayID else { return }
                }

                let cur = NSEvent.mouseLocation
                let matchesEdge = CornerGeometry.isCursorAtVerticalEdge(
                    point: cur,
                    screenFrame: screenFrame,
                    verticalRange: verticalRange,
                    edge: edge
                )
                if matchesEdge {
                    self.appState.syncHardwareState(force: true)
                    self.appState.activeDisplayID = displayID
                    if edge == .left {
                        self.appState.isLeftSliderActive = true
                    } else {
                        self.appState.isRightSliderActive = true
                    }
                    for (id, inst) in self.instances {
                        inst.setEdgeInteractive(id == displayID, for: edge)
                    }
                    HapticManager.shared.performDetentTick(intensity: self.appState.effectiveHapticIntensity)
                }
                if edge == .left {
                    self.pendingLeftSliderDisplayID = nil
                } else {
                    self.pendingRightEdgeDisplayID = nil
                }
                self.updateWatchdogTimerState()
            }
        }

        if edge == .left {
            self.leftSliderDwellWorkItem = item
        } else {
            self.rightEdgeDwellWorkItem = item
        }
        updateWatchdogTimerState()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    public func cancelPendingEdgeDwell(edge: EdgePosition) {
        if edge == .left {
            leftSliderDwellWorkItem?.cancel()
            leftSliderDwellWorkItem = nil
            pendingLeftSliderDisplayID = nil
        } else {
            rightEdgeDwellWorkItem?.cancel()
            rightEdgeDwellWorkItem = nil
            pendingRightEdgeDisplayID = nil
        }
        updateWatchdogTimerState()
    }

    public func scheduleEdgeHideTimer(edge: EdgePosition) {
        if edge == .left {
            guard leftSliderHideWorkItem == nil else { return }
        } else {
            guard rightEdgeHideWorkItem == nil else { return }
        }

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                let cur = NSEvent.mouseLocation
                var stillInside = false
                for (id, instance) in self.instances {
                    if self.appState.activeDisplayID != 0 && self.appState.activeDisplayID != id {
                        continue
                    }
                    if instance.isPointInActiveSlider(cur, for: edge) {
                        stillInside = true
                        break
                    }
                }
                if !stillInside && NSEvent.pressedMouseButtons == 0 && !NowPlayingManager.shared.isInteractiveScrubbing {
                    self.dismissEdgeSlider(edge: edge)
                }
                if edge == .left {
                    self.leftSliderHideWorkItem = nil
                } else {
                    self.rightEdgeHideWorkItem = nil
                }
            }
        }

        if edge == .left {
            leftSliderHideWorkItem = item
        } else {
            rightEdgeHideWorkItem = item
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: item)
    }

    public func cancelEdgeHideTimer(edge: EdgePosition) {
        if edge == .left {
            leftSliderHideWorkItem?.cancel()
            leftSliderHideWorkItem = nil
        } else {
            rightEdgeHideWorkItem?.cancel()
            rightEdgeHideWorkItem = nil
        }
    }

    public func dismissEdgeSlider(edge: EdgePosition) {
        cancelPendingEdgeDwell(edge: edge)
        cancelEdgeHideTimer(edge: edge)
        if edge == .left {
            appState.isLeftSliderActive = false
        } else {
            appState.isRightSliderActive = false
        }
        updateWatchdogTimerState()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self = self else { return }
            let stillActive = edge == .left ? self.appState.isLeftSliderActive : self.appState.isRightSliderActive
            guard !stillActive else { return }
            if !self.appState.isLeftSliderActive && !self.appState.isRightSliderActive {
                self.appState.activeDisplayID = 0
            }
            for instance in self.instances.values {
                instance.setEdgeInteractive(false, for: edge)
            }
        }
    }

    public func scheduleRightEdgeHideTimer() {
        scheduleEdgeHideTimer(edge: .right)
    }

    public func dismissRightSlider() {
        dismissEdgeSlider(edge: .right)
    }

    public func reconfigureOverlays() {
        for instance in instances.values {
            instance.repositionPanels()
        }
    }

    private func scheduleDwellTimer(corner: CornerPosition, displayID: CGDirectDisplayID, screenFrame: NSRect) {
        cancelPendingDwell()
        pendingDwellCorner = corner
        pendingDwellDisplayID = displayID

        let delay = appState.cornerDwellDelay
        if delay <= 0 {
            activateDial(corner: corner, displayID: displayID)
            return
        }

        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                guard self.pendingDwellCorner == corner && self.pendingDwellDisplayID == displayID else { return }
                let cur = NSEvent.mouseLocation
                let v = self.cornerVertex(for: corner, in: screenFrame)
                let dist = hypot(cur.x - v.x, cur.y - v.y)
                let sensitivity = max(Defaults.HotCorner.minHitZoneSizePoints, self.appState.cornerSensitivityRadius)
                if dist <= sensitivity {
                    self.activateDial(corner: corner, displayID: displayID)
                }
                self.pendingDwellCorner = nil
                self.pendingDwellDisplayID = nil
                self.updateWatchdogTimerState()
            }
        }
        self.dwellWorkItem = item
        updateWatchdogTimerState()
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func cancelPendingDwell() {
        dwellWorkItem?.cancel()
        dwellWorkItem = nil
        pendingDwellCorner = nil
        pendingDwellDisplayID = nil
        updateWatchdogTimerState()
    }

    public func keepDialActive() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
    }

    private func scheduleHideTimer(delay: TimeInterval) {
        hideWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.dismissActiveDial()
            }
        }
        self.hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    public func activateDial(corner: CornerPosition, displayID: CGDirectDisplayID) {
        AppLogger.hotcorner.info("Activating corner dial at \(corner.rawValue) on display \(displayID)")
        // Dismiss any active Edge Slider so it never overlaps the Corner Dial or Quick Hub
        if appState.isLeftSliderActive { dismissEdgeSlider(edge: .left) }
        if appState.isRightSliderActive { dismissEdgeSlider(edge: .right) }
        appState.syncHardwareState(force: true)
        let action = appState.action(for: corner)
        if action == .mediaPlayback || action == .volume {
            NowPlayingManager.shared.syncNow(force: true)
        }
        appState.activeCorner = corner
        appState.activeDisplayID = displayID
        instances[displayID]?.setMouseInteractive(true, for: corner)
        appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        appState.sound.playTick(enabled: appState.isSoundEnabled, volume: appState.soundVolume)
        updateWatchdogTimerState()
    }

    public func dismissActiveDial() {
        hideWorkItem?.cancel()
        hideWorkItem = nil
        cancelPendingDwell()
        CornerQuickHubController.shared.dismiss()
        appState.activeCorner = nil
        if !appState.isLeftSliderActive && !appState.isRightSliderActive {
            appState.activeDisplayID = 0
        }
        for instance in instances.values {
            for c in CornerPosition.allCases {
                instance.setMouseInteractive(false, for: c)
            }
        }
        updateWatchdogTimerState()
    }

    public func toggleQuickHub(_ kind: CornerQuickHubKind, corner: CornerPosition, displayID: CGDirectDisplayID) {
        guard let screen = instances[displayID]?.screen ?? NSScreen.main else { return }
        if appState.isLeftSliderActive { dismissEdgeSlider(edge: .left) }
        if appState.isRightSliderActive { dismissEdgeSlider(edge: .right) }
        hideWorkItem?.cancel()
        hideWorkItem = nil
        CornerQuickHubController.shared.toggle(
            kind: kind,
            corner: corner,
            displayID: displayID,
            screen: screen,
            appState: appState
        )
    }

    public func handleCenterHubPrimaryClick(action: ControlAction, corner: CornerPosition, displayID: CGDirectDisplayID) {
        switch CornerQuickHubPolicy.primaryClickBehavior(for: action) {
        case .toggleMute:
            appState.audio.toggleMute()
            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            appState.sound.playAccent(enabled: appState.isSoundEnabled)
        case .toggleBlackout:
            appState.toggleBlackout(for: displayID)
        case .togglePlayPause:
            appState.nowPlaying.togglePlayPause()
            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            appState.sound.playAccent(enabled: appState.isSoundEnabled)
        case .togglePomodoro:
            appState.togglePomodoro()
        case .toggleKeepAwake:
            appState.keepAwake.toggle(defaultMinutes: appState.settings.keepAwakeDefaultMinutes)
            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            appState.sound.playAccent(enabled: appState.isSoundEnabled)
        case .toggleKeyboardBacklight:
            appState.toggleAction(.keyboardBrightness, displayID: displayID)
        case .none:
            break
        }
    }

    public func handleCenterHubSecondaryClick(action: ControlAction, corner: CornerPosition, displayID: CGDirectDisplayID) {
        if let kind = CornerQuickHubPolicy.quickHubKind(for: action) {
            toggleQuickHub(kind, corner: corner, displayID: displayID)
        }
    }

    public func cornerVertex(for corner: CornerPosition, in frame: NSRect) -> CGPoint {
        switch corner {
        case .topLeft:
            return CGPoint(x: frame.minX, y: frame.maxY)
        case .topRight:
            return CGPoint(x: frame.maxX, y: frame.maxY)
        case .bottomLeft:
            return CGPoint(x: frame.minX, y: frame.minY)
        case .bottomRight:
            return CGPoint(x: frame.maxX, y: frame.minY)
        }
    }

    // MARK: - Global Hotkeys

    private func setupGlobalHotkeys() {
        syncGlobalHotKeys()

        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalOrLocalKeyEvent(event)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalOrLocalKeyEvent(event)
            }
            return event
        }
    }

    /// Registers zero-permission system-wide Carbon hotkeys so shortcuts like `Option+S`
    /// work without Accessibility prompts and consume the keystroke (never typing `ß`).
    public func syncGlobalHotKeys() {
        let s = appState.settings
        guard s.isEnabled else {
            GlobalHotKeyService.shared.unregisterAll()
            return
        }

        var bindings: [GlobalHotKeyService.Binding] = []

        if s.isScreenshotShelfEnabled, s.screenshotShelfConfig.isEnabled, !s.screenshotShelfShortcut.isEmpty {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "screenshotShelf",
                    numericID: 1,
                    shortcut: s.screenshotShelfShortcut
                ) {
                    ScreenshotShelfPanelController.shared.toggleAtCursor()
                }
            )
        }

        if s.isRadialLauncherEnabled, !s.radialLauncherShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.radialLauncherShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "radialLauncher",
                    numericID: 2,
                    shortcut: s.radialLauncherShortcut
                ) { [weak self] in
                    self?.toggleRadialLauncher()
                }
            )
        }

        if s.isCursorPaletteEnabled, !s.cursorPaletteShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.cursorPaletteShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "cursorPalette",
                    numericID: 3,
                    shortcut: s.cursorPaletteShortcut
                ) { [weak self] in
                    self?.toggleCursorPalette()
                }
            )
        }

        if !s.secondDockShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.secondDockShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "secondDock",
                    numericID: 4,
                    shortcut: s.secondDockShortcut
                ) { [weak self] in
                    guard let self else { return }
                    self.appState.sideDock.toggleDock()
                    HapticManager.shared.performBoundaryClick(intensity: self.appState.effectiveHapticIntensity)
                }
            )
        }

        GlobalHotKeyService.shared.register(bindings: bindings)
    }

    private func handleGlobalOrLocalKeyEvent(_ event: NSEvent) {
        if !appState.isEnabled {
            if event.type == .keyDown && event.keyCode == 53 {
                handleKeyEvent(event)
            } else {
                wasLauncherModifierComboHeld = false
            }
            return
        }
        if event.type == .flagsChanged {
            handleLauncherHoldReleaseIfNeeded(event)
            handleModifierOnlyLauncherTrigger(event)
            return
        }
        if event.type == .keyUp {
            handleLauncherHoldReleaseIfNeeded(event)
            return
        }
        handleKeyEvent(event)
    }

    private func updateEdgeVisualizerState() {
        let rightHasMedia = appState.isRightSliderActive
            && ((appState.activeProfile.rightEdgeAction == .volume && appState.settings.edgeBarShowMediaControls)
                || appState.activeProfile.rightEdgeAction == .mediaPlayback)
        let leftHasMedia = appState.isLeftSliderActive
            && ((appState.activeProfile.leftEdgeAction == .volume && appState.settings.edgeBarShowMediaControls)
                || appState.activeProfile.leftEdgeAction == .mediaPlayback)
        let visualizerOn = appState.settings.edgeBarVisualizerEnabled && (rightHasMedia || leftHasMedia)
        NowPlayingManager.shared.setVisualizerActive(visualizerOn)
        if rightHasMedia || leftHasMedia {
            NowPlayingManager.shared.syncNow()
        } else {
            NowPlayingManager.shared.clearManualSessionPin()
        }
    }

    private func handleKeyEvent(_ event: NSEvent) {
        if event.keyCode == 53 { // Escape clears filter or closes the topmost transient surface
            if appState.radialLauncher.isPresented {
                if !appState.radialLauncher.filterQuery.isEmpty {
                    appState.radialLauncher.clearFilter()
                    HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
                } else {
                    dismissRadialLauncher()
                }
            } else if appState.screenshotShelf.isPresented {
                ScreenshotShelfPanelController.shared.dismissShelf(force: true)
            } else if appState.screenshotShelf.activePeekItem != nil {
                ScreenshotShelfPanelController.shared.dismissEdgePeek()
            } else if appState.isCursorPalettePresented {
                dismissCursorPalette()
            } else if appState.activeCorner != nil {
                dismissActiveDial()
            } else if appState.isRightSliderActive || appState.isLeftSliderActive {
                if appState.isRightSliderActive {
                    dismissEdgeSlider(edge: .right)
                }
                if appState.isLeftSliderActive {
                    dismissEdgeSlider(edge: .left)
                }
            }
            return
        }

        if appState.radialLauncher.isPresented {
            if handleRadialLauncherKeyDown(event) {
                return
            }
            if isRadialLauncherHoldActive {
                launcherModifierCooldownSuppress = true
                dismissRadialLauncher()
            }
        }

        let s = appState.settings
        if !GlobalHotKeyService.shared.isRegistered(key: "screenshotShelf"),
           s.isScreenshotShelfEnabled, s.screenshotShelfConfig.isEnabled,
           !s.screenshotShelfShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.screenshotShelfShortcut) {
            if !event.isARepeat {
                ScreenshotShelfPanelController.shared.toggleAtCursor()
            }
            return
        }

        if appState.screenshotShelf.isPresented {
            if ScreenshotShelfPanelController.shared.handleKeyDown(event) {
                return
            }
        }

        if !GlobalHotKeyService.shared.isRegistered(key: "radialLauncher"),
           s.isRadialLauncherEnabled, !s.radialLauncherShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.radialLauncherShortcut) {
            if !event.isARepeat {
                toggleRadialLauncher()
            }
        } else if !GlobalHotKeyService.shared.isRegistered(key: "cursorPalette"),
           s.isCursorPaletteEnabled, !s.cursorPaletteShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.cursorPaletteShortcut) {
            toggleCursorPalette()
        } else if !GlobalHotKeyService.shared.isRegistered(key: "secondDock"),
           !s.secondDockShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.secondDockShortcut) {
            if !event.isARepeat {
                appState.sideDock.toggleDock()
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            }
        }

        if appState.sideDock.config.isDockVisible {
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if flags == [.control, .option] {
                let digitCodes: [UInt16: Int] = [
                    18: 0, 19: 1, 20: 2, 21: 3,
                    23: 4, 22: 5, 26: 6, 28: 7
                ]
                if let profileIdx = digitCodes[event.keyCode] {
                    appState.sideDock.selectProfile(at: profileIdx)
                    HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                }
            }
        }
    }

    private func matchesConfiguredShortcut(event: NSEvent, shortcutString: String) -> Bool {
        let canonical = ShortcutValidator.canonicalize(shortcutString)
        let parts = canonical
            .split(separator: "+")
            .map(String.init)

        guard !parts.isEmpty else { return false }

        var expectedFlags: NSEvent.ModifierFlags = []
        var expectedKey: String? = nil

        for part in parts {
            switch part {
            case "option":
                expectedFlags.insert(.option)
            case "command":
                expectedFlags.insert(.command)
            case "shift":
                expectedFlags.insert(.shift)
            case "control":
                expectedFlags.insert(.control)
            default:
                expectedKey = part
            }
        }

        let eventFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard eventFlags == expectedFlags else { return false }

        guard let key = expectedKey else { return false }
        guard let expectedCode = keyCode(for: key) else { return false }

        return event.keyCode == expectedCode
    }

    private func keyCode(for keyString: String) -> UInt16? {
        switch keyString.lowercased() {
        case "a": return 0
        case "s": return 1
        case "d": return 2
        case "f": return 3
        case "h": return 4
        case "g": return 5
        case "z": return 6
        case "x": return 7
        case "c": return 8
        case "v": return 9
        case "b": return 11
        case "q": return 12
        case "w": return 13
        case "e": return 14
        case "r": return 15
        case "y": return 16
        case "t": return 17
        case "1": return 18
        case "2": return 19
        case "3": return 20
        case "4": return 21
        case "6": return 22
        case "5": return 23
        case "9": return 25
        case "7": return 26
        case "8": return 28
        case "0": return 29
        case "o": return 31
        case "u": return 32
        case "i": return 34
        case "p": return 35
        case "l": return 37
        case "j": return 38
        case "k": return 40
        case "n": return 45
        case "m": return 46
        case "space": return 49
        case "tab": return 48
        case "return", "enter": return 36
        case "esc", "escape": return 53
        default: return nil
        }
    }

    // MARK: - Cursor Radial Palette

    private var cursorPalettePanel: MacStashInteractivePanel?
    private var paletteObserver: AnyCancellable?

    public func toggleCursorPalette() {
        if appState.isCursorPalettePresented {
            dismissCursorPalette()
        } else {
            showCursorPalette()
        }
    }

    public func showCursorPalette() {
        let mouse = NSEvent.mouseLocation
        let side: CGFloat = 284
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vis = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let clampedX = min(max(mouse.x - side / 2, vis.minX + 12), max(vis.minX + 12, vis.maxX - side - 12))
        let clampedY = min(max(mouse.y - side / 2, vis.minY + 12), max(vis.minY + 12, vis.maxY - side - 12))
        let rect = NSRect(x: clampedX, y: clampedY, width: side, height: side)

        if cursorPalettePanel == nil {
            let panel = MacStashInteractivePanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowsKeyWindow = false
            let hosting = InteractiveHostingView(rootView: CursorPaletteView(appState: appState))
            hosting.circularHitTestRadius = 128
            panel.contentView = hosting
            cursorPalettePanel = panel
            paletteObserver = appState.$isCursorPalettePresented
                .receive(on: DispatchQueue.main)
                .sink { [weak self] presented in
                    if !presented {
                        self?.cursorPalettePanel?.orderOut(nil)
                        self?.cursorPalettePanel?.ignoresMouseEvents = true
                    }
                }
        }

        cursorPalettePanel?.ignoresMouseEvents = false
        cursorPalettePanel?.setFrame(rect, display: true)
        cursorPalettePanel?.orderFrontRegardless()
        appState.isCursorPalettePresented = true
        HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
    }

    public func dismissCursorPalette() {
        cursorPalettePanel?.orderOut(nil)
        cursorPalettePanel?.ignoresMouseEvents = true
        appState.isCursorPalettePresented = false
    }

    // MARK: - Radial App Launcher (Launchy-Style)

    private var radialLauncherPanel: MacStashInteractivePanel?
    private var radialLauncherObserver: AnyCancellable?
    private var isRadialLauncherHoldActive: Bool = false
    private var wasLauncherModifierComboHeld: Bool = false
    private var launcherModifierCooldownSuppress: Bool = false
    private var lastLauncherMouseLocation: NSPoint? = nil
    private var isLauncherKeyboardDriving: Bool = false

    private func updateRadialLauncherSelection(for mouseLoc: NSPoint, launcherFrame: NSRect, emitHaptics: Bool) {
        let offset = CGPoint(x: mouseLoc.x - launcherFrame.midX, y: launcherFrame.midY - mouseLoc.y)
        let newSel = RadialWheelGeometry.selectedSlotIndex(
            cursorOffset: offset,
            count: appState.radialLauncher.activeItems.count,
            deadZoneRadius: appState.radialLauncher.config.deadZoneRadiusPoints
        )
        if newSel != appState.radialLauncher.selectedIndex {
            appState.radialLauncher.selectedIndex = newSel
            if emitHaptics && newSel != nil {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            }
        }
    }

    private func handleModifierOnlyLauncherTrigger(_ event: NSEvent) {
        let s = appState.settings
        guard s.isRadialLauncherEnabled,
              !s.radialLauncherShortcut.isEmpty,
              expectedTriggerKeyCode(for: s.radialLauncherShortcut) == nil else {
            wasLauncherModifierComboHeld = false
            return
        }
        let expected = expectedModifierFlags(for: s.radialLauncherShortcut)
        let current = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if current.isEmpty {
            launcherModifierCooldownSuppress = false
        }
        let isComboHeld = !expected.isEmpty && current == expected
        if isComboHeld && !wasLauncherModifierComboHeld && !launcherModifierCooldownSuppress {
            wasLauncherModifierComboHeld = true
            toggleRadialLauncher()
        } else if !isComboHeld {
            wasLauncherModifierComboHeld = false
        }
    }

    public func toggleRadialLauncher() {
        if appState.radialLauncher.isPresented {
            dismissRadialLauncher()
        } else {
            showRadialLauncher()
        }
    }

    public func showRadialLauncher() {
        let launcher = appState.radialLauncher
        guard launcher.config.isEnabled else { return }

        launcher.prepareForPresentation()
        let diameter = launcher.panelDiameter
        let mouse = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vis = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let anchor: CGPoint = launcher.config.placement == .screenCenter
            ? CGPoint(x: vis.midX, y: vis.midY)
            : mouse
        let origin = RadialWheelGeometry.clampedWheelOrigin(anchorCenter: anchor, wheelDiameter: diameter, visibleFrame: vis)
        let rect = NSRect(x: origin.x, y: origin.y, width: diameter, height: diameter)

        if radialLauncherPanel == nil {
            let panel = MacStashInteractivePanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowsKeyWindow = false
            let hosting = InteractiveHostingView(rootView: RadialLauncherView(appState: appState))
            hosting.circularHitTestRadius = launcher.config.wheelRadiusPoints + 24.0
            panel.contentView = hosting
            radialLauncherPanel = panel
            radialLauncherObserver = launcher.$isPresented
                .receive(on: DispatchQueue.main)
                .sink { [weak self] presented in
                    if !presented {
                        self?.radialLauncherPanel?.orderOut(nil)
                        self?.radialLauncherPanel?.ignoresMouseEvents = true
                        self?.isRadialLauncherHoldActive = false
                    }
                }
        } else if let hosting = radialLauncherPanel?.contentView as? InteractiveHostingView<RadialLauncherView> {
            hosting.circularHitTestRadius = launcher.config.wheelRadiusPoints + 24.0
        }

        isRadialLauncherHoldActive = (launcher.config.triggerStyle == .holdAndRelease)
        lastLauncherMouseLocation = mouse
        isLauncherKeyboardDriving = false
        radialLauncherPanel?.ignoresMouseEvents = false
        radialLauncherPanel?.setFrame(rect, display: true)
        radialLauncherPanel?.orderFrontRegardless()
        launcher.isPresented = true
        updateRadialLauncherSelection(for: mouse, launcherFrame: rect, emitHaptics: false)
        HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
        updateWatchdogTimerState()
    }

    public func dismissRadialLauncher() {
        isRadialLauncherHoldActive = false
        lastLauncherMouseLocation = nil
        isLauncherKeyboardDriving = false
        radialLauncherPanel?.orderOut(nil)
        radialLauncherPanel?.ignoresMouseEvents = true
        appState.radialLauncher.isPresented = false
        appState.radialLauncher.clearFilter()
        updateWatchdogTimerState()
    }

    private func handleLauncherHoldReleaseIfNeeded(_ event: NSEvent) {
        guard isRadialLauncherHoldActive && appState.radialLauncher.isPresented else { return }
        let expectedFlags = expectedModifierFlags(for: appState.settings.radialLauncherShortcut)
        let currentFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        let modifierReleased = !expectedFlags.isEmpty && !expectedFlags.isSubset(of: currentFlags)
        let triggerKeyReleased: Bool = {
            guard event.type == .keyUp,
                  let triggerKey = expectedTriggerKeyCode(for: appState.settings.radialLauncherShortcut) else {
                return false
            }
            return event.keyCode == triggerKey
        }()

        if modifierReleased || triggerKeyReleased {
            if !isLauncherKeyboardDriving, let launcherFrame = radialLauncherPanel?.frame {
                updateRadialLauncherSelection(for: NSEvent.mouseLocation, launcherFrame: launcherFrame, emitHaptics: false)
            }
            let revealInFinder = currentFlags.contains(.command)
            _ = appState.radialLauncher.activateSelected(revealInFinder: revealInFinder)
            dismissRadialLauncher()
            HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
        }
    }

    private func handleRadialLauncherKeyDown(_ event: NSEvent) -> Bool {
        let launcher = appState.radialLauncher
        let revealInFinder = event.modifierFlags.contains(.command)

        switch event.keyCode {
        case 48: // Tab
            isLauncherKeyboardDriving = true
            launcher.toggleMode()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        case 36, 49: // Return or Space
            if launcher.activateSelected(revealInFinder: revealInFinder) {
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                if launcher.config.hideAfterLaunch || isRadialLauncherHoldActive {
                    dismissRadialLauncher()
                }
            }
            return true
        case 51: // Backspace
            if launcher.backspaceFilter() {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
                return true
            }
            return false
        case 123, 126: // Left / Up
            isLauncherKeyboardDriving = true
            launcher.selectPrevious()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        case 124, 125: // Right / Down
            isLauncherKeyboardDriving = true
            launcher.selectNext()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        default:
            break
        }

        let eventFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let allowedHoldFlags = isRadialLauncherHoldActive ? expectedModifierFlags(for: appState.settings.radialLauncherShortcut) : []
        let isCleanOrHoldModifier = eventFlags.isEmpty || (!allowedHoldFlags.isEmpty && eventFlags == allowedHoldFlags)

        let digitMap: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]
        if let idx = digitMap[event.keyCode], isCleanOrHoldModifier {
            if launcher.activateItem(at: idx, revealInFinder: revealInFinder) {
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                if launcher.config.hideAfterLaunch || isRadialLauncherHoldActive {
                    dismissRadialLauncher()
                }
            }
            return true
        }

        if isCleanOrHoldModifier, let letter = letterForKeyCode(event.keyCode) {
            isLauncherKeyboardDriving = true
            if launcher.handleTypedCharacter(letter) {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            }
            return true
        }

        return false
    }

    private func letterForKeyCode(_ code: UInt16) -> String? {
        let map: [UInt16: String] = [
            0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x",
            8: "c", 9: "v", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y",
            17: "t", 31: "o", 32: "u", 34: "i", 35: "p", 37: "l", 38: "j", 40: "k",
            45: "n", 46: "m"
        ]
        return map[code]
    }

    private func expectedModifierFlags(for shortcutString: String) -> NSEvent.ModifierFlags {
        let parts = ShortcutValidator.canonicalize(shortcutString).split(separator: "+").map(String.init)
        var flags: NSEvent.ModifierFlags = []
        for part in parts {
            switch part {
            case "option": flags.insert(.option)
            case "command": flags.insert(.command)
            case "shift": flags.insert(.shift)
            case "control": flags.insert(.control)
            default: break
            }
        }
        return flags
    }

    private func expectedTriggerKeyCode(for shortcutString: String) -> UInt16? {
        let parts = ShortcutValidator.canonicalize(shortcutString).split(separator: "+").map(String.init)
        for part in parts where !["option", "command", "shift", "control"].contains(part) {
            return keyCode(for: part)
        }
        return nil
    }
}
