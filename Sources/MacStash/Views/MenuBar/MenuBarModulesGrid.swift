import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem
import SideDockSystem

public struct MenuBarModulesGrid: View {
    @ObservedObject var appState: AppState
    @ObservedObject var sideDock: SideDockManager
    @ObservedObject private var radialLauncher = RadialLauncherManager.shared
    public var onDismissPopover: () -> Void
    public var onContentSizeChanged: () -> Void

    @State private var isKeepAwakeExpanded: Bool = false
    @State private var isPomodoroExpanded: Bool = false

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

                quickToggleTile(
                    title: appState.localized("menubar.trackpadPad"),
                    icon: "hand.draw.fill",
                    tint: .blue,
                    isActive: appState.settings.isTrackpadPadEnabled
                ) {
                    let next = !appState.settings.isTrackpadPadEnabled
                    appState.settings.isTrackpadPadEnabled = next
                    appState.settings.trackpadPadConfig.isEnabled = next
                }

                KeepAwakeTile(
                    keepAwake: appState.keepAwake,
                    isExpanded: isKeepAwakeExpanded,
                    onToggleExpanded: {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            let willOpen = !isKeepAwakeExpanded
                            isKeepAwakeExpanded = willOpen
                            if willOpen { isPomodoroExpanded = false }
                        }
                        onContentSizeChanged()
                    }
                )

                PomodoroQuickTile(
                    appState: appState,
                    isExpanded: isPomodoroExpanded,
                    onToggleExpanded: {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.86)) {
                            let willOpen = !isPomodoroExpanded
                            isPomodoroExpanded = willOpen
                            if willOpen { isKeepAwakeExpanded = false }
                        }
                        onContentSizeChanged()
                    }
                )

                if appState.settings.isRadialLauncherEnabled {
                    quickToggleTile(
                        title: appState.localized("menubar.launcher"),
                        icon: "circle.grid.hex.fill",
                        tint: .mint,
                        isActive: radialLauncher.isPresented
                    ) {
                        if radialLauncher.isPresented {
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

                if appState.settings.isScreenshotShelfEnabled {
                    quickToggleTile(
                        title: appState.localized("menubar.screenshotShelf"),
                        icon: "photo.stack.fill",
                        tint: .cyan,
                        isActive: appState.screenshotShelf.isPresented
                    ) {
                        if appState.screenshotShelf.isPresented {
                            ScreenshotShelfPanelController.shared.dismissShelf(force: true)
                        } else {
                            onDismissPopover()
                            DispatchQueue.main.async {
                                ScreenshotShelfPanelController.shared.showAtCursor()
                            }
                        }
                    }
                }
            }

            if isKeepAwakeExpanded {
                KeepAwakeOptionsDrawer(keepAwake: appState.keepAwake)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .onChange(of: appState.keepAwake.isActive) { _, _ in
                        onContentSizeChanged()
                    }
                    .onChange(of: appState.keepAwake.isClosedLidSleepDisabled) { _, _ in
                        onContentSizeChanged()
                    }
            }

            if isPomodoroExpanded {
                MenuBarPomodoroDrawer(appState: appState)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                    .onChange(of: appState.isPomodoroRunning) { _, _ in
                        onContentSizeChanged()
                    }
                    .onChange(of: appState.pomodoroMode) { _, _ in
                        onContentSizeChanged()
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
        .accessibilityValue(appState.localized(isActive ? "common.on" : "common.off"))
    }
}

private struct ModuleTileChrome: View {
    @Environment(\.colorScheme) private var colorScheme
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
        .padding(.horizontal, 9.5)
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isActive
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [tint.opacity(colorScheme == .dark ? 0.18 : 0.14), tint.opacity(colorScheme == .dark ? 0.08 : 0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(DSSurface.tileIdleFill(for: colorScheme))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(isActive ? tint.opacity(0.32) : DSBorder.subtle(for: colorScheme), lineWidth: 0.75)
        )
        .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}

private struct KeepAwakeTile: View {
    @Environment(\.colorScheme) private var colorScheme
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
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    keepAwake.isActive
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [Color.orange.opacity(colorScheme == .dark ? 0.19 : 0.14), Color.orange.opacity(colorScheme == .dark ? 0.08 : 0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(DSSurface.tileIdleFill(for: colorScheme))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder((keepAwake.isActive || isExpanded) ? Color.orange.opacity(0.36) : DSBorder.subtle(for: colorScheme), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(localized("menubar.keepAwake"))
        .accessibilityValue(keepAwake.isActive ? keepAwake.formattedRemaining : localized("common.off"))
    }
}

private struct PomodoroQuickTile: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    let isExpanded: Bool
    let onToggleExpanded: () -> Void
    @State private var isChevronHovered: Bool = false

    private var isActive: Bool {
        appState.isPomodoroRunning || appState.isPomodoroPaused
    }

    private var tint: Color {
        appState.pomodoroMode == .focus ? .red : .green
    }

    private var displayTitle: String {
        isActive ? appState.formattedTimerTime : appState.localized("menubar.pomodoro")
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: {
                appState.togglePomodoro()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: appState.isPomodoroRunning ? "pause.circle.fill" : "timer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(isActive ? tint : .secondary)
                        .frame(width: 16)

                    Group {
                        if isActive {
                            Text(displayTitle)
                                .monospacedDigit()
                        } else {
                            Text(displayTitle)
                        }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(isActive ? .primary : .secondary)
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
            .help(appState.localized(appState.isPomodoroRunning ? "pomodoro.btnPause" : "pomodoro.btnStart"))

            Rectangle()
                .fill(isActive ? tint.opacity(0.28) : Color.primary.opacity(0.08))
                .frame(width: 0.8, height: 18)

            Button(action: onToggleExpanded) {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor((isExpanded || isChevronHovered || isActive) ? tint : .secondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 24, height: 32)
                    .background(isChevronHovered || isExpanded ? Color.primary.opacity(0.06) : Color.clear)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isChevronHovered = $0 }
        }
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isActive
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: [tint.opacity(colorScheme == .dark ? 0.19 : 0.14), tint.opacity(colorScheme == .dark ? 0.08 : 0.06)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(DSSurface.tileIdleFill(for: colorScheme))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder((isActive || isExpanded) ? tint.opacity(0.36) : DSBorder.subtle(for: colorScheme), lineWidth: 0.75)
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(appState.localized("menubar.pomodoro"))
        .accessibilityValue(isActive ? appState.formattedTimerTime : appState.localized("common.off"))
    }
}
