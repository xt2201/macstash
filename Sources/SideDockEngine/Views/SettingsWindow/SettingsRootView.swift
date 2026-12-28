//
//  SettingsRootView.swift
//  MacStash
//

import SwiftUI
import MacStashCore
import MacStashDesignSystem

private enum SettingsPane: String, CaseIterable, Identifiable {
    case profiles
    case appearanceGeneral
    case appearanceIndicators
    case appearanceTileLayout
    case appearanceWindowShape
    case appearanceWindowBackground
    case appearanceWidgets
    case appearanceThemes
    case appIcons
    case behaviorGeneral
    case behaviorPlacement
    case behaviorVisibility
    case behaviorAppTileClick
    case behaviorAppFolders
    case behaviorWidgets
    case hiddenApps
    case launchpad
    case startMenu
    case windowManagement
    case actions
    case externalWidgets
    case behaviorLaunch
    case behaviorSystemDock
    case permissions
        
    var id: String { rawValue }

    var title: String {
        switch self {
        case .profiles: "Profiles"
        case .appearanceGeneral: "General"
        case .appearanceIndicators: "Indicators"
        case .appearanceTileLayout: "Tile Layout"
        case .appearanceWindowShape: "Window Shape"
        case .appearanceWindowBackground: "Window Background"
        case .appearanceWidgets: "Widgets"
        case .appearanceThemes: "Themes"
        case .appIcons: "App Icons"
        case .behaviorGeneral: "General"
        case .behaviorPlacement: "Placement"
        case .behaviorVisibility: "Visibility"
        case .behaviorAppTileClick: "App Tile Click"
        case .behaviorAppFolders: "App Folders"
        case .behaviorWidgets: "Widgets"
        case .hiddenApps: "Hidden Apps"
        case .launchpad: "Launchpad"
        case .startMenu: "Start Menu"
        case .windowManagement: "Window Management"
        case .actions: "Actions"
        case .externalWidgets: "Widget Store"
        case .behaviorLaunch: "Launch"
        case .behaviorSystemDock: "System Dock"
        case .permissions: "Permissions"
        }
    }

    var titleKey: String {
        switch self {
        case .profiles: "dock.settings.pane.profiles"
        case .appearanceGeneral, .behaviorGeneral: "dock.settings.pane.general"
        case .appearanceIndicators: "dock.settings.pane.indicators"
        case .appearanceTileLayout: "dock.settings.pane.tileLayout"
        case .appearanceWindowShape: "dock.settings.pane.windowShape"
        case .appearanceWindowBackground: "dock.settings.pane.windowBackground"
        case .appearanceWidgets, .behaviorWidgets: "dock.settings.pane.widgets"
        case .appearanceThemes: "dock.settings.pane.themes"
        case .appIcons: "dock.settings.pane.appIcons"
        case .behaviorPlacement: "dock.settings.pane.placement"
        case .behaviorVisibility: "dock.settings.pane.visibility"
        case .behaviorAppTileClick: "dock.settings.pane.appTileClick"
        case .behaviorAppFolders: "dock.settings.pane.appFolders"
        case .hiddenApps: "dock.settings.pane.hiddenApps"
        case .launchpad: "dock.settings.pane.launchpad"
        case .startMenu: "dock.settings.pane.startMenu"
        case .windowManagement: "dock.settings.pane.windowManagement"
        case .actions: "dock.settings.pane.actions"
        case .externalWidgets: "dock.settings.pane.externalWidgets"
        case .behaviorLaunch: "dock.settings.pane.launch"
        case .behaviorSystemDock: "dock.settings.pane.systemDock"
        case .permissions: "dock.settings.pane.permissions"
        }
    }

    var symbolName: String {
        switch self {
        case .profiles: "person.crop.rectangle.stack"
        case .appearanceGeneral: "slider.horizontal.3"
        case .appearanceIndicators: "circle.bottomhalf.filled"
        case .appearanceTileLayout: "square.grid.3x3"
        case .appearanceWindowShape: "rectangle.dashed"
        case .appearanceWindowBackground: "rectangle.fill"
        case .appearanceWidgets: "puzzlepiece.extension.fill"
        case .appearanceThemes: "paintpalette"
        case .appIcons: "app.badge"
        case .behaviorGeneral: "slider.horizontal.3"
        case .behaviorPlacement: "arrow.up.and.down.and.arrow.left.and.right"
        case .behaviorVisibility: "eye"
        case .behaviorAppTileClick: "cursorarrow.click"
        case .behaviorAppFolders: "folder"
        case .behaviorWidgets: "puzzlepiece.extension"
        case .hiddenApps: "eye.slash"
        case .launchpad: "square.grid.3x3.fill"
        case .startMenu: "square.grid.2x2"
        case .windowManagement: "rectangle.on.rectangle"
        case .actions: "list.bullet.rectangle"
        case .externalWidgets: "bag"
        case .behaviorLaunch: "power"
        case .behaviorSystemDock: "dock.rectangle"
        case .permissions: "lock.shield"
                        }
    }

