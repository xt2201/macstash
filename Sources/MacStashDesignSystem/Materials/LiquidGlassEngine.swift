import SwiftUI
import AppKit

/// Apple-grade Liquid Glass optical styling system with automatic Light/Dark adaptive contrast
/// and system Reduce Transparency accessibility support.
public struct LiquidGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public var cornerRadius: CGFloat
    public var tint: Color
    public var specularIntensity: Double
    public var causticOpacity: Double
    public var shadowRadius: CGFloat
    public var isHighlighted: Bool
    public var backdropOpacity: Double

    public init(
        cornerRadius: CGFloat = DSRadius.lg,
        tint: Color = .clear,
        specularIntensity: Double = 1.0,
        causticOpacity: Double = 0.16,
        shadowRadius: CGFloat = 16,
        isHighlighted: Bool = false,
        backdropOpacity: Double = 1.0
    ) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.specularIntensity = specularIntensity
        self.causticOpacity = causticOpacity
        self.shadowRadius = shadowRadius
        self.isHighlighted = isHighlighted
        self.backdropOpacity = backdropOpacity
    }

    private var isDark: Bool { colorScheme == .dark }
    private var reduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    if reduceTransparency {
                        // High-contrast solid fallback for accessibility
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16) : Color(red: 0.94, green: 0.95, blue: 0.97))
                    } else {
                        // Layer 1: Frosted refractive substrate
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(.ultraThinMaterial)

                        // Subtle contrast stabilizer for crisp translucency over noisy wallpapers (Liquid Glass 2.0)
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(isDark ? Color.black.opacity(0.11) : Color.white.opacity(0.19))

                        // Layer 2: Caustic ambient color tint
                        if tint != .clear {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(
                                    RadialGradient(
                                        colors: [
                                            tint.opacity(isHighlighted ? causticOpacity * 1.38 : causticOpacity * 0.92),
                                            tint.opacity(causticOpacity * 0.28),
                                            Color.clear
                                        ],
                                        center: .topLeading,
                                        startRadius: 8,
                                        endRadius: 220
                                    )
                                )
                        }

                        // Layer 3: Delicate top-leading optical sheen
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity((isDark ? 0.09 : 0.24) * specularIntensity), location: 0.0),
                                        .init(color: Color.white.opacity((isDark ? 0.02 : 0.05) * specularIntensity), location: 0.28),
                                        .init(color: Color.clear, location: 0.55)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
                .opacity(backdropOpacity)
            )
            .overlay(
                // Layer 4: Dual-rim optical hairline (outer precision rim + inner top-edge light catch)
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(isHighlighted ? 0.62 * specularIntensity : (isDark ? 0.34 : 0.62) * specularIntensity), location: 0.0),
                                    .init(color: (isDark ? Color.white : Color.primary).opacity(0.08 * specularIntensity), location: 0.45),
                                    .init(color: Color.primary.opacity(isDark ? 0.04 : 0.06), location: 0.78),
                                    .init(color: (tint == .clear ? Color.primary : tint).opacity(isHighlighted ? 0.42 : 0.18), location: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: isHighlighted ? 1.15 : 0.75
                        )

                    RoundedRectangle(cornerRadius: max(1, cornerRadius - 0.75), style: .continuous)
                        .inset(by: 0.75)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: Color.white.opacity(isDark ? 0.14 : 0.45), location: 0.0),
                                    .init(color: Color.clear, location: 0.28)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.5
                        )
                }
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.24 : 0.10),
                radius: 4,
                x: 0,
                y: 2
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.28 : 0.12),
                radius: shadowRadius,
                x: 0,
                y: shadowRadius * 0.42
            )
            .shadow(
                color: tint == .clear ? Color.clear : tint.opacity(isHighlighted ? 0.18 : 0.07),
                radius: shadowRadius * 0.7,
                x: 0,
                y: 0
            )
    }
}

