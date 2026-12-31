import Foundation

/// Normalized trackpad coordinate in `[0, 1]^2`.
/// `x`: 0 (left) -> 1 (right); `y`: 0 (bottom) -> 1 (top), matching MultitouchSupport native space.
public struct TrackpadPoint: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: TrackpadPoint) -> Double {
        let dx = x - other.x
        let dy = y - other.y
        return (dx * dx + dy * dy).squareRoot()
    }

    public func clamped() -> TrackpadPoint {
        TrackpadPoint(
            x: max(0.0, min(1.0, x)),
            y: max(0.0, min(1.0, y))
        )
    }

    public var isFinite: Bool {
        x.isFinite && y.isFinite
    }
}

public enum TrackpadTouchState: Int32, Codable, Equatable, Sendable {
    case notTracking = 0
    case startInRange = 1
    case hoverInRange = 2
    case makeTouch = 3
    case touching = 4
    case breakTouch = 5
    case lingerInRange = 6
    case outOfRange = 7

    public var isActiveContact: Bool {
        self == .makeTouch || self == .touching
    }
}

public struct TrackpadContact: Equatable, Sendable {
    public let id: Int32
    public let state: TrackpadTouchState
    public let position: TrackpadPoint
    public let velocity: TrackpadPoint
    public let size: Double
    public let timestamp: Double

    public init(
        id: Int32,
        state: TrackpadTouchState,
        position: TrackpadPoint,
        velocity: TrackpadPoint = TrackpadPoint(x: 0, y: 0),
        size: Double = 0,
        timestamp: Double = 0
    ) {
        self.id = id
        self.state = state
        self.position = position
        self.velocity = velocity
        self.size = size
        self.timestamp = timestamp
    }
}

public struct TrackpadFrame: Equatable, Sendable {
    public let deviceID: UInt64
    public let isBuiltIn: Bool
    public let timestamp: Double
    public let contacts: [TrackpadContact]

    public init(
        deviceID: UInt64,
        isBuiltIn: Bool,
        timestamp: Double,
        contacts: [TrackpadContact]
    ) {
        self.deviceID = deviceID
        self.isBuiltIn = isBuiltIn
        self.timestamp = timestamp
        self.contacts = contacts
    }

    public var activeContacts: [TrackpadContact] {
        contacts.filter { $0.state.isActiveContact }
    }
}

public enum TrackpadModifierTrigger: String, CaseIterable, Identifiable, Codable, Sendable {
    case command
    case option
    case control
    case controlOption
    case commandOption

    public var id: String { rawValue }

    public func localizedLabel(language: String? = nil) -> String {
        let isVi = (language ?? LocalizationService.shared.effectiveLanguage) == "vi"
        switch self {
        case .command: return "Command"
        case .option: return "Option"
        case .control: return "Control"
        case .controlOption: return isVi ? "Control + Option" : "Control + Option"
        case .commandOption: return isVi ? "Command + Option" : "Command + Option"
        }
    }

    public var symbolBadge: String {
        switch self {
        case .command: return "Cmd"
        case .option: return "Opt"
        case .control: return "Ctrl"
        case .controlOption: return "Ctrl+Opt"
        case .commandOption: return "Cmd+Opt"
        }
    }
}

public enum TrackpadSliderMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case relative
    case absolute

    public var id: String { rawValue }

    public func localizedLabel(language: String? = nil) -> String {
        let isVi = (language ?? LocalizationService.shared.effectiveLanguage) == "vi"
        switch self {
        case .relative: return isVi ? "Tương đối (không nhảy nấc)" : "Relative (no jump)"
        case .absolute: return isVi ? "Tuyệt đối (theo vị trí ngón)" : "Absolute (finger position)"
        }
    }
}

public enum TrackpadBottomBarAction: String, CaseIterable, Identifiable, Codable, Sendable {
    case mediaScrub
    case switchTabs
    case switchWindows
    case keyboardBrightness
    case disabled

    public var id: String { rawValue }

    public func localizedLabel(language: String? = nil) -> String {
        let isVi = (language ?? LocalizationService.shared.effectiveLanguage) == "vi"
        switch self {
        case .mediaScrub: return isVi ? "Tua media" : "Media Scrub"
        case .switchTabs: return isVi ? "Chuyển tab" : "Switch Tabs"
        case .switchWindows: return isVi ? "Chuyển cửa sổ" : "Switch Windows"
        case .keyboardBrightness: return isVi ? "Đèn nền bàn phím" : "Keyboard Backlight"
        case .disabled: return isVi ? "Tắt" : "Disabled"
        }
    }

    public var systemImageName: String {
        switch self {
        case .mediaScrub: return "timeline.selection"
        case .switchTabs: return "rectangle.stack"
        case .switchWindows: return "macwindow.on.rectangle"
        case .keyboardBrightness: return "light.max"
        case .disabled: return "slash.circle"
        }
    }
}

public struct TrackpadNormalizedRect: Equatable, Sendable {
    public let minX: Double
    public let minY: Double
    public let maxX: Double
    public let maxY: Double

    public init(minX: Double, minY: Double, maxX: Double, maxY: Double) {
        self.minX = minX
        self.minY = minY
        self.maxX = maxX
        self.maxY = maxY
    }

    public var width: Double { max(0.0, maxX - minX) }
    public var height: Double { max(0.0, maxY - minY) }
    public var midX: Double { (minX + maxX) * 0.5 }
    public var midY: Double { (minY + maxY) * 0.5 }

    public func contains(_ point: TrackpadPoint) -> Bool {
        point.x >= minX && point.x <= maxX && point.y >= minY && point.y <= maxY
    }

    public func insetBy(dx: Double, dy: Double) -> TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: minX + dx,
            minY: minY + dy,
            maxX: maxX - dx,
            maxY: maxY - dy
        )
    }

    public func expandedBy(dx: Double, dy: Double) -> TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: minX - dx,
            minY: minY - dy,
            maxX: maxX + dx,
            maxY: maxY + dy
        )
    }
}