    var tileColor: Color {
        switch self {
        case .profiles: .indigo
        case .appearanceGeneral: .teal
        case .appearanceIndicators: .green
        case .appearanceTileLayout: .orange
        case .appearanceWindowShape: .indigo
        case .appearanceWindowBackground: .blue
        case .appearanceWidgets: .purple
        case .appearanceThemes: .pink
        case .appIcons: .pink
        case .behaviorGeneral: .gray
        case .behaviorPlacement: .teal
        case .behaviorVisibility: .cyan
        case .behaviorAppTileClick: .mint
        case .behaviorAppFolders: .yellow
        case .behaviorWidgets: .purple
        case .hiddenApps: .gray
        case .launchpad: .indigo
        case .startMenu: .mint
        case .windowManagement: .blue
        case .actions: .red
        case .externalWidgets: .purple
        case .behaviorLaunch: .green
        case .behaviorSystemDock: .gray
        case .permissions: .red
        }
    }

}

private struct SettingsSection: Identifiable {
    let id: String
    let title: String?
    let titleKey: String?
    let panes: [SettingsPane]
}

private let settingsSections: [SettingsSection] = [
    SettingsSection(id: "profiles", title: "Profiles", titleKey: "dock.settings.section.profiles", panes: [.profiles]),
    SettingsSection(id: "appearance", title: "Appearance", titleKey: "dock.settings.section.appearance", panes: [
        .appearanceThemes,
        .appearanceGeneral,
        .appearanceIndicators,
        .appearanceTileLayout,
        .appearanceWindowShape,
        .appearanceWindowBackground,
        .appearanceWidgets,
        .appIcons
    ]),
    SettingsSection(id: "behavior", title: "Behavior", titleKey: "dock.settings.section.behavior", panes: [
        .behaviorGeneral,
        .behaviorPlacement,
        .behaviorVisibility,
        .behaviorAppTileClick,
        .behaviorAppFolders,
        .behaviorWidgets,
        .hiddenApps
    ]),
    SettingsSection(id: "features", title: "Features", titleKey: "dock.settings.section.features", panes: [
        .launchpad,
        .startMenu,
        .windowManagement,
        .actions,
        .externalWidgets
    ]),
    SettingsSection(id: "system", title: "System", titleKey: "dock.settings.section.system", panes: [
        .behaviorLaunch,
        .behaviorSystemDock,
        .permissions
    ])
]

/// Deep-link mailbox for the Settings window. Surfaces in the
/// sidebar pane selector when the window opens (or on the next
/// observation tick if the window is already open). Used by the
/// divider context menu's "Send Feedback" entry today; can carry
/// any future "jump to pane X" shortcuts the rest of the app needs.
@MainActor
@Observable
final class SettingsNavigator {
    static let shared = SettingsNavigator()
    private init() {}

    /// String form of `SettingsPane.rawValue`. Untyped here so callers
    /// don't need to import the private enum.
    var pendingPaneID: String?

    func requestPane(id: String) {
        pendingPaneID = id
        SideDockEngineCoordinator.shared.onOpenSettingsRequested?()
    }
}

struct SettingsRootView: View {
    @State private var selection: SettingsPane = .profiles
    @State private var history: [SettingsPane] = [.profiles]
    @State private var historyIndex: Int = 0
    // Suppresses history pushes when the selection change originated from
    // a back/forward button rather than a fresh user navigation.
    @State private var isNavigatingHistory = false
    @Bindable private var navigator = SettingsNavigator.shared

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(settingsSections) { section in
                    if let title = section.title {
                        Section(title) {
                            paneRows(section.panes)
                        }
                    } else {
                        Section {
                            paneRows(section.panes)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
            .listStyle(.sidebar)
        } detail: {
            SettingsDetailView(pane: selection)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                HStack(spacing: 2) {
                    Button(action: goBack) {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(!canGoBack)
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back")

                    Button(action: goForward) {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(!canGoForward)
                    .keyboardShortcut("]", modifiers: .command)
                    .help("Forward")
                }
            }
        }
        .onAppear { consumePendingPane() }
        .onChange(of: navigator.pendingPaneID) { _ in consumePendingPane() }
        .onChange(of: selection) { newPane in recordHistory(newPane) }
    }

    private var canGoBack: Bool { historyIndex > 0 }
    private var canGoForward: Bool { historyIndex < history.count - 1 }

    private func goBack() {
        guard canGoBack else { return }
        isNavigatingHistory = true
        historyIndex -= 1
        selection = history[historyIndex]
    }

    private func goForward() {
        guard canGoForward else { return }
        isNavigatingHistory = true
        historyIndex += 1
        selection = history[historyIndex]
    }

    private func recordHistory(_ pane: SettingsPane) {
        if isNavigatingHistory {
            isNavigatingHistory = false
            return
        }
        if historyIndex < history.count - 1 {
            history.removeSubrange((historyIndex + 1)...)
        }
        if history.last != pane {
            history.append(pane)
            historyIndex = history.count - 1
        }
    }

    private func consumePendingPane() {
        guard let id = navigator.pendingPaneID,
              let pane = SettingsPane(rawValue: id) else { return }
        selection = pane
        navigator.pendingPaneID = nil
    }

    @ViewBuilder
    private func paneRows(_ panes: [SettingsPane]) -> some View {
        ForEach(panes) { pane in
            HStack(spacing: 8) {
                PaneIconBadge(symbol: pane.symbolName, color: pane.tileColor)
                Text(pane.title)
                Spacer(minLength: 8)
            }
            .tag(pane)
        }
    }
}

private struct PaneIconBadge: View {
    let symbol: String
    let color: Color

    @Environment(\.colorScheme) private var colorScheme

    private static let tileSize: CGFloat = 22
    private static let symbolSize: CGFloat = 12
    private static let cornerRadius: CGFloat = 5

    var body: some View {
        let isDark = colorScheme == .dark
        RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous)
            .fill(isDark ? Color.black : color)
            .frame(width: Self.tileSize, height: Self.tileSize)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: Self.symbolSize, weight: .semibold))
                    .foregroundStyle(isDark ? color : Color.white)
            }
    }
}

