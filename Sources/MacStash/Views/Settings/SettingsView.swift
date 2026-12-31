import SwiftUI
import AppKit
import SideDockSystem
import SideDockEngine
import MacStashCore
import MacStashDesignSystem

public struct SettingsView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject private var permissions = SystemPermissionService.shared
    @ObservedObject private var sideDock = SideDockManager.shared
    @State private var selectedTab: SettingsTab
    @State private var searchQuery: String = ""
    @FocusState private var isSearchFocused: Bool

    public enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "General"
        case hotCorners = "Hot Corners"
        case sideDock = "Second Dock"
        case trackpadPad = "Trackpad Pad"
        case screenshotShelf = "Screenshot Shelf"
        case radialLauncher = "App Launcher"
        case appearance = "Appearance"
        case displays = "Displays"
        case pomodoro = "Pomodoro"
        case shortcuts = "Shortcuts"
        case about = "About / Advanced"

        public var id: String { rawValue }

        var localizationKey: String {
            switch self {
            case .general: return "tab.general"
            case .hotCorners: return "tab.hotCorners"
            case .sideDock: return "tab.sideDock"
            case .trackpadPad: return "tab.trackpadPad"
            case .screenshotShelf: return "tab.screenshotShelf"
            case .radialLauncher: return "tab.radialLauncher"
            case .appearance: return "tab.appearance"
            case .displays: return "tab.displays"
            case .pomodoro: return "tab.pomodoro"
            case .shortcuts: return "tab.shortcuts"
            case .about: return "tab.about"
            }
        }

        var iconName: String {
            switch self {
            case .general: return "gearshape.fill"
            case .hotCorners: return "inset.filled.topleft.topright.bottomleft.bottomright.rectangle"
            case .sideDock: return "dock.rectangle"
            case .trackpadPad: return "hand.draw.fill"
            case .screenshotShelf: return "photo.stack.fill"
            case .radialLauncher: return "circle.grid.hex.fill"
            case .appearance: return "sparkles"
            case .displays: return "display.2"
            case .pomodoro: return "timer"
            case .shortcuts: return "keyboard.fill"
            case .about: return "info.circle.fill"
            }
        }

        var tintColor: Color {
            switch self {
            case .general: return .blue
            case .hotCorners: return .cyan
            case .sideDock: return .teal
            case .trackpadPad: return .blue
            case .screenshotShelf: return .cyan
            case .radialLauncher: return .mint
            case .appearance: return .purple
            case .displays: return .orange
            case .pomodoro: return .red
            case .shortcuts: return .indigo
            case .about: return .gray
            }
        }

        var section: SidebarSection {
            switch self {
            case .general, .hotCorners, .sideDock, .trackpadPad, .screenshotShelf, .radialLauncher: return .core
            case .appearance, .displays, .pomodoro: return .customize
            case .shortcuts, .about: return .system
            }
        }
    }

    enum SidebarSection: CaseIterable {
        case core, customize, system

        var titleKey: String {
            switch self {
            case .core: return "settings.sectionCore"
            case .customize: return "settings.sectionCustomize"
            case .system: return "settings.sectionSystem"
            }
        }

        var tabs: [SettingsTab] {
            SettingsTab.allCases.filter { $0.section == self }
        }
    }

    public init(appState: AppState, initialTab: SettingsTab = .general) {
        self.appState = appState
        self._selectedTab = State(initialValue: initialTab)
    }

    public var body: some View {
        HStack(spacing: 0) {
            sidebarView
                .frame(width: 222)
                .background(SidebarVisualEffectBackground())

            Divider()

            detailView
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minWidth: 820, minHeight: 600)
        .macStashTheme(appState.resolvedColorScheme)
        .background(keyboardNavigationShortcuts)
        .onAppear {
            permissions.checkAllPermissions()
            if let requested = appState.requestedSettingsTab, let tab = SettingsTab(rawValue: requested) {
                selectedTab = tab
                appState.requestedSettingsTab = nil
            }
        }
        .onReceive(appState.$requestedSettingsTab) { tabID in
            if let tabID, let matched = SettingsTab(rawValue: tabID) {
                withAnimation(.easeInOut(duration: 0.16)) {
                    selectedTab = matched
                }
                appState.requestedSettingsTab = nil
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Identity + Master Switch Header
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    StashBrandLogoView(size: 34, showWordmark: false)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("MacStash")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.primary)

                        StatusBadgePill(
                            text: appState.localized(appState.isEnabled ? "settings.statusActive" : "settings.statusPaused"),
                            color: appState.isEnabled ? .green : .orange
                        )
                    }

                    Spacer()

                    Toggle("", isOn: $appState.isEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.small)
                        .help(appState.localized("general.enableMacStash"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 16)
            .padding(.bottom, 14)

            Divider()
                .padding(.horizontal, 12)

            // Search Bar
            SearchInputField(
                placeholder: appState.localized("settings.searchPlaceholder"),
                text: $searchQuery
            )
            .focused($isSearchFocused)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 4)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ForEach(SidebarSection.allCases, id: \.titleKey) { section in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(appState.localized(section.titleKey).uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.secondary.opacity(0.85))
                                    .tracking(0.6)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 2)

                                ForEach(section.tabs) { tab in
                                    sidebarRow(for: tab)
                                }
                            }
                        }
                    } else {
                        let filteredTabs = matchingTabs
                        let deepEntries = SettingsSearchIndex.search(searchQuery, localize: appState.localized)

                        if filteredTabs.isEmpty && deepEntries.isEmpty {
                            Text(appState.localized("settings.search.empty"))
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.top, 8)
                        } else {
                            if !filteredTabs.isEmpty {
                                Text(appState.localized("settings.search.tabsSection").uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.secondary.opacity(0.85))
                                    .tracking(0.6)
                                    .padding(.horizontal, 10)

                                ForEach(filteredTabs) { tab in
                                    sidebarRow(for: tab)
                                }
                            }

                            if !deepEntries.isEmpty {
                                Text(appState.localized("settings.search.settingsSection").uppercased())
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(.secondary.opacity(0.85))
                                    .tracking(0.6)
                                    .padding(.horizontal, 10)
                                    .padding(.top, filteredTabs.isEmpty ? 0 : 6)

                                ForEach(deepEntries) { entry in
                                    deepSearchRow(for: entry)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
        }
    }

    private var matchingTabs: [SettingsTab] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return SettingsTab.allCases }
        return SettingsTab.allCases.filter { tab in
            let title = appState.localized(tab.localizationKey).lowercased()
            let raw = tab.rawValue.lowercased()
            return title.contains(q) || raw.contains(q)
        }
    }

    private func sidebarRow(for tab: SettingsTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                selectedTab = tab
            }
        } label: {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(isSelected ? tab.tintColor : Color.clear)
                    .frame(width: 2.5, height: 14)

                Image(systemName: tab.iconName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(isSelected ? tab.tintColor : .secondary)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isSelected ? tab.tintColor.opacity(colorScheme == .dark ? 0.18 : 0.14) : Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.045))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(isSelected ? tab.tintColor.opacity(0.30) : DSBorder.subtle(for: colorScheme), lineWidth: 0.65)
                    )

                Text(appState.localized(tab.localizationKey))
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .primary : .primary.opacity(0.78))
                    .lineLimit(1)

                Spacer()

                sidebarBadge(for: tab)
            }
            .padding(.leading, 4)
            .padding(.trailing, 8)
            .padding(.vertical, 5.5)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.065) : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? DSBorder.hairline(for: colorScheme) : Color.clear, lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
    }

    private func deepSearchRow(for entry: SettingsSearchEntry) -> some View {
        let isSelected = selectedTab == entry.tab
        return Button {
            if let paneID = entry.sideDockPaneID {
                SideDockEngineCoordinator.shared.openSettingsPane(id: paneID)
            }
            withAnimation(.easeInOut(duration: 0.14)) {
                selectedTab = entry.tab
                searchQuery = ""
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: entry.iconName)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(entry.tintColor)
                    .frame(width: 20, height: 20)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(entry.tintColor.opacity(0.14))
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text(appState.localized(entry.titleKey))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)

                    Text(appState.localized(entry.tab.localizationKey))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? entry.tintColor.opacity(0.10) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var keyboardNavigationShortcuts: some View {
        ZStack {
            Button("") { isSearchFocused = true }
                .keyboardShortcut("f", modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)

            ForEach(Array(SettingsTab.allCases.prefix(9).enumerated()), id: \.element.id) { index, tab in
                let key = KeyEquivalent(Character("\(index + 1)"))
                Button("") {
                    withAnimation(.easeInOut(duration: 0.14)) {
                        selectedTab = tab
                    }
                }
                .keyboardShortcut(key, modifiers: .command)
                .opacity(0)
                .allowsHitTesting(false)
            }
        }
        .frame(width: 0, height: 0)
    }

    @ViewBuilder
    private func sidebarBadge(for tab: SettingsTab) -> some View {
        switch tab {
        case .general:
            if !permissions.isAccessibilityGranted {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 7, height: 7)
            }
        case .sideDock:
            if sideDock.config.isDockVisible {
                Circle()
                    .fill(Color.green)
                    .frame(width: 6, height: 6)
            }
        case .pomodoro:
            if appState.isPomodoroRunning {
                Text(appState.formattedTimerTime)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.red)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.red.opacity(0.14)))
            }
        case .about:
            if appState.updater.updateAvailable {
                Circle()
                    .fill(Color.blue)
                    .frame(width: 7, height: 7)
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Detail Content

    private var detailView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Calm sticky section header
            HStack(spacing: 10) {
                Image(systemName: selectedTab.iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(selectedTab.tintColor)
                    .frame(width: 27, height: 27)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(selectedTab.tintColor.opacity(colorScheme == .dark ? 0.16 : 0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .strokeBorder(selectedTab.tintColor.opacity(0.28), lineWidth: 0.75)
                    )

                Text(appState.localized(selectedTab.localizationKey))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.primary)

                Spacer()

                if selectedTab == .hotCorners {
                    StatusBadgePill(
                        text: appState.activeProfile.name,
                        color: .cyan
                    )
                } else if selectedTab == .pomodoro && appState.isPomodoroRunning {
                    StatusBadgePill(
                        text: appState.formattedTimerTime,
                        color: appState.pomodoroMode == .focus ? .red : .green
                    )
                } else if selectedTab == .sideDock {
                    StatusBadgePill(
                        text: sideDock.config.isDockVisible ? appState.localized("settings.statusActive") : appState.localized("settings.statusHidden"),
                        color: sideDock.config.isDockVisible ? .teal : .secondary
                    )
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)

            Divider()

            if selectedTab == .sideDock {
                VStack(alignment: .leading, spacing: 14) {
                    SideDockSuperchargerCard(sideDock: sideDock, appState: appState)
                        .padding(.horizontal, 24)
                        .padding(.top, 16)

                    SideDockEngineCoordinator.shared.makeEmbeddedSettingsView()
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 18) {
                        activeTabContent
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .frame(maxWidth: 700, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
        }
        .background(Color(NSColor.windowBackgroundColor))
    }



    @ViewBuilder
    private var activeTabContent: some View {
        switch selectedTab {
        case .general:
            GeneralTab(appState: appState)
        case .hotCorners:
            HotCornersTab(appState: appState)
        case .sideDock:
            VStack(alignment: .leading, spacing: 18) {
                SideDockSuperchargerCard(sideDock: sideDock, appState: appState)

                SideDockEngineCoordinator.shared.makeEmbeddedSettingsView()
            }
        case .trackpadPad:
            TrackpadPadTab(appState: appState)
        case .screenshotShelf:
            ScreenshotShelfTab(appState: appState)
        case .radialLauncher:
            RadialLauncherTab(appState: appState)
        case .appearance:
            AppearanceTab(appState: appState)
        case .displays:
            DisplaysTab(appState: appState)
        case .pomodoro:
            PomodoroTab(appState: appState)
        case .shortcuts:
            ShortcutsTab(appState: appState)
        case .about:
            AboutTab(appState: appState)
        }
    }
}

private struct SidebarVisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

private struct SideDockSuperchargerCard: View {
    @ObservedObject var sideDock: SideDockManager
    let appState: AppState

    var body: some View {
        SettingsCard(
            title: appState.localized("dock.supercharger.title"),
            systemImage: "dock.rectangle",
            accentColor: .teal
        ) {
            VStack(alignment: .leading, spacing: 12) {
                Text(appState.localized("dock.supercharger.subtitle"))
                    .font(.caption)
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    Button(action: {
                        sideDock.toggleDock()
                    }) {
                        Label(
                            appState.localized("dock.supercharger.toggle"),
                            systemImage: sideDock.config.isDockVisible ? "eye.slash.fill" : "eye.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(sideDock.config.isDockVisible ? .gray : .teal)

                    Button(action: {
                        sideDock.toggleEditMode()
                    }) {
                        Label(
                            appState.localized("dock.supercharger.editMode"),
                            systemImage: "slider.horizontal.2.square"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(action: {
                        sideDock.toggleLaunchpad()
                    }) {
                        Label(
                            appState.localized("dock.supercharger.launchpad"),
                            systemImage: "square.grid.3x3.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(action: {
                        sideDock.toggleWindowSwitcher()
                    }) {
                        Label(
                            appState.localized("dock.supercharger.windowSwitcher"),
                            systemImage: "macwindow.on.rectangle"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                SideDockEngineCoordinator.shared.makePermissionsInlineBanner()
            }
            .controlSize(.regular)
        }
    }
}
