import SwiftUI
import AppKit

/// Color-coded capsule slider for Menu Bar hardware channels (Volume, Brightness, Keyboard).
/// Supports instant click-to-jump and 120Hz smooth dragging without relying on generic system blue sliders.
public struct TactileHardwareSlider: View {
    @Binding public var value: Double
    public var gradientColors: [Color]
    public var isDimmed: Bool
    public var accessibilityLabel: String

    @State private var isDragging: Bool = false
    @State private var isHovered: Bool = false

    public init(
        value: Binding<Double>,
        gradientColors: [Color],
        isDimmed: Bool = false,
        accessibilityLabel: String = ""
    ) {
        self._value = value
        self.gradientColors = gradientColors
        self.isDimmed = isDimmed
        self.accessibilityLabel = accessibilityLabel
    }

    private var clampedValue: Double {
        max(0.0, min(1.0, value))
    }

    private var primaryTint: Color {
        gradientColors.first ?? .accentColor
    }

    public var body: some View {
        GeometryReader { geo in
            let w = max(1.0, geo.size.width)
            let h = geo.size.height
            let thumbSize: CGFloat = 12.0
            let thumbRadius = thumbSize * 0.5
            let usableW = max(1.0, w - thumbSize)
            let thumbCenterX = thumbRadius + usableW * CGFloat(clampedValue)
            let fillWidth = max(thumbRadius, thumbCenterX)

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: w, height: 6)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isDimmed ? [Color.secondary.opacity(0.5), Color.secondary.opacity(0.3)] : gradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth, height: 6)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(
                        Circle()
                            .strokeBorder(primaryTint.opacity(isDragging || isHovered ? 0.7 : 0.15), lineWidth: 1.0)
                    )
                    .shadow(color: Color.black.opacity(0.28), radius: isDragging ? 3.5 : 2.0, y: 1)
                    .scaleEffect(isDragging ? 1.15 : (isHovered ? 1.06 : 1.0))
                    .animation(.spring(response: 0.16, dampingFraction: 0.78), value: isDragging || isHovered)
                    .position(x: thumbCenterX, y: h * 0.5)
            }
            .frame(width: w, height: h, alignment: .leading)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        isDragging = true
                        let fraction = (gesture.location.x - thumbRadius) / usableW
                        value = max(0.0, min(1.0, Double(fraction)))
                    }
                    .onEnded { gesture in
                        let fraction = (gesture.location.x - thumbRadius) / usableW
                        value = max(0.0, min(1.0, Double(fraction)))
                        isDragging = false
                    }
            )
            .onHover { isHovered = $0 }
        }
        .frame(height: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(Int(round(clampedValue * 100)))%")
    }
}