private struct SettingsDetailView: View {
    let pane: SettingsPane

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            selectedView
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .navigationTitle(pane.title)
    }

    @ViewBuilder
    private var selectedView: some View {
        switch pane {
        case .profiles:
            ProfilesSettingsView()
        case .appearanceGeneral:
            AppearanceSettingsView(subsection: .general)
        case .appearanceIndicators:
            AppearanceSettingsView(subsection: .indicators)
        case .appearanceTileLayout:
            AppearanceSettingsView(subsection: .tileLayout)
        case .appearanceWindowShape:
            AppearanceSettingsView(subsection: .windowShape)
        case .appearanceWindowBackground:
            AppearanceSettingsView(subsection: .windowBackground)
        case .appearanceWidgets:
            AppearanceSettingsView(subsection: .widgets)
        case .appearanceThemes:
            ThemesSettingsView()
        case .appIcons:
            AppIconsSettingsView()
        case .behaviorGeneral:
            BehaviorSettingsView(subsection: .general)
        case .behaviorPlacement:
            BehaviorSettingsView(subsection: .placement)
        case .behaviorVisibility:
            BehaviorSettingsView(subsection: .visibility)
        case .behaviorAppTileClick:
            BehaviorSettingsView(subsection: .appTileClick)
        case .behaviorAppFolders:
            BehaviorSettingsView(subsection: .appFolders)
        case .behaviorWidgets:
            BehaviorSettingsView(subsection: .widgets)
        case .hiddenApps:
            HiddenAppsSettingsView()
        case .launchpad:
            LaunchpadSettingsView()
        case .startMenu:
            StartMenuSettingsView()
        case .windowManagement:
            WindowManagementSettingsView()
        case .actions:
            ActionCatalogSettingsView()
        case .externalWidgets:
            WidgetsSettingsView()
        case .behaviorLaunch:
            BehaviorSettingsView(subsection: .launch)
        case .behaviorSystemDock:
            BehaviorSettingsView(subsection: .systemDock)
        case .permissions:
            PermissionsSettingsView()
        }
    }
}

struct EmbeddedSideDockSettingsView: View {
    @State private var selectedSectionID: String = settingsSections.first?.id ?? "profiles"
    @State private var selection: SettingsPane = .profiles
    @Bindable private var navigator = SettingsNavigator.shared

    private var activeSection: SettingsSection {
        settingsSections.first(where: { $0.id == selectedSectionID }) ?? settingsSections[0]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(settingsSections) { section in
                            let isSelected = section.id == selectedSectionID
                            Button {
                                selectedSectionID = section.id
                                if !section.panes.contains(selection), let firstPane = section.panes.first {
                                    selection = firstPane
                                }
                            } label: {
                                Text(LocalizationService.shared.localized(section.titleKey ?? "dock.settings.section.profiles"))
                                    .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if activeSection.panes.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(activeSection.panes) { pane in
                                let isSelected = pane == selection
                                Button {
                                    selection = pane
                                } label: {
                                    Label(LocalizationService.shared.localized(pane.titleKey), systemImage: pane.symbolName)
                                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 5)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(isSelected ? pane.tileColor.opacity(0.18) : Color.primary.opacity(0.04))
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: selection.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(selection.tileColor.gradient)
                        )

                    Text(LocalizationService.shared.localized(selection.titleKey))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)

                    Spacer()
                }

                SettingsDetailView(pane: selection)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if let pending = navigator.pendingPaneID, let pane = SettingsPane(rawValue: pending) {
                selection = pane
                if let sec = settingsSections.first(where: { $0.panes.contains(pane) }) {
                    selectedSectionID = sec.id
                }
                navigator.pendingPaneID = nil
            }
        }
        .onChange(of: navigator.pendingPaneID) { _, newValue in
            guard let newValue, let pane = SettingsPane(rawValue: newValue) else { return }
            selection = pane
            if let sec = settingsSections.first(where: { $0.panes.contains(pane) }) {
                selectedSectionID = sec.id
            }
            navigator.pendingPaneID = nil
        }
    }
}
