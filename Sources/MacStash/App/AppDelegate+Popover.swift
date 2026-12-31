import AppKit
import SwiftUI
import MacStashCore

extension AppDelegate {
    func handlePopoverContentSizeChanged(measuredHeight: CGFloat? = nil) {
        if let measuredHeight, measuredHeight > 40 {
            latestMeasuredPopoverHeight = measuredHeight
        }
        guard let popover, popover.isShown else { return }
        let screen = popover.contentViewController?.view.window?.screen
            ?? statusItem?.button?.window?.screen
            ?? NSScreen.main
        DispatchQueue.main.async { [weak self] in
            guard let self, let popover = self.popover, popover.isShown else { return }
            self.updatePopoverContentSize(on: screen)
            if let screen {
                self.clampPopoverWindow(on: screen)
            }
        }
    }


    func updatePopoverContentSize(on screen: NSScreen? = nil) {
        guard let popover, let contentVC = popover.contentViewController else { return }
        let fittingHeight: CGFloat
        if latestMeasuredPopoverHeight > 40 {
            fittingHeight = latestMeasuredPopoverHeight
        } else {
            contentVC.view.layoutSubtreeIfNeeded()
            fittingHeight = contentVC.view.fittingSize.height
        }
        let currentScreen = screen ?? statusItem?.button?.window?.screen ?? NSScreen.main
        // Reserve 56pt for the popover arrow (~14pt) and top/bottom screen breathing room
        // so AppKit never pushes the popover upward over the macOS menu bar.
        let maxHeight = max(240, (currentScreen?.visibleFrame.height ?? 800) - 56)
        let target = NSSize(
            width: 328,
            height: min(max(100, ceil(fittingHeight)), maxHeight)
        )
        contentVC.preferredContentSize = target
        popover.contentSize = target
    }

    @objc func handleStatusItemClick(_ sender: AnyObject? = nil) {
        let currentEvent = NSApp.currentEvent
        let isSecondary = currentEvent?.type == .rightMouseDown
            || currentEvent?.type == .rightMouseUp
            || (currentEvent?.modifierFlags.contains(.control) == true)

        let now = ProcessInfo.processInfo.systemUptime
        let sinceClose = lastPopoverCloseUptime >= 0 ? (now - lastPopoverCloseUptime) : 10.0

        let isPopoverVisible = (popover?.isShown ?? false)
            && (popover?.contentViewController?.view.window?.isVisible ?? true)

        let outcome = StatusItemClickPolicy.resolve(
            isSecondaryClick: isSecondary,
            isPopoverShown: isPopoverVisible,
            secondsSincePopoverClosed: sinceClose
        )
        AppLogger.lifecycle.debug("Status item click outcome=\(String(describing: outcome)) secondary=\(isSecondary) visible=\(isPopoverVisible)")

        switch outcome {
        case .toggleKeepAwake:
            appState.keepAwake.toggle()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
        case .closePopover:
            popover?.performClose(nil)
            cleanupAnchorWindow()
        case .ignoreBounce:
            return
        case .openPopover:
            openPopoverAtStatusItem()
        }
    }

    func openPopoverAtStatusItem() {
        guard let button = statusItem?.button, let popover else { return }

        let mouseLoc = NSEvent.mouseLocation
        let clickedScreen = NSScreen.screens.first { NSMouseInRect(mouseLoc, $0.frame, false) }
            ?? button.window?.screen
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let targetScreen = clickedScreen else { return }

        // Compute cached fitting size immediately and present without waiting on blocking hardware IPC
        updatePopoverContentSize(on: targetScreen)

        if let buttonWin = button.window, buttonWin.screen == targetScreen {
            cleanupAnchorWindow()
            lastPopoverOpenUptime = ProcessInfo.processInfo.systemUptime
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            clampPopoverWindow(on: targetScreen)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.clampPopoverWindow(on: targetScreen)
                self.appState.refreshHardwareAsync()
            }
            return
        }

        // Fallback for multi-display click when statusItem lives on another screen
        let menuBarHeight = max(24, targetScreen.frame.maxY - targetScreen.visibleFrame.maxY)
        let anchorWidth: CGFloat = 24
        var anchorX: CGFloat = mouseLoc.x - (anchorWidth / 2)
        anchorX = min(max(anchorX, targetScreen.frame.minX + 8), targetScreen.frame.maxX - anchorWidth - 8)
        let anchorY = targetScreen.frame.maxY - menuBarHeight
        let anchorRect = NSRect(x: anchorX, y: anchorY, width: anchorWidth, height: menuBarHeight)

