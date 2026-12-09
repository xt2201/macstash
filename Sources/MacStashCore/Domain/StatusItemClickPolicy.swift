import Foundation

/// Resulting action when the user clicks the macOS Menu Bar status item.
public enum StatusItemClickOutcome: Equatable, Sendable {
    case toggleKeepAwake
    case openPopover
    case closePopover
    case ignoreBounce
}

/// Pure policy deciding how primary clicks, two-finger/secondary clicks, and transient
/// `.leftMouseDown` close-bounce intervals map to Menu Bar status item actions.
public enum StatusItemClickPolicy {
    public static let transientCloseBounceWindowSeconds: TimeInterval = 0.15

    public static func resolve(
        isSecondaryClick: Bool,
        isPopoverShown: Bool,
        secondsSincePopoverClosed: TimeInterval
    ) -> StatusItemClickOutcome {
        if isSecondaryClick {
            return .toggleKeepAwake
        }
        if isPopoverShown {
            return .closePopover
        }
        if secondsSincePopoverClosed >= 0 && secondsSincePopoverClosed < transientCloseBounceWindowSeconds {
            return .ignoreBounce
        }
        return .openPopover
    }
}
