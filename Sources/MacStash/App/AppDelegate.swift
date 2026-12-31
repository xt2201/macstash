import AppKit
import SwiftUI
import Combine
import MacStashCore
import SideDockEngine

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?
    var popover: NSPopover?
    var anchorWindow: NSWindow?
    var settingsWindow: NSWindow?
    var helpWindow: NSWindow?
    var onboardingWindow: NSWindow?
    let appState = AppState.shared
    var cancellables = Set<AnyCancellable>()
    var lastPopoverCloseUptime: TimeInterval = -1.0
    var lastPopoverOpenUptime: TimeInterval = -1.0
    var latestMeasuredPopoverHeight: CGFloat = 0
    var cachedMenuBarImages: [String: NSImage] = [:]
    nonisolated(unsafe) var globalOutsideClickMonitor: Any?
    nonisolated(unsafe) var localOutsideClickMonitor: Any?
    nonisolated(unsafe) var workspaceActivationObserver: NSObjectProtocol?
    nonisolated(unsafe) var appResignActiveObserver: NSObjectProtocol?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        setupMainMenu()
        setupStatusItem()
        applyWindowAppearance(appState.settings.appearanceTheme)
        statusItem?.isVisible = appState.settings.showMenuBarIcon
        ScreenManager.shared.start(appState: appState)
        TrackpadPadCoordinator.shared.start(appState: appState)
        SystemPermissionService.shared.checkAllPermissions()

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
        TrackpadPadCoordinator.shared.shutdown()
        NowPlayingManager.shared.shutdown()
    }

    func setupMainMenu() {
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

    func setupStatusItem() {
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

    func setupStatusItemSubscribers() {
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

    func loadStatusImage(active: Bool, keepAwakeActive: Bool = false) -> NSImage {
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

    func tintedStatusImage(from base: NSImage, color: NSColor) -> NSImage {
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

    func createMenuBarVectorImage(active: Bool) -> NSImage {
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

}
