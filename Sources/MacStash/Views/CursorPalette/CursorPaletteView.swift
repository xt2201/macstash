import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Floating radial palette that blooms directly at the current mouse cursor location.
/// Supports both click-to-toggle and hover + two-finger scroll scrubbing across
/// Brightness, Volume, Keep Awake, and Pomodoro Timer.
public struct CursorPaletteView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var hoveredSector: CursorSector? = nil
    @State private var isCloseHovered: Bool = false

    private let paletteRadius: CGFloat = 122.0

    public enum CursorSector: CaseIterable {
        case top        // Brightness
        case right      // Volume
        case bottom     // Keep Awake
        case left       // Timer

        var action: ControlAction {
            switch self {
            case .top: return .brightness
            case .right: return .volume
            case .bottom: return .keepAwake
            case .left: return .timer
            }
        }
    }

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let shouldReduceMotion = appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let speedMultiplier = appState.settings.animationSpeedMultiplier

        ZStack {
            // Liquid Glass Backdrop Compass Disc
            Circle()
                .fill(.clear)
                .frame(width: paletteRadius * 2, height: paletteRadius * 2)
                .circularLiquidGlass(
                    tint: activeCausticTint,
                    specularIntensity: 1.2,
                    causticOpacity: 0.24,
                    isHighlighted: hoveredSector != nil
                )
                .animation(
                    DSMotion.spring(
                        response: 0.28,
                        damping: 0.76,
                        speedMultiplier: speedMultiplier,
                        respectReduceMotion: appState.settings.respectReduceMotion
                    ),
                    value: hoveredSector
                )

            // Subtle crosshairs separating the 4 quadrants
            Canvas { context, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let inner: CGFloat = 34
                let outer: CGFloat = paletteRadius - 14
                let lineColor = Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.07)
                for angleDeg in [45.0, 135.0, 225.0, 315.0] {
                    let rad = angleDeg * .pi / 180.0
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + inner * cos(rad), y: c.y + inner * sin(rad)))
                    p.addLine(to: CGPoint(x: c.x + outer * cos(rad), y: c.y + outer * sin(rad)))
                    context.stroke(p, with: .color(lineColor), lineWidth: 0.55)
                }
            }
            .frame(width: paletteRadius * 2, height: paletteRadius * 2)
            .allowsHitTesting(false)

            // Magnetic Polar Sector Wedge illuminating the active quadrant
            if let sector = hoveredSector {
                CompassWedgeShape(
                    centerAngle: .zero,
                    innerRadius: 34,
                    outerRadius: paletteRadius - 6
                )
                .fill(
                    RadialGradient(
                        colors: [activeCausticTint.opacity(0.28), activeCausticTint.opacity(0.06)],
                        center: .center,
                        startRadius: 34,
                        endRadius: paletteRadius
                    )
                )
                .frame(width: paletteRadius * 2, height: paletteRadius * 2)
                .rotationEffect(sectorCenterAngle(for: sector))
                .allowsHitTesting(false)
                .transition(.opacity)
                .animation(
                    DSMotion.snappy(
                        speedMultiplier: speedMultiplier,
                        respectReduceMotion: appState.settings.respectReduceMotion
                    ),
                    value: hoveredSector
                )
            }

            // 1. TOP: Brightness
            sectorButton(
                sector: .top,
                icon: "sun.max.fill",
                label: appState.localized("palette.brightness"),
                readout: "\(Int(round(appState.getValue(for: .brightness) * 100)))%",
                progress: appState.getValue(for: .brightness),
                colors: DSColor.actionGradient(for: .brightness),
                offset: CGSize(width: 0, height: -68)
            ) {
                appState.toggleAction(.brightness)
            }

            // 2. RIGHT: Volume
            sectorButton(
                sector: .right,
                icon: appState.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                label: appState.localized("palette.volume"),
                readout: appState.audio.isMuted ? appState.localized("dial.mute") : "\(Int(round(appState.getValue(for: .volume) * 100)))%",
                progress: appState.audio.isMuted ? 0.0 : appState.getValue(for: .volume),
                colors: DSColor.actionGradient(for: .volume, isMuted: appState.audio.isMuted),
                offset: CGSize(width: 68, height: 0)
            ) {
                appState.toggleAction(.volume)
            }

            // 3. BOTTOM: Keep Awake
            sectorButton(
                sector: .bottom,
                icon: "cup.and.saucer.fill",
                label: appState.localized("palette.keepAwake"),
                readout: appState.keepAwake.formattedRemaining,
                progress: appState.keepAwake.dialProgress,
                colors: DSColor.actionGradient(for: .keepAwake),
                offset: CGSize(width: 0, height: 68)
            ) {
                appState.toggleAction(.keepAwake)
            }

            // 4. LEFT: Focus / Timer
            sectorButton(
                sector: .left,
                icon: appState.isPomodoroRunning ? "pause.fill" : "timer",
                label: appState.localized("palette.timer"),
                readout: appState.formattedTimerTime,
                progress: appState.getValue(for: .timer),
                colors: appState.pomodoroMode == .focus ? DSColor.timerFocusGradient : DSColor.timerBreakGradient,
                offset: CGSize(width: -68, height: 0)
            ) {
                appState.toggleAction(.timer)
            }

            // Center Glass Jewel: Dynamic Compass Hub / Dismiss
            Button(action: {
                withAnimation(DSMotion.snappy(speedMultiplier: speedMultiplier, respectReduceMotion: appState.settings.respectReduceMotion)) {
                    appState.isCursorPalettePresented = false
                }
            }) {
                VStack(spacing: 1) {
                    if let sector = hoveredSector {
                        Image(systemName: sectorIcon(for: sector))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(activeCausticTint)
                        Text(sectorReadout(for: sector))
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .padding(.horizontal, 4)
                    } else {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(isCloseHovered ? .primary : .secondary)
                    }
                }
                .frame(width: 52, height: 52)
                .circularLiquidGlass(
                    tint: isCloseHovered ? .red : activeCausticTint,
                    specularIntensity: 0.95,
                    causticOpacity: 0.22,
                    isHighlighted: isCloseHovered || hoveredSector != nil
                )
                .scaleEffect((isCloseHovered && !shouldReduceMotion) ? 1.08 : 1.0)
                .animation(shouldReduceMotion ? nil : DSMotion.snappy(speedMultiplier: speedMultiplier, respectReduceMotion: appState.settings.respectReduceMotion), value: isCloseHovered)
            }
            .buttonStyle(.plain)
            .help(appState.localized("palette.closeHint"))
            .accessibilityLabel(appState.localized("palette.centerTitle"))
            .accessibilityHint(appState.localized("palette.closeHint"))
            .onHover { isCloseHovered = $0 }
        }
        .background(
            PaletteScrollInterceptor(hoveredSector: $hoveredSector, appState: appState)
        )
        .frame(width: paletteRadius * 2 + 28, height: paletteRadius * 2 + 28)
        .macStashTheme(appState.resolvedColorScheme)
    }

    private func sectorCenterAngle(for sector: CursorSector) -> Angle {
        switch sector {
        case .top: return .degrees(-90)
        case .right: return .degrees(0)
        case .bottom: return .degrees(90)
        case .left: return .degrees(180)
        }
    }

    private func sectorIcon(for sector: CursorSector) -> String {
        switch sector {
        case .top: return "sun.max.fill"
        case .right: return appState.audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill"
        case .bottom: return "cup.and.saucer.fill"
        case .left: return appState.isPomodoroRunning ? "pause.fill" : "timer"
        }
    }

    private func sectorReadout(for sector: CursorSector) -> String {
        switch sector {
        case .top: return "\(Int(round(appState.getValue(for: .brightness) * 100)))%"
        case .right: return appState.audio.isMuted ? appState.localized("dial.mute") : "\(Int(round(appState.getValue(for: .volume) * 100)))%"
        case .bottom: return appState.keepAwake.formattedRemaining
        case .left: return appState.formattedTimerTime
        }
    }

    private var activeCausticTint: Color {
        switch hoveredSector {
        case .top: return Color.orange
        case .right: return appState.audio.isMuted ? Color.red : Color.blue
        case .bottom: return Color.orange
        case .left: return appState.pomodoroMode == .focus ? Color.purple : Color.green
        case .none: return Color.clear
        }
    }

    private func sectorButton(
        sector: CursorSector,
        icon: String,
        label: String,
        readout: String,
        progress: Double,
        colors: [Color],
        offset: CGSize,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredSector == sector
        let primaryColor = colors.first ?? .accentColor

        let shouldReduceMotion = appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return Button(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    // Radial progress ring around icon
                    Circle()
                        .stroke(Color.primary.opacity(0.12), lineWidth: 2.5)
                        .frame(width: 34, height: 34)

                    Circle()
                        .trim(from: 0, to: max(0.0, min(1.0, progress)))
                        .stroke(
                            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .frame(width: 34, height: 34)

                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(
                            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
                        )
                }

                Text(readout)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.primary)

                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 70, height: 64)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        isHovered
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [primaryColor.opacity(0.16), primaryColor.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            : AnyShapeStyle(Color.clear)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .strokeBorder(
                        isHovered ? primaryColor.opacity(0.38) : Color.clear,
                        lineWidth: 0.75
                    )
            )
            .scaleEffect((isHovered && !shouldReduceMotion) ? 1.08 : 1.0)
            .animation(shouldReduceMotion ? nil : DSMotion.snappy(speedMultiplier: appState.settings.animationSpeedMultiplier, respectReduceMotion: appState.settings.respectReduceMotion), value: isHovered)
        }
        .buttonStyle(.plain)
        .offset(offset)
        .help(appState.localized("palette.scrollHint"))
        .accessibilityLabel("\(label): \(readout)")
        .accessibilityHint(appState.localized("palette.scrollHint"))
        .onHover { hovering in
            if hovering {
                hoveredSector = sector
            } else if hoveredSector == sector {
                hoveredSector = nil
            }
        }
    }
}

