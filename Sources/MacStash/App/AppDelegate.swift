import AppKit
import SwiftUI
import Combine
import MacStashCore
import SideDockEngine

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var anchorWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var helpWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let appState = AppState.shared
    private var cancellables = Set<AnyCancellable>()
    private var lastPopoverCloseUptime: TimeInterval = -1.0
    private var lastPopoverOpenUptime: TimeInterval = -1.0
    private var latestMeasuredPopoverHeight: CGFloat = 0
    private var cachedMenuBarImages: [String: NSImage] = [:]
    nonisolated(unsafe) private var globalOutsideClickMonitor: Any?
    nonisolated(unsafe) private var localOutsideClickMonitor: Any?
    nonisolated(unsafe) private var workspaceActivationObserver: NSObjectProtocol?
    nonisolated(unsafe) private var appResignActiveObserver: NSObjectProtocol?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()
        setupStatusItem()
        applyWindowAppearance(appState.settings.appearanceTheme)
        statusItem?.isVisible = appState.settings.showMenuBarIcon
        ScreenManager.shared.start(appState: appState)
        SystemPermissionService.shared.requestNotificationPermission()
        if !SystemPermissionService.shared.isAccessibilityGranted {
            SystemPermissionService.shared.requestAccessibilityPermission()
        }
        if !SystemPermissionService.shared.isInputMonitoringGranted {
            SystemPermissionService.shared.requestInputMonitoringPermission()
        }

        appState.$effectiveLanguage
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self = self else { return }
                self.settingsWindow?.title = self.appState.localized("settings.windowTitle")
                self.helpWindow?.title = self.appState.localized("guide.windowTitle")
                self.onboardingWindow?.title = self.appState.localized("onboarding.windowTitle")
            }
            .store(in: &cancellables)

        appState.$settings
            .map(\.showMenuBarIcon)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                self?.statusItem?.isVisible = visible
            }
            .store(in: &cancellables)

        appState.$settings
            .map(\.appearanceTheme)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] theme in
                self?.applyWindowAppearance(theme)
            }
            .store(in: &cancellables)

        appState.$requestedSettingsTab
            .compactMap { $0 }
            .receive(on: RunLoop.main)
            .sink { [weak self] tabID in
                self?.openSettings(tabID: tabID, updateRequestedTab: false)
            }
            .store(in: &cancellables)

        let hasLaunchedBefore = UserDefaults.standard.bool(forKey: "com.macstash.has_launched")
        if !hasLaunchedBefore {
            UserDefaults.standard.set(true, forKey: "com.macstash.has_launched")
            openOnboarding()
        } else if !SystemPermissionService.shared.isAccessibilityGranted {
            openSettings()
        }
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        appState.brightnessService.restoreAllSoftwareDimming()
        SideDockEngineCoordinator.shared.shutdown()
        appState.saveSettings()
        appState.keepAwake.releaseForTermination()
        appState.screenshotShelf.shutdown()
        NowPlayingManager.shared.shutdown()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Application Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About MacStash", action: #selector(openSettings), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        let settingsItem = NSMenuItem(title: "Settings...", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = .command
        appMenu.addItem(settingsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide MacStash", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit MacStash", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File Menu (Window closing)
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit Menu (Essential for Cut, Copy, Paste, Select All, Undo, Redo in TextEditor / Scratchpad)
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = NSMenuItem(title: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(redoItem)
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // Help Menu
        let helpMenuItem = NSMenuItem()
        let helpMenu = NSMenu(title: "Help")
        helpMenu.addItem(withTitle: "MacStash User Guide", action: #selector(openHelp), keyEquivalent: "?")
        helpMenuItem.submenu = helpMenu
        mainMenu.addItem(helpMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupStatusItem() {
        let newStatusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = newStatusItem

        if let button = newStatusItem.button {
            button.image = loadStatusImage(active: false, keepAwakeActive: appState.keepAwake.isActive)
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            button.action = #selector(handleStatusItemClick(_:))
            button.target = self
        }

        let newPopover = NSPopover()
        newPopover.behavior = .transient
        newPopover.delegate = self

        let menuBarView = MenuBarExtraView(
            appState: appState,
            onOpenSettings: { [weak self] in
                self?.openSettings()
            },
            onOpenGuide: { [weak self] in
                self?.popover?.performClose(nil)
                self?.cleanupAnchorWindow()
                self?.openHelp()
            },
            onDismissPopover: { [weak self] in
                self?.popover?.performClose(nil)
                self?.cleanupAnchorWindow()
            },
            onContentSizeChanged: { [weak self] measuredHeight in
                self?.handlePopoverContentSizeChanged(measuredHeight: measuredHeight)
            }
        )
        let hostingVC = NSHostingController(rootView: menuBarView)
        hostingVC.sizingOptions = []
        newPopover.contentViewController = hostingVC
        popover = newPopover
        updatePopoverContentSize()

        setupStatusItemSubscribers()
        updateStatusItemImage()
    }

    private func setupStatusItemSubscribers() {
        Publishers.CombineLatest4(appState.$isPomodoroRunning, appState.$pomodoroRemainingSeconds, appState.$pomodoroMode, appState.$isPomodoroPaused)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isRunning, remaining, mode, isPaused in
                self?.updateStatusItem(
                    isRunning: isRunning,
                    remaining: remaining,
                    mode: mode,
                    isPaused: isPaused,
                    keepAwakeActive: self?.appState.keepAwake.isActive ?? false
                )
            }
            .store(in: &cancellables)

        appState.keepAwake.$isActive
            .combineLatest(appState.keepAwake.$formattedRemaining)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in
                self?.updateStatusItemImage()
            }
            .store(in: &cancellables)

        NowPlayingManager.shared.$hasMedia
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handlePopoverContentSizeChanged()
            }
            .store(in: &cancellables)
    }

    private func handlePopoverContentSizeChanged(measuredHeight: CGFloat? = nil) {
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

    private func loadStatusImage(active: Bool, keepAwakeActive: Bool = false) -> NSImage {
        let name = active ? "stash_menubar_active" : "stash_menubar"
        let cacheKey = "\(name)_\(keepAwakeActive ? "amber" : "template")"
        if let cached = cachedMenuBarImages[cacheKey] {
            return cached
        }

        let baseImage: NSImage
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            baseImage = img
        } else if let img = NSImage(named: name) {
            baseImage = img
        } else {
            baseImage = createMenuBarVectorImage(active: active)
        }

        let result: NSImage
        if keepAwakeActive {
            result = tintedStatusImage(from: baseImage, color: .systemOrange)
        } else {
            baseImage.isTemplate = true
            result = baseImage
        }
        cachedMenuBarImages[cacheKey] = result
        return result
    }

    private func tintedStatusImage(from base: NSImage, color: NSColor) -> NSImage {
        let size = base.size
        let tinted = NSImage(size: size, flipped: false) { rect in
            base.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        return tinted
    }

    private func createMenuBarVectorImage(active: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { bounds in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.clear(bounds)
            let origin = CGPoint(x: 3.5, y: 3.5)

            // 1. Pivot Dot
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.fillEllipse(in: CGRect(x: origin.x - 1.5, y: origin.y - 1.5, width: 3.0, height: 3.0))

            // 2. Outer Track Arc
            let trackRadius: CGFloat = 11.5
            let trackPath = CGMutablePath()
            trackPath.addArc(center: origin, radius: trackRadius, startAngle: 0, endAngle: .pi / 2, clockwise: false)
            ctx.addPath(trackPath)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineWidth(1.75)
            ctx.setLineCap(.round)
            ctx.strokePath()

            // 3. Indicator Detent / Active Wedge
            if active {
                let activeRadius: CGFloat = 7.0
                let activePath = CGMutablePath()
                activePath.addArc(center: origin, radius: activeRadius, startAngle: 0, endAngle: .pi / 2, clockwise: false)
                ctx.addPath(activePath)
                ctx.setStrokeColor(NSColor.black.cgColor)
                ctx.setLineWidth(2.0)
                ctx.strokePath()

                let pipAngle = CGFloat.pi / 4
                let pipDist: CGFloat = 9.25
                let pipCenter = CGPoint(x: origin.x + pipDist * cos(pipAngle), y: origin.y + pipDist * sin(pipAngle))
                ctx.fillEllipse(in: CGRect(x: pipCenter.x - 1.25, y: pipCenter.y - 1.25, width: 2.5, height: 2.5))
            } else {
                let angle = CGFloat.pi / 4
                let innerR: CGFloat = 5.5
                let outerR: CGFloat = 8.5
                let p1 = CGPoint(x: origin.x + innerR * cos(angle), y: origin.y + innerR * sin(angle))
                let p2 = CGPoint(x: origin.x + outerR * cos(angle), y: origin.y + outerR * sin(angle))
                ctx.move(to: p1)
                ctx.addLine(to: p2)
                ctx.setLineWidth(1.5)
                ctx.strokePath()
            }
            return true
        }
        img.isTemplate = true
        return img
    }

    public func updateStatusItem(
        isRunning: Bool,
        remaining: TimeInterval,
        mode: PomodoroMode,
        isPaused: Bool = false,
        keepAwakeActive: Bool = false
    ) {
        guard let button = statusItem?.button else { return }
        button.image = loadStatusImage(active: isRunning, keepAwakeActive: keepAwakeActive)
        button.imagePosition = .imageLeading

        if isRunning || isPaused {
            let total = max(0, Int(round(remaining)))
            let mins = total / 60
            let secs = total % 60
            let timeStr = String(format: "%02d:%02d", mins, secs)
            button.title = " \(timeStr)"
        } else {
            button.title = ""
        }

        if keepAwakeActive {
            let statusText = appState.keepAwake.durationMinutes < 0 ? "∞" : appState.keepAwake.formattedRemaining
            button.toolTip = "MacStash — \(appState.localized("menubar.keepAwake")): \(statusText)"
        } else {
            button.toolTip = "MacStash"
        }
    }

    public func updateStatusItemImage() {
        updateStatusItem(
            isRunning: appState.isPomodoroRunning,
            remaining: appState.pomodoroRemainingSeconds,
            mode: appState.pomodoroMode,
            isPaused: appState.isPomodoroPaused,
            keepAwakeActive: appState.keepAwake.isActive
        )
    }

    private func updatePopoverContentSize(on screen: NSScreen? = nil) {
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

    @objc private func handleStatusItemClick(_ sender: AnyObject? = nil) {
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

    private func openPopoverAtStatusItem() {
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

    private func showPopover(anchoredAt rect: NSRect, on screen: NSScreen) {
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

    private func clampPopoverWindow(on screen: NSScreen) {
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

    private func cleanupAnchorWindow() {
        anchorWindow?.orderOut(nil)
        anchorWindow?.close()
        anchorWindow = nil
    }

    private func applyWindowAppearance(_ theme: String) {
        let appearance: NSAppearance?
        switch theme {
        case "light":
            appearance = NSAppearance(named: .aqua)
        case "dark":
            appearance = NSAppearance(named: .darkAqua)
        default:
            appearance = nil
        }
        NSApp.appearance = appearance
    }

    @objc public func openSettings() {
        openSettings(tabID: nil, updateRequestedTab: false)
    }

    public func openSettings(tabID: String? = nil, updateRequestedTab: Bool = true) {
        popover?.performClose(nil)
        cleanupAnchorWindow()

        if updateRequestedTab, let tabID = tabID {
            appState.requestedSettingsTab = tabID
        }

        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 940, height: 650),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered,
                defer: false
            )
            window.minSize = NSSize(width: 860, height: 600)
            window.title = appState.localized("settings.windowTitle")
            window.titlebarAppearsTransparent = false
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self

            let settingsView = SettingsView(appState: appState)
            window.contentView = NSHostingView(rootView: settingsView)
            self.settingsWindow = window
        } else {
            settingsWindow?.title = appState.localized("settings.windowTitle")
        }

        settingsWindow?.center()
        settingsWindow?.makeKeyAndOrderFront(nil)
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc public func openHelp() {
        if helpWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 580),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.minSize = NSSize(width: 680, height: 480)
            window.title = appState.localized("guide.windowTitle")
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self

            let guideView = UserGuideView(appState: appState)
            window.contentView = NSHostingView(rootView: guideView)
            self.helpWindow = window
        } else {
            helpWindow?.title = appState.localized("guide.windowTitle")
        }

        helpWindow?.center()
        helpWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    public func openOnboarding() {
        if onboardingWindow == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 620, height: 470),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.title = appState.localized("onboarding.windowTitle")
            window.center()
            window.isReleasedWhenClosed = false
            window.delegate = self

            let onboardingView = OnboardingView(appState: appState) { [weak self] in
                self?.onboardingWindow?.close()
                self?.onboardingWindow = nil
            }
            window.contentView = NSHostingView(rootView: onboardingView)
            self.onboardingWindow = window
        }

        onboardingWindow?.center()
        onboardingWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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

    private func dismissPopoverFromOutsideEvent() {
        guard let popover, popover.isShown else { return }
        popover.performClose(nil)
        cleanupAnchorWindow()
    }

    private func isPointInStatusButton(_ screenPoint: NSPoint) -> Bool {
        guard let button = statusItem?.button,
              let win = button.window else { return false }
        let rectInWindow = button.convert(button.bounds, to: nil)
        let rect = win.convertToScreen(rectInWindow)
        return rect.contains(screenPoint)
    }

    private func installPopoverDismissMonitors() {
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

    private func removePopoverDismissMonitors() {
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

extension AppDelegate: NSWindowDelegate {
    public func windowWillClose(_ notification: Notification) {
        guard let closedWindow = notification.object as? NSWindow else { return }
        if closedWindow === settingsWindow {
            closedWindow.contentView = nil
            settingsWindow = nil
        } else if closedWindow === helpWindow {
            closedWindow.contentView = nil
            helpWindow = nil
        }
    }
}
