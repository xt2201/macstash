import AppKit
import SwiftUI
import MacStashCore

extension AppDelegate {
    func applyWindowAppearance(_ theme: String) {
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
