import AppKit
import CoreGraphics
import Foundation
import MacStashCore

@MainActor
public final class TrackpadPadActionExecutor {
    public struct ExecutionFeedback: Equatable, Sendable {
        public let title: String
        public let symbolName: String
        public let tintHex: String
    }

    private var lastSeekUptime: TimeInterval = 0.0

    public init() {}

    public func execute(_ action: TrackpadPadAction, appState: AppState) -> ExecutionFeedback? {
        let lang = LocalizationService.shared.effectiveLanguage
        switch action {
        case .captureScreenshot:
            ScreenshotShelfManager.shared.triggerQuickCapture(mode: .area)
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#0A84FF"
            )

        case .togglePlayPause:
            NowPlayingManager.shared.togglePlayPause()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#34C759"
            )

        case .nextTrack:
            NowPlayingManager.shared.nextTrack()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#34C759"
            )

        case .previousTrack:
            NowPlayingManager.shared.previousTrack()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#34C759"
            )

        case .lockScreen:
            let sent = postKeyChord(keyCode: 12, flags: [.maskControl, .maskCommand])
            if !sent {
                appState.sleepDisplays()
            }
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#FF9F0A"
            )

        case .toggleDarkMode:
            AppearanceManager.shared.toggleAppearance()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#BF5AF2"
            )

        case .toggleMicMute:
            let muted = AudioManager.shared.toggleMicrophoneMute()
            let title = lang == "vi"
                ? (muted ? "Đã tắt mic" : "Đã bật mic")
                : (muted ? "Mic Muted" : "Mic Live")
            return ExecutionFeedback(
                title: title,
                symbolName: muted ? "mic.slash.fill" : "mic.fill",
                tintHex: muted ? "#FF453A" : "#34C759"
            )

        case .toggleOutputMute:
            AudioManager.shared.toggleMute()
            let muted = AudioManager.shared.isMuted
            let title = lang == "vi"
                ? (muted ? "Đã tắt tiếng" : "Đã bật tiếng")
                : (muted ? "Audio Muted" : "Audio Live")
            return ExecutionFeedback(
                title: title,
                symbolName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                tintHex: muted ? "#FF453A" : "#34C759"
            )

        case .toggleKeepAwake:
            appState.keepAwake.toggle(defaultMinutes: appState.settings.keepAwakeDefaultMinutes)
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#FF9F0A"
            )

        case .togglePomodoro:
            appState.togglePomodoro()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#FF453A"
            )

        case .toggleSecondDock:
            appState.sideDock.toggleDock()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#30D5C8"
            )

        case .toggleScreenshotShelf:
            ScreenshotShelfPanelController.shared.toggleAtCursor()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#5AC8FA"
            )

        case .showRadialLauncher:
            ScreenManager.shared.showRadialLauncher()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#66D4CF"
            )

        case .showCursorPalette:
            ScreenManager.shared.showCursorPalette()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#BF5AF2"
            )

        case .sleepDisplays:
            appState.sleepDisplays()
            return ExecutionFeedback(
                title: action.shortDisplayName(language: lang),
                symbolName: action.defaultSymbolName,
                tintHex: "#64D2FF"
            )

        case .launchApp(let bundleID, let appName):
            let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: trimmed) else {
                AppLogger.trackpadPad.warning("Could not resolve app bundle ID: \(trimmed, privacy: .public)")
                return nil
            }
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
            return ExecutionFeedback(
                title: appName.isEmpty ? trimmed : appName,
                symbolName: "app.badge.fill",
                tintHex: "#0A84FF"
            )

        case .openPathOrURL(let target, let label):
            let trimmed = target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            let url: URL?
            if trimmed.contains("://") {
                url = URL(string: trimmed)
            } else {
                let expanded = NSString(string: trimmed).expandingTildeInPath
                url = URL(fileURLWithPath: expanded)
            }
            guard let resolvedURL = url else {
                AppLogger.trackpadPad.warning("Invalid Trackpad Pad target path/URL: \(trimmed, privacy: .public)")
                return nil
            }
            NSWorkspace.shared.open(resolvedURL)
            return ExecutionFeedback(
                title: label.isEmpty ? resolvedURL.lastPathComponent : label,
                symbolName: "link",
                tintHex: "#0A84FF"
            )

        case .sendKeyChord(let chord, let label):
            guard let parsed = ShortcutChord.parse(chord) else {
                AppLogger.trackpadPad.warning("Unable to parse Trackpad Pad key chord: \(chord, privacy: .public)")
                return nil
            }
            let flags = cgFlags(fromCarbon: parsed.carbonModifiers)
            _ = postKeyChord(keyCode: CGKeyCode(parsed.keyCode), flags: flags)
            return ExecutionFeedback(
                title: label.isEmpty ? chord : label,
                symbolName: "command",
                tintHex: "#5E5CE6"
            )

        case .none:
            return nil
        }
    }

    public func executeBottomBar(
        action: TrackpadBottomBarAction,
        value: Double,
        stepDelta: Int,
        appState: AppState
    ) {
        switch action {
        case .mediaScrub:
            let now = ProcessInfo.processInfo.systemUptime
            guard (now - lastSeekUptime) >= 0.06 else { return }
            lastSeekUptime = now
            NowPlayingManager.shared.seekToProgress(fraction: max(0.0, min(1.0, value)))
        case .switchTabs:
            guard stepDelta != 0 else { return }
            let count = min(abs(stepDelta), 4)
            let flags: CGEventFlags = stepDelta > 0 ? [.maskControl] : [.maskControl, .maskShift]
            for _ in 0..<count {
                _ = postKeyChord(keyCode: 48, flags: flags) // Tab
            }
        case .switchWindows:
            guard stepDelta != 0 else { return }
            let count = min(abs(stepDelta), 4)
            let flags: CGEventFlags = stepDelta > 0 ? [.maskCommand] : [.maskCommand, .maskShift]
            for _ in 0..<count {
                _ = postKeyChord(keyCode: 50, flags: flags) // Backtick (`)
            }
        case .keyboardBrightness:
            appState.setValue(for: .keyboardBrightness, value: value)
        case .disabled:
            break
        }
    }

    private func cgFlags(fromCarbon modifiers: UInt32) -> CGEventFlags {
        var flags: CGEventFlags = []
        if (modifiers & ShortcutChord.carbonCmdKey) != 0 { flags.insert(.maskCommand) }
        if (modifiers & ShortcutChord.carbonShiftKey) != 0 { flags.insert(.maskShift) }
        if (modifiers & ShortcutChord.carbonOptionKey) != 0 { flags.insert(.maskAlternate) }
        if (modifiers & ShortcutChord.carbonControlKey) != 0 { flags.insert(.maskControl) }
        return flags
    }

    @discardableResult
    private func postKeyChord(keyCode: CGKeyCode, flags: CGEventFlags) -> Bool {
        // Use .privateState so physically held trigger modifiers (e.g. Command) don't pollute
        // synthesized chords like Ctrl+Tab, and tag with syntheticEventMagic so our CGEventTap ignores it.
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            return false
        }
        let magic = TrackpadEventInterceptor.syntheticEventMagic
        down.flags = flags
        up.flags = flags
        down.setIntegerValueField(.eventSourceUserData, value: magic)
        up.setIntegerValueField(.eventSourceUserData, value: magic)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
