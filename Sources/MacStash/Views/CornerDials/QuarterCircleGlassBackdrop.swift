import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct QuarterCircleGlassBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    public let corner: CornerPosition
    public let dialSize: CGFloat
    public let tint: Color

    public init(corner: CornerPosition, dialSize: CGFloat, tint: Color) {
        self.corner = corner
        self.dialSize = dialSize
        self.tint = tint
    }

    private var isDark: Bool { colorScheme == .dark }
    private var reduceTransparency: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    public var body: some View {
        ZStack {
            if reduceTransparency {
                QuarterCircleBackdrop(corner: corner)
                    .fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16) : Color(red: 0.94, green: 0.95, blue: 0.97))
            } else {
                // Layer 1: Frosted refractive glass substrate (Liquid Glass 2.0)
                QuarterCircleBackdrop(corner: corner)
                    .fill(.ultraThinMaterial)

                QuarterCircleBackdrop(corner: corner)
                    .fill(isDark ? Color.black.opacity(0.11) : Color.white.opacity(0.19))

                // Layer 2: Soft caustic ambient reflection originating from screen vertex
                QuarterCircleBackdrop(corner: corner)
                    .fill(
                        RadialGradient(
                            colors: [
                                tint.opacity(0.20),
                                tint.opacity(0.05),
                                Color.clear
                            ],
                            center: unitPoint(for: corner),
                            startRadius: 15,
                            endRadius: dialSize * 0.95
                        )
                    )

                // Layer 3: Delicate surface gloss sheen
                QuarterCircleBackdrop(corner: corner)
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(isDark ? 0.09 : 0.26), location: 0.0),
                                .init(color: Color.white.opacity(0.02), location: 0.34),
                                .init(color: Color.clear, location: 0.62)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }

            // Layer 4: Precision hairline perimeter bevel
            QuarterCircleBackdrop(corner: corner)
                .stroke(
                    LinearGradient(
                        stops: [
                            .init(color: Color.white.opacity(isDark ? 0.42 : 0.72), location: 0.0),
                            .init(color: Color.primary.opacity(0.10), location: 0.45),
                            .init(color: Color.primary.opacity(0.04), location: 0.8),
                            .init(color: tint.opacity(0.26), location: 1.0)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .frame(width: dialSize, height: dialSize)
        .shadow(color: Color.black.opacity(isDark ? 0.24 : 0.10), radius: 4, x: 0, y: 2)
        .shadow(color: Color.black.opacity(isDark ? 0.28 : 0.13), radius: 14, x: 0, y: 5)
        .shadow(color: tint == .clear ? Color.clear : tint.opacity(0.12), radius: 10, x: 0, y: 0)
    }

    private func unitPoint(for corner: CornerPosition) -> UnitPoint {
        switch corner {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        }
    }
}

public struct QuarterCircleBackdrop: Shape {
    public let corner: CornerPosition

    public init(corner: CornerPosition) {
        self.corner = corner
    }

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        switch corner {
        case .topLeft:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addArc(
                center: CGPoint(x: rect.minX, y: rect.minY),
                radius: rect.width,
                startAngle: .degrees(0),
                endAngle: .degrees(90),
                clockwise: false
            )
            path.closeSubpath()
        case .topRight:
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addArc(
                center: CGPoint(x: rect.maxX, y: rect.minY),
                radius: rect.width,
                startAngle: .degrees(180),
                endAngle: .degrees(90),
                clockwise: true
            )
            path.closeSubpath()
        case .bottomLeft:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addArc(
                center: CGPoint(x: rect.minX, y: rect.maxY),
                radius: rect.width,
                startAngle: .degrees(270),
                endAngle: .degrees(360),
                clockwise: false
            )
            path.closeSubpath()
        case .bottomRight:
            path.move(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addArc(
                center: CGPoint(x: rect.maxX, y: rect.maxY),
                radius: rect.width,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
            path.closeSubpath()
        }
        return path
    }
}