/// Circular Liquid Glass modifier for badges, satellite micro-buttons, and circular dials.
public struct CircularLiquidGlassModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    public var tint: Color
    public var specularIntensity: Double
    public var causticOpacity: Double
    public var isHighlighted: Bool

    public init(
        tint: Color = .clear,
        specularIntensity: Double = 1.0,
        causticOpacity: Double = 0.20,
        isHighlighted: Bool = false
    ) {
        self.tint = tint
        self.specularIntensity = specularIntensity
        self.causticOpacity = causticOpacity
        self.isHighlighted = isHighlighted
    }

    private var isDark: Bool { colorScheme == .dark }
    private var reduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    if reduceTransparency {
                        Circle()
                            .fill(isDark ? Color(red: 0.14, green: 0.15, blue: 0.18) : Color(red: 0.92, green: 0.93, blue: 0.96))
                    } else {
                        Circle()
                            .fill(.ultraThinMaterial)

                        Circle()
                            .fill(isDark ? Color.black.opacity(0.10) : Color.white.opacity(0.18))

                        if tint != .clear {
                            GeometryReader { geo in
                                let dynamicEndRadius = max(50.0, max(geo.size.width, geo.size.height) * 0.65)
                                Circle()
                                    .fill(
                                        RadialGradient(
                                            colors: [
                                                tint.opacity(isHighlighted ? causticOpacity * 1.45 : causticOpacity * 0.92),
                                                Color.clear
                                            ],
                                            center: .topLeading,
                                            startRadius: 2,
                                            endRadius: dynamicEndRadius
                                        )
                                    )
                            }
                        }

                        Circle()
                            .fill(
                                LinearGradient(
                                    stops: [
                                        .init(color: Color.white.opacity((isDark ? 0.13 : 0.30) * specularIntensity), location: 0.0),
                                        .init(color: Color.clear, location: 0.52)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                }
            )
            .overlay(
                Circle()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(isHighlighted ? 0.68 : (isDark ? 0.38 : 0.66) * specularIntensity), location: 0.0),
                                .init(color: Color.primary.opacity(isDark ? 0.10 * specularIntensity : 0.08 * specularIntensity), location: 0.55),
                                .init(color: (tint == .clear ? Color.primary : tint).opacity(isHighlighted ? 0.36 : 0.22), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isHighlighted ? 1.2 : 0.85
                    )
            )
            .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.09), radius: 2.5, x: 0, y: 1.5)
            .shadow(color: Color.black.opacity(isDark ? 0.24 : 0.11), radius: 7, x: 0, y: 3.5)
    }
}

public struct OptionalPreferredColorSchemeModifier: ViewModifier {
    public let colorScheme: ColorScheme?

    public func body(content: Content) -> some View {
        if let scheme = colorScheme {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}

extension View {
    /// Applies the Apple Liquid Glass visual styling to any rectangular or rounded view
    public func liquidGlass(
        cornerRadius: CGFloat = DSRadius.lg,
        tint: Color = .clear,
        specularIntensity: Double = 1.0,
        causticOpacity: Double = 0.16,
        shadowRadius: CGFloat = 16,
        isHighlighted: Bool = false,
        backdropOpacity: Double = 1.0
    ) -> some View {
        self.modifier(
            LiquidGlassModifier(
                cornerRadius: cornerRadius,
                tint: tint,
                specularIntensity: specularIntensity,
                causticOpacity: causticOpacity,
                shadowRadius: shadowRadius,
                isHighlighted: isHighlighted,
                backdropOpacity: backdropOpacity
            )
        )
    }

    /// Applies the circular Apple Liquid Glass styling to any circular button, badge, or dial
    public func circularLiquidGlass(
        tint: Color = .clear,
        specularIntensity: Double = 1.0,
        causticOpacity: Double = 0.20,
        isHighlighted: Bool = false
    ) -> some View {
        self.modifier(
            CircularLiquidGlassModifier(
                tint: tint,
                specularIntensity: specularIntensity,
                causticOpacity: causticOpacity,
                isHighlighted: isHighlighted
            )
        )
    }

    /// Applies an optional light/dark color scheme override when user picks an explicit theme in Settings.
    public func macStashTheme(_ scheme: ColorScheme?) -> some View {
        self.modifier(OptionalPreferredColorSchemeModifier(colorScheme: scheme))
    }
}
