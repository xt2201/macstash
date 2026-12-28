import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Liquid Glass Radial Wheel App Launcher & Switcher view.
public struct RadialLauncherView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var launcher = RadialLauncherManager.shared
    @Environment(\.colorScheme) private var colorScheme

    @State private var wedgeRotationDeg: Double = 0.0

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
            // 1. Liquid Glass Wheel Backdrop (tapping highlighted wedge launches selected item)
            Circle()
                .fill(.clear)
                .frame(width: diameter, height: diameter)
                .circularLiquidGlass(
                    tint: activeTint,
                    specularIntensity: 1.2,
                    causticOpacity: 0.22,
                    isHighlighted: launcher.selectedIndex != nil
                )
                .contentShape(Circle())
                .onTapGesture {
                    activateCurrentSelection()
                }

            // 2. Subtle Radial Dividers
            if items.count > 1 {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
                    let innerR = cfg.deadZoneRadiusPoints + 2.0
                    let outerR = radius - 10.0
                    let strokeColor = Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.07)
                    for i in 0..<items.count {
                        let bounds = RadialWheelGeometry.wedgeAngles(index: i, count: items.count)
                        var path = Path()
                        path.move(to: CGPoint(x: center.x + innerR * CGFloat(cos(bounds.start)), y: center.y + innerR * CGFloat(sin(bounds.start))))
                        path.addLine(to: CGPoint(x: center.x + outerR * CGFloat(cos(bounds.start)), y: center.y + outerR * CGFloat(sin(bounds.start))))
                        context.stroke(path, with: .color(strokeColor), lineWidth: 0.55)
                    }
                }
                .frame(width: diameter, height: diameter)
                .allowsHitTesting(false)
            }

            // 3. GPU-Accelerated Rotating Wedge Highlight Sector
            if let sel = launcher.selectedIndex, items.indices.contains(sel) {
                let halfStep = items.count > 1 ? (.pi / Double(items.count)) : .pi
                RadialWedgeShape(
                    startAngle: .radians(-.pi / 2.0 - halfStep),
                    endAngle: .radians(-.pi / 2.0 + halfStep),
                    innerRadius: cfg.deadZoneRadiusPoints + 2.0,
                    outerRadius: radius - 4.0
                )
                .fill(
                    RadialGradient(
                        colors: [activeTint.opacity(0.30), activeTint.opacity(0.09)],
                        center: .center,
                        startRadius: cfg.deadZoneRadiusPoints,
                        endRadius: radius
                    )
                )
                .frame(width: diameter, height: diameter)
                .rotationEffect(.degrees(wedgeRotationDeg))
                .allowsHitTesting(false)
            }

            // 4. Radial App / File / Folder Slots
            if items.isEmpty {
                Text(
                    !launcher.filterQuery.isEmpty
                        ? appState.localized("launcher.noMatches")
                        : (launcher.activeMode == .customPalette ? appState.localized("launcher.emptyPalette") : appState.localized("launcher.emptyRunning"))
                )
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
                        activate(item: item)
                    }
                    .contextMenu {
                        Button(appState.localized("launcher.context.open")) {
                            activate(item: item)
                        }
                        Button(appState.localized("launcher.context.revealInFinder")) {
                            launcher.revealInFinder(item)
                        }
                        if isRunning && item.kind == .app {
                            Divider()
                            Button(appState.localized("launcher.context.hideApp")) {
                                launcher.hideApp(item)
                            }
                            Button(appState.localized("launcher.context.quitApp")) {
                                launcher.quitApp(item)
                            }
                        }
                        if launcher.activeMode == .customPalette {
                            Divider()
                            Button(appState.localized("launcher.context.remove"), role: .destructive) {
                                launcher.removeItem(id: item.id)
                            }
                        }
                    }
                    .offset(x: offset.x, y: offset.y)
                }
            }

            // 5. Center Hub Jewel (Mode Switcher & Selected Item Readout)
            centerHub(items: items, deadZoneRadius: cfg.deadZoneRadiusPoints, tint: activeTint, showLabels: cfg.showLabelsOnHover)

            // 6. Live Type-to-Filter HUD Pill
            if !launcher.filterQuery.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(activeTint)
                    Text(launcher.filterQuery)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.primary)
                    Button(action: { launcher.clearFilter() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .liquidGlass(cornerRadius: DSRadius.pill, tint: activeTint, specularIntensity: 1.0, causticOpacity: 0.22, shadowRadius: 8)
                .offset(y: -(radius + 16))
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .scaleEffect(launcher.isPresented ? 1.0 : (shouldReduceMotion ? 1.0 : 0.88))
        .opacity(launcher.isPresented ? 1.0 : 0.0)
        .animation(
            DSMotion.spring(
                response: 0.18,
                damping: 0.78,
                speedMultiplier: appState.settings.animationSpeedMultiplier,
                respectReduceMotion: appState.settings.respectReduceMotion
            ),
            value: launcher.isPresented
        )
        .frame(width: launcher.panelDiameter, height: launcher.panelDiameter)
        .macStashTheme(appState.resolvedColorScheme)
        .onChange(of: launcher.selectedIndex) { _, newSel in
            updateWedgeRotation(selectedIndex: newSel, count: items.count, reduceMotion: shouldReduceMotion)
        }
        .onChange(of: items.count) { _, newCount in
            updateWedgeRotation(selectedIndex: launcher.selectedIndex, count: newCount, reduceMotion: shouldReduceMotion)
        }
    }

    private func updateWedgeRotation(selectedIndex: Int?, count: Int, reduceMotion: Bool) {
        guard let sel = selectedIndex, count > 0 else { return }
        let stepDeg = 360.0 / Double(count)
        let targetMod = Double(sel) * stepDeg

        // Shortest-path angular delta so wrap-around (e.g., slot 7 -> 0) never spins backwards.
        var delta = (targetMod - wedgeRotationDeg).truncatingRemainder(dividingBy: 360.0)
        if delta > 180.0 { delta -= 360.0 }
        if delta < -180.0 { delta += 360.0 }

        if reduceMotion {
            wedgeRotationDeg += delta
        } else {
            withAnimation(.spring(response: 0.16, dampingFraction: 0.82)) {
                wedgeRotationDeg += delta
            }
        }
    }

    private func activateCurrentSelection() {
        let reveal = NSEvent.modifierFlags.contains(.command)
        if launcher.activateSelected(revealInFinder: reveal) {
            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            appState.sound.playAccent(enabled: appState.isSoundEnabled)
            if launcher.config.hideAfterLaunch {
                ScreenManager.shared.dismissRadialLauncher()
            }
        }
    }

    private func activate(item: RadialLauncherItem) {
        let reveal = NSEvent.modifierFlags.contains(.command)
        if launcher.activateItem(item, revealInFinder: reveal) {
            appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            appState.sound.playAccent(enabled: appState.isSoundEnabled)
            if launcher.config.hideAfterLaunch {
                ScreenManager.shared.dismissRadialLauncher()
            }
        }
    }

    @ViewBuilder
    private func centerHub(items: [RadialLauncherItem], deadZoneRadius: CGFloat, tint: Color, showLabels: Bool) -> some View {
        let selectedPair: (index: Int, item: RadialLauncherItem)? = {
            guard let sel = launcher.selectedIndex, items.indices.contains(sel) else { return nil }
            return (sel, items[sel])
        }()

        Button(action: {
            launcher.toggleMode()
            appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        }) {
            VStack(spacing: 2.5) {
                if let pair = selectedPair, showLabels {
                    let item = pair.item
                    Image(nsImage: launcher.icon(for: item))
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 20, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

                    Text(item.displayName)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    HStack(spacing: 3) {
                        if launcher.isRunning(item) || launcher.activeMode == .runningApps {
                            Text(appState.localized("launcher.runningBadge"))
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.mint)
                        } else if item.kind == .folder {
                            Text(appState.localized("launcher.folderBadge"))
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.secondary)
                        } else if item.kind == .file {
                            Text(appState.localized("launcher.fileBadge"))
                                .font(.system(size: 8, weight: .semibold))
                                .foregroundColor(.secondary)
                        }

                        if let key = item.customShortcutKey, !key.isEmpty {
                            Text("[\(key.uppercased())]")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(tint)
                        } else if pair.index < 9 {
                            Text("[\(pair.index + 1)]")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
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
                isHighlighted: selectedPair == nil
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appState.localized("launcher.title"))
        .accessibilityValue(selectedPair?.item.displayName ?? (launcher.activeMode == .customPalette ? appState.localized("launcher.mode.palette") : appState.localized("launcher.mode.running")))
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
                .overlay(alignment: .bottomTrailing) {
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
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(Color.white.opacity(isSelected ? 0.35 : 0.16), lineWidth: 0.5)
                            )
                            .offset(x: 4, y: 4)
                    }
                }
                .overlay(alignment: .bottom) {
                    if isRunning {
                        Circle()
                            .fill(Color.mint)
                            .frame(width: 6, height: 6)
                            .overlay(Circle().strokeBorder(Color.black.opacity(0.35), lineWidth: 0.6))
                            .offset(y: 7)
                    }
                }
                .shadow(color: Color.black.opacity(isSelected ? 0.28 : 0.12), radius: isSelected ? 8 : 2.5, y: 2)
                .scaleEffect(isSelected ? 1.18 : 1.0)
                .animation(reduceMotion ? .easeInOut(duration: 0.1) : .spring(response: 0.16, dampingFraction: 0.72), value: isSelected)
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
