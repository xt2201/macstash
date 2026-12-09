import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem
import SideDockSystem

public struct MenuBarModulesGrid: View {
    @ObservedObject var appState: AppState
    @ObservedObject var sideDock: SideDockManager
    public var onDismissPopover: () -> Void
    public var onContentSizeChanged: () -> Void

    @State private var isKeepAwakeExpanded: Bool = false

    private let columns = [
        GridItem(.flexible(minimum: 0), spacing: 6),
        GridItem(.flexible(minimum: 0), spacing: 6)
    ]

    public init(
        appState: AppState,
        onDismissPopover: @escaping () -> Void = {},
        onContentSizeChanged: @escaping () -> Void = {}
    ) {
        self.appState = appState
        self.sideDock = appState.sideDock
        self.onDismissPopover = onDismissPopover
        self.onContentSizeChanged = onContentSizeChanged
    }

    public var body: some View {
        VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 6) {
                quickToggleTile(
                    title: appState.localized("menubar.cornerDials"),
                    icon: "circle.dashed",
                    tint: .blue,
                    isActive: appState.isCornerDialsEnabled
                ) {
                    appState.isCornerDialsEnabled.toggle()
                }

                quickToggleTile(
                    title: appState.localized("menubar.edgeSlider"),
                    icon: "slider.vertical.3",
                    tint: .indigo,
                    isActive: appState.isEdgeSlidersEnabled
                ) {
                    appState.isEdgeSlidersEnabled.toggle()
                }

                quickToggleTile(
                    title: appState.localized("general.secondDock"),
                    icon: "dock.rectangle",
                    tint: .teal,
                    isActive: sideDock.config.isDockVisible
                ) {
                    sideDock.toggleDock()
                }

                KeepAwakeTile(
                    keepAwake: appState.keepAwake,
                    isExpanded: isKeepAwakeExpanded,
                    onToggleExpanded: {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            isKeepAwakeExpanded.toggle()
                        }
                        onContentSizeChanged()
                    }
                )

                if appState.settings.isRadialLauncherEnabled {
                    quickToggleTile(
                        title: appState.localized("menubar.launcher"),
                        icon: "circle.grid.hex.fill",
                        tint: .mint,
                        isActive: appState.radialLauncher.isPresented
                    ) {
                        if appState.radialLauncher.isPresented {
                            ScreenManager.shared.dismissRadialLauncher()
                        } else {
                            onDismissPopover()
                            DispatchQueue.main.async {
                                ScreenManager.shared.showRadialLauncher()
                            }
                        }
                    }
                }

                if appState.settings.isCursorPaletteEnabled {
                    quickToggleTile(
                        title: appState.localized("menubar.cursorPalette"),
                        icon: "dial.medium.fill",
                        tint: .purple,
                        isActive: appState.isCursorPalettePresented
                    ) {
                        if appState.isCursorPalettePresented {
                            ScreenManager.shared.dismissCursorPalette()
                        } else {
                            onDismissPopover()
                            DispatchQueue.main.async {
                                ScreenManager.shared.showCursorPalette()
                            }
                        }
                    }
                }
            }

            if isKeepAwakeExpanded {
                KeepAwakeOptionsDrawer(keepAwake: appState.keepAwake)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func quickToggleTile(
        title: String,
        icon: String,
        tint: Color,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ModuleTileChrome(
                title: title,
                icon: icon,
                tint: tint,
                isActive: isActive,
                trailingStyle: .statusDot
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isActive ? "On" : "Off")
    }
}

private struct ModuleTileChrome: View {
    enum TrailingStyle {
        case statusDot
        case none
    }

