import AppKit
import CoreGraphics
import MacStashCore

extension ScreenManager {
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

    func updateEdgePanelsInteractivity(mouseLoc: NSPoint, isDragging: Bool) {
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

    func scheduleDwellTimer(corner: CornerPosition, displayID: CGDirectDisplayID, screenFrame: NSRect) {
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

    func cancelPendingDwell() {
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

    func scheduleHideTimer(delay: TimeInterval) {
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

}
