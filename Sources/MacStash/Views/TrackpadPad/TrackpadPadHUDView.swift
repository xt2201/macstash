import SwiftUI
import MacStashCore
import MacStashDesignSystem

public struct TrackpadPadHUDView: View {
    @ObservedObject var coordinator: TrackpadPadCoordinator
    @ObservedObject var appState: AppState
    @Environment(\.colorScheme) private var colorScheme

    public init(coordinator: TrackpadPadCoordinator, appState: AppState) {
        self.coordinator = coordinator
        self.appState = appState
    }

    private var config: TrackpadPadConfig { appState.settings.trackpadPadConfig }
    private var layout: TrackpadZoneLayout { config.layout }
    private var profile: TrackpadPadProfile { coordinator.activeProfile }

    private var activeTint: Color {
        switch coordinator.highlightedZone {
        case .leftSlider:
            return Color(red: 1.0, green: 0.72, blue: 0.12)
        case .rightSlider:
            return Color(red: 0.20, green: 0.78, blue: 0.35)
        case .bottomBar:
            return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .topButton:
            return .cyan
        case .centerCanvas:
            return Color(red: 0.75, green: 0.35, blue: 0.95)
        default:
            return Color(red: 0.04, green: 0.52, blue: 1.0)
        }
    }

    public var body: some View {
        let width = Defaults.TrackpadPad.hudWidthPoints
        let height = Defaults.TrackpadPad.hudHeightPoints

        ZStack {
            ZStack(alignment: .topLeading) {
                topButtonsLayer(width: width, height: height)
                leftSliderLayer(width: width, height: height)
                rightSliderLayer(width: width, height: height)
                centerCanvasLayer(width: width, height: height)
                bottomBarLayer(width: width, height: height)
                strokeOverlayLayer(width: width, height: height)
                contactsLayer(width: width, height: height)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .liquidGlass(
                cornerRadius: 22,
                tint: activeTint,
                specularIntensity: 1.0,
                causticOpacity: coordinator.activeMode.isInteracting ? 0.22 : 0.12,
                shadowRadius: 18,
                isHighlighted: coordinator.activeMode.isInteracting,
                backdropOpacity: config.hudOpacity
            )
            .overlay(alignment: .top) {
                if let fb = coordinator.feedbackBadge {
                    feedbackPill(fb)
                        .offset(y: -14)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .animation(.easeOut(duration: 0.12), value: coordinator.highlightedZone)
            .animation(.easeOut(duration: 0.14), value: coordinator.feedbackBadge != nil)
        }
        .padding(14)
        .macStashTheme(appState.resolvedColorScheme)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(appState.localized("tab.trackpadPad"))
        .accessibilityValue(profile.name)
    }

    // MARK: - Zones

    private func topButtonsLayer(width: CGFloat, height: CGFloat) -> some View {
        let count = max(1, profile.topButtons.count)
        return ForEach(Array(profile.topButtons.enumerated()), id: \.element.id) { index, slot in
            let rect = layout.topButtonRect(index: index, count: count)
            let frame = cgRect(from: rect, width: width, height: height)
            let isActive = coordinator.highlightedZone == .topButton(index: index)

            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? Color.cyan.opacity(0.28) : Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isActive ? Color.cyan.opacity(0.95) : Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.14),
                            lineWidth: isActive ? 1.5 : 0.75
                        )
                )
                .overlay(
                    HStack(spacing: 5) {
                        Image(systemName: slot.symbolName)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(isActive ? .cyan : .primary)
                        if count <= 3 {
                            Text(slot.title)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.primary.opacity(isActive ? 1.0 : 0.85))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 6)
                )
                .frame(width: frame.width, height: frame.height)
                .position(x: frame.midX, y: frame.midY)
        }
    }

    private func leftSliderLayer(width: CGFloat, height: CGFloat) -> some View {
        let rect = layout.leftSliderRect.insetBy(dx: 0.004, dy: 0.012)
        let frame = cgRect(from: rect, width: width, height: height)
        let isActive = coordinator.highlightedZone == .leftSlider
        let amber = Color(red: 1.0, green: 0.74, blue: 0.14)
        let amberDeep = Color(red: 1.0, green: 0.48, blue: 0.0)

        return verticalSliderCapsule(
            frame: frame,
            value: coordinator.leftSliderValue,
            topIcon: profile.leftSliderAction == .brightness ? "sun.max.fill" : profile.leftSliderAction.systemImageName,
            bottomIcon: profile.leftSliderAction == .brightness ? "sun.min.fill" : "minus",
            colors: [amber, amberDeep],
            isActive: isActive
        )
    }

    private func rightSliderLayer(width: CGFloat, height: CGFloat) -> some View {
        let rect = layout.rightSliderRect.insetBy(dx: 0.004, dy: 0.012)
        let frame = cgRect(from: rect, width: width, height: height)
        let isActive = coordinator.highlightedZone == .rightSlider
        let green = Color(red: 0.24, green: 0.84, blue: 0.42)
        let greenDeep = Color(red: 0.10, green: 0.62, blue: 0.28)

        return verticalSliderCapsule(
            frame: frame,
            value: coordinator.rightSliderValue,
            topIcon: profile.rightSliderAction == .volume ? "speaker.wave.3.fill" : profile.rightSliderAction.systemImageName,
            bottomIcon: profile.rightSliderAction == .volume ? "speaker.wave.1.fill" : "minus",
            colors: [green, greenDeep],
            isActive: isActive
        )
    }

