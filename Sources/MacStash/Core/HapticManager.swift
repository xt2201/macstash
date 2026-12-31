import AppKit

public enum HapticIntensity: String, CaseIterable, Identifiable, Codable {
    case off = "Off"
    case subtle = "Subtle"
    case medium = "Medium"
    case strong = "Strong"

    public var id: String { rawValue }
}

/// Provides tactile trackpad feedback for dial rotations and slider steps
@MainActor
public final class HapticManager {
    public static let shared = HapticManager()

    private init() {}

    /// Perform a tactile click when crossing an increment notch
    public func performDetentTick(intensity: HapticIntensity = .medium) {
        guard intensity != .off else { return }

        switch intensity {
        case .subtle:
            NSHapticFeedbackManager.defaultPerformer.perform(
                .alignment,
                performanceTime: .now
            )
        case .medium:
            NSHapticFeedbackManager.defaultPerformer.perform(
                .levelChange,
                performanceTime: .now
            )
        case .strong:
            NSHapticFeedbackManager.defaultPerformer.perform(
                .generic,
                performanceTime: .now
            )
        case .off:
            break
        }
    }

    /// Perform a pronounced click when hitting minimum or maximum bounds
    public func performBoundaryClick(intensity: HapticIntensity = .medium) {
        guard intensity != .off else { return }
        let pattern: NSHapticFeedbackManager.FeedbackPattern = switch intensity {
        case .subtle: .alignment
        case .medium: .levelChange
        case .strong: .generic
        case .off: .alignment
        }
        NSHapticFeedbackManager.defaultPerformer.perform(
            pattern,
            performanceTime: .now
        )
    }

    /// Perform a crisp confirmation pulse when a Trackpad Pad button or shape gesture fires
    public func performConfirmationPulse(intensity: HapticIntensity = .medium) {
        guard intensity != .off else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(
            intensity == .subtle ? .alignment : .generic,
            performanceTime: .now
        )
        let delay: TimeInterval = 0.055
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            NSHapticFeedbackManager.defaultPerformer.perform(
                intensity == .strong ? .generic : .levelChange,
                performanceTime: .now
            )
        }
    }
}
