import SwiftUI
import AppKit
import MacStashCore

/// Single Source of Truth for visual design tokens across MacStash and SideDock.
public enum DSSpacing {
    public static let xxs: CGFloat = 2.0
    public static let xs: CGFloat = 4.0
    public static let sm: CGFloat = 8.0
    public static let md: CGFloat = 12.0
    public static let lg: CGFloat = 16.0
    public static let xl: CGFloat = 24.0
    public static let xxl: CGFloat = 32.0
}

/// Continuous curve corner radii conforming to Apple Human Interface Guidelines.
public enum DSRadius {
    public static let xs: CGFloat = 5.0
    public static let sm: CGFloat = 8.0
    public static let md: CGFloat = 12.0
    public static let lg: CGFloat = 16.0
    public static let xl: CGFloat = 20.0
    public static let pill: CGFloat = 999.0
}

/// Standardized typography scale with minimum readable thresholds.
public enum DSTypography {
    public static let micro: CGFloat = 10.0
    public static let caption: CGFloat = 11.0
    public static let bodySmall: CGFloat = 12.0
    public static let body: CGFloat = 13.0
    public static let subheadline: CGFloat = 14.0
    public static let headline: CGFloat = 15.0
    public static let title: CGFloat = 18.0
    public static let hero: CGFloat = 22.0
}

/// Motion curves and springs with automatic Reduce Motion handling.
public enum DSMotion {
    /// Computes effective spring response time from a base response and user speed multiplier.
    /// Higher multipliers (> 1.0) make animations faster (shorter response); lower (< 1.0) slow them down.
    public static func effectiveResponse(baseResponse: Double, speedMultiplier: Double) -> Double {
        let clampedSpeed = max(0.5, min(2.0, speedMultiplier))
        return baseResponse / clampedSpeed
    }

    @MainActor
    public static func spring(
        response: Double = 0.24,
        damping: Double = 0.78,
        speedMultiplier: Double = 1.0,
        respectReduceMotion: Bool = true
    ) -> Animation? {
        if respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            return .easeInOut(duration: 0.12)
        }
        return .spring(
            response: effectiveResponse(baseResponse: response, speedMultiplier: speedMultiplier),
            dampingFraction: damping
        )
    }

    @MainActor
    public static func snappy(speedMultiplier: Double = 1.0, respectReduceMotion: Bool = true) -> Animation? {
        spring(response: 0.18, damping: 0.74, speedMultiplier: speedMultiplier, respectReduceMotion: respectReduceMotion)
    }

    @MainActor
    public static func interactive(speedMultiplier: Double = 1.0, respectReduceMotion: Bool = true) -> Animation? {
        spring(response: 0.28, damping: 0.82, speedMultiplier: speedMultiplier, respectReduceMotion: respectReduceMotion)
    }

    @MainActor
    public static func gentle(speedMultiplier: Double = 1.0, respectReduceMotion: Bool = true) -> Animation? {
        spring(response: 0.35, damping: 0.86, speedMultiplier: speedMultiplier, respectReduceMotion: respectReduceMotion)
    }
}

/// Neutral adaptive surface tokens tuned for Liquid Glass 2.0 and Bento 2.0 hierarchy.
public enum DSSurface {
    public static func cardFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.042) : Color.black.opacity(0.028)
    }

    public static func cardElevatedFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.062) : Color.white.opacity(0.72)
    }

    public static func controlWell(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.09) : Color.black.opacity(0.075)
    }

    public static func tileIdleFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.042) : Color.black.opacity(0.032)
    }

    public static func tileActiveFill(tint: Color, for scheme: ColorScheme) -> Color {
        tint.opacity(scheme == .dark ? 0.16 : 0.12)
    }

    public static func pillChipFill(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)
    }
}

/// Hairline optical border tokens for calm, precision-etched separation.
public enum DSBorder {
    public static func hairline(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)
    }

    public static func subtle(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.055)
    }

    public static func specularTop(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.68)
    }
}

/// Semantic functional colors and gradients.
public enum DSColor {
    // Action Gradient Tokens (calibrated 2025/2026 tones)
    public static let volumeGradient: [Color] = [
        Color(red: 0.23, green: 0.61, blue: 1.0),
        Color(red: 0.10, green: 0.42, blue: 1.0)
    ]
    public static let brightnessGradient: [Color] = [
        Color(red: 1.0, green: 0.77, blue: 0.30),
        Color(red: 1.0, green: 0.54, blue: 0.12)
    ]
    public static let keyboardGradient: [Color] = [
        Color(red: 0.25, green: 0.87, blue: 0.82),
        Color(red: 0.12, green: 0.66, blue: 0.75)
    ]
    public static let timerFocusGradient: [Color] = [
        Color(red: 0.72, green: 0.44, blue: 1.0),
        Color(red: 0.48, green: 0.26, blue: 0.96)
    ]
    public static let timerBreakGradient: [Color] = [
        Color(red: 0.24, green: 0.88, blue: 0.61),
        Color(red: 0.09, green: 0.70, blue: 0.45)
    ]
    public static let keepAwakeGradient: [Color] = [
        Color(red: 1.0, green: 0.70, blue: 0.25),
        Color(red: 0.94, green: 0.42, blue: 0.12)
    ]
    public static let mediaPlaybackGradient: [Color] = [
        Color(red: 1.0, green: 0.32, blue: 0.53),
        Color(red: 0.88, green: 0.16, blue: 0.39)
    ]
    public static let defaultMutedGradient: [Color] = [
        Color(red: 1.0, green: 0.35, blue: 0.35),
        Color(red: 0.85, green: 0.15, blue: 0.15)
    ]

    public static func actionGradient(for action: ControlAction, isMuted: Bool = false) -> [Color] {
        if action == .volume && isMuted {
            return defaultMutedGradient
        }
        switch action {
        case .volume: return volumeGradient
        case .brightness: return brightnessGradient
        case .keyboardBrightness: return keyboardGradient
        case .timer: return timerFocusGradient
        case .keepAwake: return keepAwakeGradient
        case .mediaPlayback: return mediaPlaybackGradient
        case .none: return [Color.secondary, Color.secondary.opacity(0.7)]
        }
    }

    public static func actionPrimaryTint(for action: ControlAction, isMuted: Bool = false) -> Color {
        actionGradient(for: action, isMuted: isMuted).first ?? .accentColor
    }
}