    private func verticalSliderCapsule(
        frame: CGRect,
        value: Double,
        topIcon: String,
        bottomIcon: String,
        colors: [Color],
        isActive: Bool
    ) -> some View {
        let clamped = max(0.0, min(1.0, value))
        let pct = Int((clamped * 100.0).rounded())

        return ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.055))

            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [colors[0].opacity(isActive ? 0.72 : 0.42), colors[1].opacity(isActive ? 0.68 : 0.36)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(height: max(8, frame.height * clamped))
                .padding(2)

            VStack {
                Image(systemName: topIcon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isActive ? .white : .primary.opacity(0.8))
                Spacer()
                if isActive {
                    Text("\(pct)%")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }
                Spacer()
                Image(systemName: bottomIcon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isActive ? .white.opacity(0.92) : .primary.opacity(0.72))
            }
            .padding(.vertical, 8)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isActive ? colors[0].opacity(0.95) : colors[0].opacity(0.45),
                    lineWidth: isActive ? 1.6 : 0.9
                )
        )
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    private func bottomBarLayer(width: CGFloat, height: CGFloat) -> some View {
        let rect = layout.bottomBarRect
        let frame = cgRect(from: rect, width: width, height: height)
        let isActive = coordinator.highlightedZone == .bottomBar
        let blue = Color(red: 0.08, green: 0.56, blue: 1.0)
        let clamped = max(0.0, min(1.0, coordinator.bottomBarValue))

        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(blue.opacity(isActive ? 0.24 : 0.14))

            if profile.bottomBarAction == .mediaScrub || profile.bottomBarAction == .keyboardBrightness {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(blue.opacity(isActive ? 0.65 : 0.42))
                    .frame(width: max(10, (frame.width - 4) * clamped))
                    .padding(2)
            }

            HStack(spacing: 6) {
                Image(systemName: profile.bottomBarAction.systemImageName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isActive ? .white : blue)
                Text(profile.bottomBarAction.localizedLabel())
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isActive ? .white : .primary.opacity(0.8))
                Spacer()
                if profile.bottomBarAction == .mediaScrub || profile.bottomBarAction == .keyboardBrightness {
                    Text("\(Int((clamped * 100.0).rounded()))%")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(isActive ? .white : .primary.opacity(0.8))
                } else if profile.bottomBarAction != .disabled {
                    Image(systemName: "arrow.left.and.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(isActive ? .white : .secondary)
                }
            }
            .padding(.horizontal, 10)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(
                    isActive ? blue.opacity(0.95) : blue.opacity(0.42),
                    lineWidth: isActive ? 1.5 : 0.85
                )
        )
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    private func centerCanvasLayer(width: CGFloat, height: CGFloat) -> some View {
        let rect = layout.centerCanvasRect.insetBy(dx: 0.012, dy: 0.014)
        let frame = cgRect(from: rect, width: width, height: height)
        let isDrawing = coordinator.highlightedZone == .centerCanvas

        return ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(isDrawing ? 0.06 : 0.03))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isDrawing ? Color.white.opacity(0.42) : Color.primary.opacity(0.10),
                            style: StrokeStyle(lineWidth: isDrawing ? 1.1 : 0.7, dash: isDrawing ? [] : [4, 4])
                        )
                )

            if coordinator.currentStrokePoints.isEmpty {
                VStack(spacing: 4) {
                    Text(profile.name.uppercased())
                        .font(.system(size: 9.5, weight: .bold))
                        .tracking(0.8)
                        .foregroundColor(.secondary.opacity(0.85))
                    Text(appState.localized("trackpadPad.hud.drawHint"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary.opacity(0.75))
                }
            }
        }
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
    }

    @ViewBuilder
    private func strokeOverlayLayer(width: CGFloat, height: CGFloat) -> some View {
        if coordinator.currentStrokePoints.count >= 2 {
            Canvas { context, size in
                var path = Path()
                for (idx, pt) in coordinator.currentStrokePoints.enumerated() {
                    let p = CGPoint(x: pt.x * size.width, y: (1.0 - pt.y) * size.height)
                    if idx == 0 {
                        path.move(to: p)
                    } else {
                        path.addLine(to: p)
                    }
                }
                context.stroke(
                    path,
                    with: .color(Color.white.opacity(0.32)),
                    style: StrokeStyle(lineWidth: 11, lineCap: .round, lineJoin: .round)
                )
                context.stroke(
                    path,
                    with: .color(Color.white),
                    style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round)
                )
            }
            .frame(width: width, height: height)
            .allowsHitTesting(false)
        }
    }

    private func contactsLayer(width: CGFloat, height: CGFloat) -> some View {
        ForEach(coordinator.activeContacts, id: \.id) { contact in
            let px = contact.position.x * width
            let py = (1.0 - contact.position.y) * height
            Circle()
                .fill(Color.white.opacity(0.85))
                .frame(width: 12, height: 12)
                .overlay(
                    Circle()
                        .strokeBorder(activeTint, lineWidth: 2)
                )
                .shadow(color: activeTint.opacity(0.55), radius: 6)
                .position(x: px, y: py)
                .allowsHitTesting(false)
        }
    }

    private func feedbackPill(_ fb: TrackpadPadActionExecutor.ExecutionFeedback) -> some View {
        HStack(spacing: 6) {
            Image(systemName: fb.symbolName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(colorFromHex(fb.tintHex))
            Text(fb.title)
                .font(.system(size: 11, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(colorFromHex(fb.tintHex).opacity(0.45), lineWidth: 0.9)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 8, y: 2)
    }

    private func cgRect(from rect: TrackpadNormalizedRect, width: CGFloat, height: CGFloat) -> CGRect {
        let x = rect.minX * width
        let y = (1.0 - rect.maxY) * height
        let w = rect.width * width
        let h = rect.height * height
        return CGRect(x: x, y: y, width: w, height: h)
    }

    private func colorFromHex(_ hex: String) -> Color {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6, let val = UInt64(cleaned, radix: 16) else { return .accentColor }
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}
