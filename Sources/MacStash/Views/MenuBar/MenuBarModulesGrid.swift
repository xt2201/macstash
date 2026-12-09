import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem
import SideDockSystem

public struct MenuBarModulesGrid: View {
    @ObservedObject var appState: AppState
    @ObservedObject var sideDock: SideDockManager
    public var onDismissPopover: () -> Void

    private let columns = [
        GridItem(.flexible(minimum: 0), spacing: 6),
        GridItem(.flexible(minimum: 0), spacing: 6)
    ]

    public init(appState: AppState, onDismissPopover: @escaping () -> Void = {}) {
        self.appState = appState
        self.sideDock = appState.sideDock
        self.onDismissPopover = onDismissPopover
    }

    public var body: some View {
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

            KeepAwakeTile(keepAwake: appState.keepAwake)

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
        case chevronDown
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

            switch trailingStyle {
            case .statusDot:
                Circle()
                    .fill(isActive ? tint : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            case .chevronDown:
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(isActive ? tint : .secondary)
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

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    var body: some View {
        let title = keepAwake.isActive ? keepAwake.formattedRemaining : localized("menubar.keepAwake")

        ZStack {
            ModuleTileChrome(
                title: title,
                icon: "cup.and.saucer.fill",
                tint: .orange,
                isActive: keepAwake.isActive,
                trailingStyle: .chevronDown,
                useMonospacedDigits: keepAwake.isActive
            )

            Menu {
                Button(localized("menubar.keepAwakeOff")) { keepAwake.deactivate() }
                Divider()
                Button(localized("menubar.keepAwake15m")) { keepAwake.activate(minutes: 15) }
                Button(localized("menubar.keepAwake30m")) { keepAwake.activate(minutes: 30) }
                Button(localized("menubar.keepAwake1h")) { keepAwake.activate(minutes: 60) }
                Button(localized("menubar.keepAwake2h")) { keepAwake.activate(minutes: 120) }
                Button(localized("menubar.keepAwakeIndefinite")) { keepAwake.activate(minutes: -1) }
            } label: {
                Color.white.opacity(0.001)
                    .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
            .accessibilityLabel(localized("menubar.keepAwake"))
            .accessibilityValue(keepAwake.isActive ? keepAwake.formattedRemaining : "Off")
        }
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
    }
}
