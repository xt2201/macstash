import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Liquid Glass Radial Wheel App Launcher & Switcher view.
public struct RadialLauncherView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var launcher = RadialLauncherManager.shared
    @Environment(\.colorScheme) private var colorScheme

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let cfg = launcher.config
        let items = launcher.activeItems
        let radius = cfg.wheelRadiusPoints
        let diameter = radius * 2.0
        let ringRadius = launcher.ringRadius
        let shouldReduceMotion = appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let activeTint: Color = launcher.activeMode == .runningApps ? .mint : .cyan

        ZStack {
            // 1. Liquid Glass Wheel Backdrop
            Circle()
                .fill(.clear)
                .frame(width: diameter, height: diameter)
                .circularLiquidGlass(
                    tint: activeTint,
                    specularIntensity: 1.2,
                    causticOpacity: 0.22,
                    isHighlighted: launcher.selectedIndex != nil
                )

            // 2. Subtle Radial Dividers
            if items.count > 1 {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
                    let innerR = cfg.deadZoneRadiusPoints + 2.0
                    let outerR = radius - 10.0
                    let strokeColor = Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.09)
                    for i in 0..<items.count {
                        let bounds = RadialWheelGeometry.wedgeAngles(index: i, count: items.count)
                        var path = Path()
                        path.move(to: CGPoint(x: center.x + innerR * CGFloat(cos(bounds.start)), y: center.y + innerR * CGFloat(sin(bounds.start))))
                        path.addLine(to: CGPoint(x: center.x + outerR * CGFloat(cos(bounds.start)), y: center.y + outerR * CGFloat(sin(bounds.start))))
                        context.stroke(path, with: .color(strokeColor), lineWidth: 0.75)
                    }
                }
                .frame(width: diameter, height: diameter)
                .allowsHitTesting(false)
            }

            // 3. Wedge Highlight Sector for Selected Slot
            if let sel = launcher.selectedIndex, items.indices.contains(sel) {
                let bounds = RadialWheelGeometry.wedgeAngles(index: sel, count: items.count)
                RadialWedgeShape(
                    startAngle: .radians(bounds.start),
                    endAngle: .radians(bounds.end),
                    innerRadius: cfg.deadZoneRadiusPoints + 2.0,
                    outerRadius: radius - 4.0
                )
                .fill(
                    RadialGradient(
                        colors: [activeTint.opacity(0.28), activeTint.opacity(0.08)],
                        center: .center,
                        startRadius: cfg.deadZoneRadiusPoints,
                        endRadius: radius
                    )
                )
                .frame(width: diameter, height: diameter)
                .allowsHitTesting(false)
                .animation(
                    shouldReduceMotion ? .easeInOut(duration: 0.1) : .spring(response: 0.2, dampingFraction: 0.8),
                    value: sel
                )
            }

            // 4. Radial App / File / Folder Slots
            if items.isEmpty {
                Text(launcher.activeMode == .customPalette ? appState.localized("launcher.emptyPalette") : appState.localized("launcher.emptyRunning"))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .offset(y: -ringRadius * 0.7)
            } else {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let offset = RadialWheelGeometry.slotCenter(index: index, count: items.count, ringRadius: ringRadius)
                    let isSelected = (launcher.selectedIndex == index)
                    let isRunning = cfg.showRunningIndicators && (launcher.activeMode == .runningApps || launcher.isRunning(item))
                    let isFrontmost = item.bundleIdentifier != nil && item.bundleIdentifier == launcher.frontmostBundleID
                    let badgeText: String? = {
                        if let k = item.customShortcutKey, !k.isEmpty { return k.uppercased() }
                        return index < 9 ? "\(index + 1)" : nil
                    }()

                    RadialLauncherSlotView(
                        item: item,
                        icon: launcher.icon(for: item),
                        iconSize: cfg.iconSizePoints,
                        isSelected: isSelected,
                        isRunning: isRunning,
                        isFrontmost: isFrontmost,
                        badgeText: badgeText,
                        tint: activeTint,
                        reduceMotion: shouldReduceMotion
                    ) {
                        let opt = NSEvent.modifierFlags.contains(.option)
                        if launcher.activateItem(item, optionHeld: opt) {
                            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                            appState.sound.playAccent(enabled: appState.isSoundEnabled)
                            if cfg.hideAfterLaunch {
                                ScreenManager.shared.dismissRadialLauncher()
                            }
                        }
                    }
                    .offset(x: offset.x, y: offset.y)
                }
            }

            // 5. Center Hub Jewel (Mode Switcher & Selected Item Readout)
            centerHub(items: items, deadZoneRadius: cfg.deadZoneRadiusPoints, tint: activeTint, showLabels: cfg.showLabelsOnHover)
        }
        .frame(width: launcher.panelDiameter, height: launcher.panelDiameter)
        .macStashTheme(appState.resolvedColorScheme)
    }

    @ViewBuilder
    private func centerHub(items: [RadialLauncherItem], deadZoneRadius: CGFloat, tint: Color, showLabels: Bool) -> some View {
        let selectedItem: RadialLauncherItem? = {
            guard let sel = launcher.selectedIndex, items.indices.contains(sel) else { return nil }
            return items[sel]
        }()

        Button(action: {
            launcher.toggleMode()
            appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        }) {
            VStack(spacing: 2) {
                if let item = selectedItem, showLabels {
                    Text(item.displayName)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.75)

                    if launcher.isRunning(item) || launcher.activeMode == .runningApps {
                        Text(appState.localized("launcher.runningBadge"))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(.mint)
                    } else if item.kind == .folder {
                        Text(appState.localized("launcher.folderBadge"))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(.secondary)
                    } else if item.kind == .file {
                        Text(appState.localized("launcher.fileBadge"))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                } else {
                    Image(systemName: launcher.activeMode == .customPalette ? "square.grid.2x2.fill" : "macwindow.on.rectangle")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(tint)
                    Text(launcher.activeMode == .customPalette ? appState.localized("launcher.mode.palette") : appState.localized("launcher.mode.running"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(.primary)
                    Text(appState.localized("launcher.switchModeHint"))
                        .font(.system(size: 7.5, weight: .medium))
                        .foregroundColor(.secondary)
                }
            }
            .padding(6)
            .frame(width: deadZoneRadius * 2.0, height: deadZoneRadius * 2.0)
            .circularLiquidGlass(
                tint: tint,
                specularIntensity: 0.95,
                causticOpacity: 0.16,
                isHighlighted: selectedItem == nil
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appState.localized("launcher.title"))
        .accessibilityValue(selectedItem?.displayName ?? (launcher.activeMode == .customPalette ? appState.localized("launcher.mode.palette") : appState.localized("launcher.mode.running")))
    }
}

private struct RadialLauncherSlotView: View {
    let item: RadialLauncherItem
    let icon: NSImage
    let iconSize: CGFloat
    let isSelected: Bool
    let isRunning: Bool
    let isFrontmost: Bool
    let badgeText: String?
    let tint: Color
    let reduceMotion: Bool
    let onActivate: () -> Void

    var body: some View {
        Button(action: onActivate) {
            ZStack(alignment: .bottomTrailing) {
                Image(nsImage: icon)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: iconSize, height: iconSize)
                    .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: iconSize * 0.22, style: .continuous)
                            .strokeBorder(isFrontmost ? tint.opacity(0.85) : Color.clear, lineWidth: 1.5)
                    )
                    .shadow(color: Color.black.opacity(isSelected ? 0.30 : 0.16), radius: isSelected ? 8 : 3, y: 2)

                if let badge = badgeText {
                    Text(badge)
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(isSelected ? .black : .primary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isSelected ? tint : Color.primary.opacity(0.14))
                        )
                        .offset(x: 4, y: 4)
                }

                if isRunning {
                    Circle()
                        .fill(Color.mint)
                        .frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.6))
                        .offset(x: -iconSize * 0.42, y: 5)
                }
            }
            .scaleEffect(isSelected ? 1.18 : 1.0)
            .animation(reduceMotion ? .easeInOut(duration: 0.1) : .spring(response: 0.18, dampingFraction: 0.72), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.displayName)
    }
}

private struct RadialWedgeShape: Shape {
    let startAngle: Angle
    let endAngle: Angle
    let innerRadius: CGFloat
    let outerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.addArc(center: center, radius: outerRadius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        p.addArc(center: center, radius: innerRadius, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        p.closeSubpath()
        return p
    }
}