    let title: String
    let icon: String
    let tint: Color
    let isActive: Bool
    let trailingStyle: TrailingStyle
    var useMonospacedDigits: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? tint : .secondary)
                .frame(width: 16)

            Group {
                if useMonospacedDigits {
                    Text(title)
                        .monospacedDigit()
                } else {
                    Text(title)
                }
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(isActive ? .primary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .allowsTightening(true)

            Spacer(minLength: 2)

            if trailingStyle == .statusDot {
                Circle()
                    .fill(isActive ? tint : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? tint.opacity(0.14) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isActive ? tint.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 0.8)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct KeepAwakeTile: View {
    @ObservedObject var keepAwake: KeepAwakeManager
    let isExpanded: Bool
    let onToggleExpanded: () -> Void
    @State private var isChevronHovered: Bool = false

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    private var displayTitle: String {
        guard keepAwake.isActive else { return localized("menubar.keepAwake") }
        if keepAwake.durationMinutes < 0 {
            return "\(localized("menubar.keepAwakeShort")) ∞"
        }
        return keepAwake.formattedRemaining
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: {
                keepAwake.toggle()
                HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
            }) {
                HStack(spacing: 6) {
                    Image(systemName: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(keepAwake.isActive ? .orange : .secondary)
                        .frame(width: 16)

                    Group {
                        if keepAwake.isActive {
                            Text(displayTitle)
                                .monospacedDigit()
                        } else {
                            Text(displayTitle)
                        }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(keepAwake.isActive ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)

                    Spacer(minLength: 2)
                }
                .padding(.leading, 9)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(keepAwake.isActive ? localized("general.turnOffKeepAwake") : localized("menubar.keepAwake"))

            Rectangle()
                .fill(keepAwake.isActive ? Color.orange.opacity(0.28) : Color.primary.opacity(0.08))
                .frame(width: 0.8, height: 18)

            Button(action: onToggleExpanded) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor((isExpanded || isChevronHovered || keepAwake.isActive) ? .orange : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 24, height: 32)
                    .background(isChevronHovered || isExpanded ? Color.primary.opacity(0.06) : Color.clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
        }
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(keepAwake.isActive ? Color.orange.opacity(0.14) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder((keepAwake.isActive || isExpanded) ? Color.orange.opacity(0.38) : Color.primary.opacity(0.06), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(localized("menubar.keepAwake"))
        .accessibilityValue(keepAwake.isActive ? keepAwake.formattedRemaining : "Off")
    }
}

/// Inline Liquid Glass options drawer for Keep Awake allowing multi-setting edits
/// in one session without triggering NSPopover transient dismissal.
private struct KeepAwakeOptionsDrawer: View {
    @ObservedObject var keepAwake: KeepAwakeManager

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    private let presets: [(label: String, minutes: Int)] = [
        ("15m", 15),
        ("30m", 30),
        ("1h", 60),
        ("2h", 120),
        ("5h", 300),
        ("∞", -1)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Duration presets strip + quick Off chip
            HStack(spacing: 4) {
                ForEach(presets, id: \.minutes) { preset in
                    let isSelected = keepAwake.isActive && keepAwake.durationMinutes == preset.minutes
                    Button {
                        keepAwake.activate(minutes: preset.minutes)
                    } label: {
                        Text(preset.label)
                            .font(.system(size: 10, weight: isSelected ? .bold : .semibold))
                            .monospacedDigit()
                            .foregroundColor(isSelected ? .white : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(isSelected ? Color.orange : Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }

                if keepAwake.isActive {
                    Button {
                        keepAwake.deactivate()
                    } label: {
                        Image(systemName: "power")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.red)
                            .frame(width: 24)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.red.opacity(0.12))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(localized("general.turnOffKeepAwake"))
                }
            }

            // Sleep Mode selector
            HStack(spacing: 5) {
                modeChip(
                    title: localized("keepAwake.modeDisplayAndSystem"),
                    icon: "display",
                    mode: .displayAndSystem
                )
                modeChip(
                    title: localized("keepAwake.modeSystemOnly"),
                    icon: "moon.zzz",
                    mode: .systemOnly
                )
            }

            Divider().opacity(0.45)

            // Smart triggers & battery safety
            VStack(spacing: 4) {
                triggerRow(
                    title: localized("keepAwake.autoOnAC"),
                    icon: "bolt.fill",
                    isOn: Binding(
                        get: { keepAwake.autoActivateOnACPower },
                        set: { keepAwake.autoActivateOnACPower = $0 }
                    )
                )
                triggerRow(
                    title: localized("keepAwake.autoOnDisplay"),
                    icon: "rectangle.on.rectangle",
                    isOn: Binding(
                        get: { keepAwake.autoActivateOnExternalDisplay },
                        set: { keepAwake.autoActivateOnExternalDisplay = $0 }
                    )
                )
                triggerRow(
                    title: localized("keepAwake.batteryGuard"),
                    icon: "battery.25",
                    isOn: Binding(
                        get: { keepAwake.batteryCutoffPercent > 0 },
                        set: { keepAwake.batteryCutoffPercent = $0 ? 20 : 0 }
                    )
                )
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.24), lineWidth: 0.8)
        )
    }

    private func modeChip(title: String, icon: String, mode: KeepAwakeSleepMode) -> some View {
        let isSelected = keepAwake.sleepMode == mode
        return Button {
            keepAwake.sleepMode = mode
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundColor(isSelected ? .orange : .secondary)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.orange.opacity(0.15) : Color.primary.opacity(0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(isSelected ? Color.orange.opacity(0.4) : Color.clear, lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    private func triggerRow(title: String, icon: String, isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(isOn.wrappedValue ? .orange : .secondary)
                    .frame(width: 14)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 4)
                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isOn.wrappedValue ? .orange : .secondary.opacity(0.5))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