private struct PaletteScrollInterceptor: NSViewRepresentable {
    @Binding var hoveredSector: CursorPaletteView.CursorSector?
    let appState: AppState

    func makeNSView(context: Context) -> ScrollCaptureNSView {
        let view = ScrollCaptureNSView()
        let coordinator = context.coordinator
        view.onScroll = { event in
            handleScroll(event, context: coordinator)
        }
        return view
    }

    func updateNSView(_ nsView: ScrollCaptureNSView, context: Context) {
        let coordinator = context.coordinator
        nsView.onScroll = { event in
            handleScroll(event, context: coordinator)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var accumulator = ScrollDeltaAccumulator()
        var scrubEngine = PrecisionScrubEngine()
    }

    @MainActor
    private func handleScroll(_ event: NSEvent, context: Coordinator) {
        guard appState.scrollAdjustmentEnabled,
              let sector = hoveredSector else { return }

        if event.phase == .began {
            context.scrubEngine.reset()
        }

        if event.hasPreciseScrollingDeltas && !event.momentumPhase.isEmpty {
            return
        }

        if event.phase == .ended || event.phase == .cancelled {
            context.accumulator.reset()
            context.scrubEngine.reset()
            appState.saveSettings()
            return
        }

        let action = sector.action
        let current = appState.getValue(for: action)

        if action == .volume || action == .brightness || action == .keyboardBrightness {
            let baseSensitivity = action == .brightness
                ? BrightnessPolicy.scrollSensitivity(forStepFraction: appState.settings.brightnessStepFraction)
                : 0.005
            guard let delta = context.scrubEngine.processContinuousControlScroll(
                rawDeltaX: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX),
                rawDeltaY: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY),
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                uptime: event.timestamp,
                baseSensitivity: baseSensitivity
            ) else {
                return
            }
            appState.setValue(for: action, value: max(0.0, min(1.0, current + delta)))
            return
        }

        let rawY = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : (event.deltaY * 10.0)
        let rawX = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : (event.deltaX * 10.0)
        let vector = ScrollInputPolicy.normalize(
            rawDeltaX: Double(rawX),
            rawDeltaY: Double(rawY),
            isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice
        )
        guard let next = context.accumulator.apply(
            action: action,
            currentValue: current,
            rawDelta: vector.y + vector.x,
            brightnessStepFraction: appState.settings.brightnessStepFraction
        ) else {
            return
        }
        appState.setValue(for: action, value: next)
    }

    final class ScrollCaptureNSView: NSView {
        var onScroll: ((NSEvent) -> Void)?

        override func scrollWheel(with event: NSEvent) {
            onScroll?(event)
        }
    }
}

private struct CompassWedgeShape: Shape {
    let centerAngle: Angle
    let innerRadius: CGFloat
    let outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let halfSpan = Angle.degrees(44)
        let start = centerAngle - halfSpan
        let end = centerAngle + halfSpan

        var p = Path()
        p.addArc(center: center, radius: outerRadius, startAngle: start, endAngle: end, clockwise: false)
        p.addArc(center: center, radius: innerRadius, startAngle: end, endAngle: start, clockwise: true)
        p.closeSubpath()
        return p
    }
}
