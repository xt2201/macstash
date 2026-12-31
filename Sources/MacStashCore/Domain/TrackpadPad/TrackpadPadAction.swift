import Foundation

public enum TrackpadPadAction: Codable, Equatable, Hashable, Sendable {
    case captureScreenshot
    case togglePlayPause
    case nextTrack
    case previousTrack
    case lockScreen
    case toggleDarkMode
    case toggleMicMute
    case toggleOutputMute
    case toggleKeepAwake
    case togglePomodoro
    case toggleSecondDock
    case toggleScreenshotShelf
    case showRadialLauncher
    case showCursorPalette
    case sleepDisplays
    case launchApp(bundleID: String, appName: String)
    case openPathOrURL(target: String, label: String)
    case sendKeyChord(chord: String, label: String)
    case none

    public static let simpleActionCases: [TrackpadPadAction] = [
        .captureScreenshot,
        .togglePlayPause,
        .nextTrack,
        .previousTrack,
        .lockScreen,
        .toggleDarkMode,
        .toggleMicMute,
        .toggleOutputMute,
        .toggleKeepAwake,
        .togglePomodoro,
        .toggleSecondDock,
        .toggleScreenshotShelf,
        .showRadialLauncher,
        .showCursorPalette,
        .sleepDisplays,
        .none
    ]

    public var kindIdentifier: String {
        switch self {
        case .captureScreenshot: return "captureScreenshot"
        case .togglePlayPause: return "togglePlayPause"
        case .nextTrack: return "nextTrack"
        case .previousTrack: return "previousTrack"
        case .lockScreen: return "lockScreen"
        case .toggleDarkMode: return "toggleDarkMode"
        case .toggleMicMute: return "toggleMicMute"
        case .toggleOutputMute: return "toggleOutputMute"
        case .toggleKeepAwake: return "toggleKeepAwake"
        case .togglePomodoro: return "togglePomodoro"
        case .toggleSecondDock: return "toggleSecondDock"
        case .toggleScreenshotShelf: return "toggleScreenshotShelf"
        case .showRadialLauncher: return "showRadialLauncher"
        case .showCursorPalette: return "showCursorPalette"
        case .sleepDisplays: return "sleepDisplays"
        case .launchApp: return "launchApp"
        case .openPathOrURL: return "openPathOrURL"
        case .sendKeyChord: return "sendKeyChord"
        case .none: return "none"
        }
    }

    public static func defaultAction(forKind kind: String) -> TrackpadPadAction {
        switch kind {
        case "captureScreenshot": return .captureScreenshot
        case "togglePlayPause": return .togglePlayPause
        case "nextTrack": return .nextTrack
        case "previousTrack": return .previousTrack
        case "lockScreen": return .lockScreen
        case "toggleDarkMode": return .toggleDarkMode
        case "toggleMicMute": return .toggleMicMute
        case "toggleOutputMute": return .toggleOutputMute
        case "toggleKeepAwake": return .toggleKeepAwake
        case "togglePomodoro": return .togglePomodoro
        case "toggleSecondDock": return .toggleSecondDock
        case "toggleScreenshotShelf": return .toggleScreenshotShelf
        case "showRadialLauncher": return .showRadialLauncher
        case "showCursorPalette": return .showCursorPalette
        case "sleepDisplays": return .sleepDisplays
        case "launchApp": return .launchApp(bundleID: "com.apple.finder", appName: "Finder")
        case "openPathOrURL": return .openPathOrURL(target: "https://", label: "Link")
        case "sendKeyChord": return .sendKeyChord(chord: "Command+Shift+M", label: "Shortcut")
        default: return .none
        }
    }

    public var defaultSymbolName: String {
        switch self {
        case .captureScreenshot: return "viewfinder"
        case .togglePlayPause: return "playpause.fill"
        case .nextTrack: return "forward.fill"
        case .previousTrack: return "backward.fill"
        case .lockScreen: return "lock.fill"
        case .toggleDarkMode: return "moon.fill"
        case .toggleMicMute: return "mic.slash.fill"
        case .toggleOutputMute: return "speaker.slash.fill"
        case .toggleKeepAwake: return "cup.and.saucer.fill"
        case .togglePomodoro: return "timer"
        case .toggleSecondDock: return "dock.rectangle"
        case .toggleScreenshotShelf: return "photo.stack.fill"
        case .showRadialLauncher: return "circle.grid.hex.fill"
        case .showCursorPalette: return "dial.medium.fill"
        case .sleepDisplays: return "display"
        case .launchApp: return "app.badge.fill"
        case .openPathOrURL: return "link"
        case .sendKeyChord: return "command"
        case .none: return "slash.circle"
        }
    }

    public func shortDisplayName(language: String? = nil) -> String {
        let isVi = (language ?? LocalizationService.shared.effectiveLanguage) == "vi"
        switch self {
        case .captureScreenshot: return isVi ? "Chụp màn hình" : "Screenshot"
        case .togglePlayPause: return isVi ? "Phát / Dừng" : "Play / Pause"
        case .nextTrack: return isVi ? "Bài tiếp" : "Next Track"
        case .previousTrack: return isVi ? "Bài trước" : "Previous"
        case .lockScreen: return isVi ? "Khóa máy" : "Lock Screen"
        case .toggleDarkMode: return isVi ? "Chế độ tối" : "Dark Mode"
        case .toggleMicMute: return isVi ? "Tắt / Bật mic" : "Mic Mute"
        case .toggleOutputMute: return isVi ? "Tắt tiếng" : "Mute Audio"
        case .toggleKeepAwake: return isVi ? "Giữ máy thức" : "Keep Awake"
        case .togglePomodoro: return "Pomodoro"
        case .toggleSecondDock: return "Second Dock"
        case .toggleScreenshotShelf: return isVi ? "Kệ ảnh chụp" : "Shelf"
        case .showRadialLauncher: return isVi ? "Vòng ứng dụng" : "App Launcher"
        case .showCursorPalette: return isVi ? "Bảng trỏ chuột" : "Cursor Palette"
        case .sleepDisplays: return isVi ? "Tắt màn hình" : "Sleep Displays"
        case .launchApp(_, let appName): return appName.isEmpty ? (isVi ? "Mở ứng dụng" : "Launch App") : appName
        case .openPathOrURL(_, let label): return label.isEmpty ? (isVi ? "Mở đường dẫn" : "Open Link") : label
        case .sendKeyChord(let chord, let label): return label.isEmpty ? chord : label
        case .none: return isVi ? "Không gán" : "Disabled"
        }
    }
}

public struct TrackpadPadButtonSlot: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var title: String
    public var symbolName: String
    public var action: TrackpadPadAction

    public init(
        id: UUID = UUID(),
        title: String,
        symbolName: String? = nil,
        action: TrackpadPadAction
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName ?? action.defaultSymbolName
        self.action = action
    }
}