        showPopover(anchoredAt: anchorRect, on: targetScreen)
        DispatchQueue.main.async { [weak self] in
            self?.appState.refreshHardwareAsync()
        }
    }

    func showPopover(anchoredAt rect: NSRect, on screen: NSScreen) {
        cleanupAnchorWindow()

        let anchor = NSPanel(
            contentRect: rect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        anchor.isOpaque = false
        anchor.backgroundColor = .clear
        anchor.level = .statusBar
        anchor.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let anchorView = NSView(frame: NSRect(origin: .zero, size: rect.size))
        anchor.contentView = anchorView
        anchor.setFrame(rect, display: true)
        anchor.orderFrontRegardless()

        self.anchorWindow = anchor
        updatePopoverContentSize(on: screen)
        lastPopoverOpenUptime = ProcessInfo.processInfo.systemUptime
        popover?.show(relativeTo: anchorView.bounds, of: anchorView, preferredEdge: .minY)
        popover?.contentViewController?.view.window?.makeKey()

        clampPopoverWindow(on: screen)
        DispatchQueue.main.async { [weak self] in
            self?.clampPopoverWindow(on: screen)
        }
    }

    func clampPopoverWindow(on screen: NSScreen) {
        guard let popoverWindow = popover?.contentViewController?.view.window else { return }
        let visFrame = screen.visibleFrame
        var currentFrame = popoverWindow.frame
        var needsAdjust = false

        // Strictly prevent the popover from rising above visibleFrame.maxY and overlapping the top menu bar.
        // Allow 1pt tolerance for the popover arrow tip touching the bottom edge of the menu bar.
        if currentFrame.maxY > visFrame.maxY + 1 {
            currentFrame.origin.y = visFrame.maxY - currentFrame.height
            needsAdjust = true
        }
        if currentFrame.minY < visFrame.minY + 4 {
            currentFrame.origin.y = max(visFrame.minY + 4, visFrame.maxY - currentFrame.height)
            needsAdjust = true
        }
        if currentFrame.maxX > visFrame.maxX - 8 {
            currentFrame.origin.x = visFrame.maxX - currentFrame.width - 8
            needsAdjust = true
        }
        if currentFrame.minX < visFrame.minX + 8 {
            currentFrame.origin.x = visFrame.minX + 8
            needsAdjust = true
        }

        if needsAdjust || !screen.frame.intersects(currentFrame) || popoverWindow.screen != screen {
            popoverWindow.setFrame(currentFrame, display: true, animate: false)
        }
    }

    func cleanupAnchorWindow() {
        anchorWindow?.orderOut(nil)
        anchorWindow?.close()
        anchorWindow = nil
    }

}

extension AppDelegate: NSPopoverDelegate {
    public func popoverWillShow(_ notification: Notification) {
        appState.isMenuBarPopoverShown = true
        NowPlayingManager.shared.setVisualizerConsumer("menubar", active: true)
        installPopoverDismissMonitors()
    }

    public func popoverDidClose(_ notification: Notification) {
        appState.isMenuBarPopoverShown = false
        lastPopoverCloseUptime = ProcessInfo.processInfo.systemUptime
        NowPlayingManager.shared.setVisualizerConsumer("menubar", active: false)
        NowPlayingManager.shared.clearManualSessionPin()
        removePopoverDismissMonitors()
        cleanupAnchorWindow()
    }

    func dismissPopoverFromOutsideEvent() {
        guard let popover, popover.isShown else { return }
        popover.performClose(nil)
        cleanupAnchorWindow()
    }

    func isPointInStatusButton(_ screenPoint: NSPoint) -> Bool {
        guard let button = statusItem?.button,
              let win = button.window else { return false }
        let rectInWindow = button.convert(button.bounds, to: nil)
        let rect = win.convertToScreen(rectInWindow)
        return rect.contains(screenPoint)
    }

    func installPopoverDismissMonitors() {
        removePopoverDismissMonitors()

        globalOutsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.lastPopoverOpenUptime >= 0,
                   ProcessInfo.processInfo.systemUptime - self.lastPopoverOpenUptime < 0.12 {
                    return
                }
                let mouseLoc = NSEvent.mouseLocation
                if let popWin = self.popover?.contentViewController?.view.window,
                   popWin.frame.contains(mouseLoc) {
                    return
                }
                if self.isPointInStatusButton(mouseLoc) {
                    return
                }
                self.dismissPopoverFromOutsideEvent()
            }
        }

        localOutsideClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self,
                  let popover = self.popover,
                  popover.isShown,
                  let popWin = popover.contentViewController?.view.window else {
                return event
            }

            if event.window === popWin || event.window === self.statusItem?.button?.window {
                return event
            }

            // Allow interactions with child popup menus / sheets owned by the popover
            if let evWin = event.window, evWin.level.rawValue >= NSWindow.Level.popUpMenu.rawValue {
                return event
            }

            self.dismissPopoverFromOutsideEvent()
            return event
        }

        workspaceActivationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.bundleIdentifier != Bundle.main.bundleIdentifier else {
                return
            }
            Task { @MainActor [weak self] in
                self?.dismissPopoverFromOutsideEvent()
            }
        }

        appResignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.dismissPopoverFromOutsideEvent()
            }
        }
    }

    func removePopoverDismissMonitors() {
        if let monitor = globalOutsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalOutsideClickMonitor = nil
        }
        if let monitor = localOutsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            localOutsideClickMonitor = nil
        }
        if let obs = workspaceActivationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
            workspaceActivationObserver = nil
        }
        if let obs = appResignActiveObserver {
            NotificationCenter.default.removeObserver(obs)
            appResignActiveObserver = nil
        }
    }
}
