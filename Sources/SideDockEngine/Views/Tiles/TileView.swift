//
//  TileView.swift
//  MacStash
//
//  Generic tile wrapper. Picks a concrete content view based on the tile's
//  case and applies any chrome shared across all tile types (hover, etc).
//

import AppKit
import Combine
import OSLog
import QuickLookThumbnailing
import SwiftUI
import MacStashCore

@inline(__always)
private func L(_ key: String) -> String {
    LocalizationService.shared.localized(key)
}


struct TileView: View {
    private static let logger = Logger(subsystem: "com.macstash.app", category: "TileTap")

    let tile: Tile
    let isDragging: Bool
    let isDocumentDropTarget: Bool
    let isAppFolderDropTarget: Bool
    let isTrashDropTarget: Bool
    /// Caller-supplied icon extent, set when magnification is active so
    /// proportional metrics (corner radius, content padding) scale with
    /// the rendered frame instead of staying at the resting tile size.
    /// `nil` falls back to the shared `DockLayoutService` size.
    let renderedTileSize: CGFloat?
    private let dockSettings = DockSettingsService.shared
    @ObservedObject private var layout = DockLayoutService.shared
    @Bindable private var preferences = SideDockPreferences.shared
    @ObservedObject private var workspace = WorkspaceService.shared
    // Not an @ObservedObject: media state is read only inside context-menu
    // and tap closures (never during `body`). Observing it here would
    // re-render every tile on each MediaRemote snapshot — which arrives
    // continuously while audio plays. Reach the shared instance directly.
    private var mediaPlayback: MediaPlaybackService { .shared }
    @ObservedObject private var editMode = DockEditModeService.shared
    @ObservedObject private var widgetExpansion = WidgetExpansionWindowController.shared
    @ObservedObject private var dockDrag = DockDragService.shared
    @State private var isHovering = false
    @State private var isTooltipPresented = false
    @State private var tooltipDelayTask: Task<Void, Never>?
    @State private var globalTileFrameBox = TileFrameBox()

    private var globalTileFrame: CGRect {
        globalTileFrameBox.rect
    }
    @State private var isFolderPopoverPresented = false
    @State private var isFolderListMenuPresented = false
    @State private var isAppFolderPopoverPresented = false
    @State private var isAppFolderListMenuPresented = false
    @State private var isContextMenuPresented = false
    @State private var widgetExpansionTask: Task<Void, Never>?
    @State private var folderSnapshot: FolderContentsSnapshot = .loaded([])
    @State private var lastFolderPopoverDismissedAt: TimeInterval = 0
    @State private var windowPreviewDelayTask: Task<Void, Never>?
    @ObservedObject private var windowPreview = WindowPreviewWindowController.shared
    @ObservedObject private var tilePress = TilePressService.shared
    @ObservedObject private var dockBadges = DockBadgeService.shared

    private static let finderBundleIdentifier = "com.apple.finder"
    private static let folderPopoverRetapGuardInterval: TimeInterval = 0.25

    init(
        tile: Tile,
        isDragging: Bool = false,
        isDocumentDropTarget: Bool = false,
        isAppFolderDropTarget: Bool = false,
        isTrashDropTarget: Bool = false,
        renderedTileSize: CGFloat? = nil
    ) {
        self.tile = tile
        self.isDragging = isDragging
        self.isDocumentDropTarget = isDocumentDropTarget
        self.isAppFolderDropTarget = isAppFolderDropTarget
        self.isTrashDropTarget = isTrashDropTarget
        self.renderedTileSize = renderedTileSize
        self._layout = ObservedObject(wrappedValue: DockLayoutService.shared)
        self._preferences = Bindable(wrappedValue: SideDockPreferences.shared)
        self._workspace = ObservedObject(wrappedValue: WorkspaceService.shared)
        self._editMode = ObservedObject(wrappedValue: DockEditModeService.shared)
        self._widgetExpansion = ObservedObject(wrappedValue: WidgetExpansionWindowController.shared)
        self._dockDrag = ObservedObject(wrappedValue: DockDragService.shared)
        self._dockBadges = ObservedObject(wrappedValue: DockBadgeService.shared)
    }

    private func contextActions(modifierFlags: NSEvent.ModifierFlags) -> [ContextAction] {

        if let catalogActions = MenuCatalogService.shared.contextActions(for: tile, modifierFlags: modifierFlags) {
            switch tile.content {
            case .app(let app):
                return appContextActions(for: app, modifierFlags: modifierFlags, baseActions: catalogActions)
            case .trash:
                return catalogActions
            case .launchpad, .startMenu:
                var actions = catalogActions
                if !customTileActions.isEmpty {
                    actions.append(.divider)
                    actions.append(contentsOf: customTileActions)
                }
                return actions
            case .folder:
                var actions = folderPresentationContextActions + [.divider] + catalogActions
                if isTrailingTile {
                    actions.append(.divider)
                    actions.append(.action(L("Remove from Dock")) {
                        removeTile()
                    })
                }
                return actions
            case .minimizedWindow, .appFolder, .widget, .smartStack, .spacer, .flexibleSpacer, .divider:
                break
            }
        }

        switch tile.content {
        case .app(let app):
            return appContextActions(for: app, modifierFlags: modifierFlags)
        case .minimizedWindow(let window):
            return minimizedWindowContextActions(for: window, modifierFlags: modifierFlags)
        case .appFolder(let folder):
            return appFolderContextActions(for: folder)
        case .launchpad:
            var actions: [ContextAction] = []

            if preferences.enablesLaunchpadOverlay {
                actions.append(.action(L("Open Launchpad")) {
                    LaunchpadOverlayService.shared.present()
                })
            }

            if !customTileActions.isEmpty {
                if !actions.isEmpty {
                    actions.append(.divider)
                }
                actions.append(contentsOf: customTileActions)
            }

            return actions
        case .startMenu:
            var actions: [ContextAction] = []

            if preferences.enablesStartMenuOverlay {
                actions.append(.action(L("Open Start Menu")) {
                    StartMenuService.shared.present()
                })
            }

            if !customTileActions.isEmpty {
                if !actions.isEmpty {
                    actions.append(.divider)
                }
                actions.append(contentsOf: customTileActions)
            }

            return actions
        case .widget(let widget):
            return widgetContextActions(for: widget)
        case .smartStack(let stack):
            return smartStackContextActions(for: stack)
        case .folder(let folder):
            var actions = folderPresentationContextActions + [.divider,
                .action(L("Open in Finder")) {
                    Task {
                        _ = await AppleScriptService.shared.openFinderWindow(for: folder.url)
                    }
                },
                .action(L("Reveal in Finder")) {
                    Task {
                        _ = await AppleScriptService.shared.revealInFinder(folder.url)
                    }
                }
            ]

            if isTrailingTile {
                actions.append(.divider)
                actions.append(.action(L("Remove from Dock")) {
                    removeTile()
                })
            }

            return actions
        case .trash:
            return [
                .action(L("Open Trash")) {
                    Task {
                        _ = await AppleScriptService.shared.openTrash()
                    }
                },
                .divider,
                .action(L("Empty Trash"), isDestructive: true) {
                    Task {
                        _ = await AppleScriptService.shared.emptyTrash()
                    }
                }
            ]
        case .spacer, .flexibleSpacer, .divider:
            return customTileActions
        }
    }

    private var folderPresentationContextActions: [ContextAction] {
        guard case .folder(let folder) = tile.content else {
            return []
        }

        return [
            .submenu(L("Display as"), children: [
                .action(L("Folder"), isOn: folderDisplayMode == .folder) {
                    TileStore.shared.setFolderDisplayMode(tileID: tile.id, folderURL: folder.url, mode: .folder)
                },
                .action(L("Contents"), isOn: folderDisplayMode == .contents) {
                    TileStore.shared.setFolderDisplayMode(tileID: tile.id, folderURL: folder.url, mode: .contents)
                }
            ]),
            .submenu(L("View Content as"), children: viewContentSubmenuChildren(folder: folder)),
            .submenu(L("Sort By"), children: FolderTileSortMode.allCases.map { mode in
                .action(mode.title, isOn: folderSortMode == mode) {
                    TileStore.shared.setFolderSortMode(tileID: tile.id, folderURL: folder.url, mode: mode)
                }
            })
        ]
    }

    private var folderDisplayMode: FolderTileDisplayMode {
        guard case .folder(let folder) = tile.content else {
            return .contents
        }
        return TileStore.shared.folderDisplayMode(tileID: tile.id, folderURL: folder.url)
    }

    private var folderContentViewMode: FolderTileContentViewMode {
        guard case .folder(let folder) = tile.content else {
            return .grid
        }

        return TileStore.shared.folderContentViewMode(tileID: tile.id, folderURL: folder.url)
    }

    private var appFolderContentViewMode: FolderTileContentViewMode {
        guard case .appFolder = tile.content else {
            return .grid
        }

        return TileStore.shared.appFolderContentViewMode(tileID: tile.id)
    }

    private var appFolderDisplayMode: AppFolderTileDisplayMode {
        guard case .appFolder = tile.content else {
            return .grid
        }

        return TileStore.shared.appFolderDisplayMode(tileID: tile.id)
    }

    private var folderSortMode: FolderTileSortMode {
        guard case .folder(let folder) = tile.content else {
            return .dateAdded
        }

        return TileStore.shared.folderSortMode(tileID: tile.id, folderURL: folder.url)
    }

    private var customTileActions: [ContextAction] {
        guard isPinnedTile || isTrailingTile else {
            return []
        }

        var actions: [ContextAction] = [
            .action(L("Edit Dock...")) {
                DockEditModeService.shared.enter()
            }
        ]

        if case .spacer = tile.content {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if case .flexibleSpacer = tile.content {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if case .divider = tile.content {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if case .widget = tile.content {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if case .smartStack = tile.content {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if case .appFolder = tile.content {
            actions.append(.divider)
            actions.append(.submenu(L("Display As"), children: [
                .action(L("Grid"), isOn: appFolderDisplayMode == .grid) {
                    TileStore.shared.setAppFolderDisplayMode(tileID: tile.id, mode: .grid)
                },
                .action(L("Stack"), isOn: appFolderDisplayMode == .stack) {
                    TileStore.shared.setAppFolderDisplayMode(tileID: tile.id, mode: .stack)
                }
            ]))
            actions.append(.submenu(L("View Content as"), children: [
                .action(L("Grid"), isOn: appFolderContentViewMode == .grid) {
                    TileStore.shared.setAppFolderContentViewMode(tileID: tile.id, mode: .grid)
                },
                .action(L("List"), isOn: appFolderContentViewMode == .list) {
                    TileStore.shared.setAppFolderContentViewMode(tileID: tile.id, mode: .list)
                },
                .action(L("Inline"), isOn: appFolderContentViewMode == .inline) {
                    TileStore.shared.setAppFolderContentViewMode(tileID: tile.id, mode: .inline)
                }
            ]))
            actions.append(.divider)
            actions.append(.action(L("Rename Folder...")) {
                TileStore.shared.presentRenameAppFolderPrompt(tileID: tile.id)
            })
            actions.append(.action(L("Ungroup Folder")) {
                TileStore.shared.ungroupAppFolder(tileID: tile.id)
            })
        }

        switch tile.content {
        case .launchpad, .startMenu:
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        default:
            break
        }

        return actions
    }

    private var isPinnedTile: Bool {
        tile.id.hasPrefix("pinned:")
    }

    private var isTrailingTile: Bool {
        tile.id.hasPrefix("trailing:")
    }

    private func removeTile() {
        if isPinnedTile {
            TileStore.shared.removePinnedItem(tileID: tile.id)
        } else if isTrailingTile {
            TileStore.shared.removeTrailingItem(tileID: tile.id)
        }
    }

    private var isAppContent: Bool {
        if case .app = tile.content { return true }
        return false
    }

    /// Content types that participate in the press/drop-target darken.
    /// Apps, folders (both kinds), and trash are launchable/drop targets
    /// where the darken communicates "this is the thing you're acting
    /// on"; widgets/spacers/dividers don't need the affordance.
    private var participatesInPressDarken: Bool {
        switch tile.content {
        case .app, .appFolder, .folder, .trash:
            return true
        case .minimizedWindow, .spacer, .flexibleSpacer, .divider, .launchpad, .startMenu, .widget, .smartStack:
            return false
        }
    }

    /// Combined darken trigger: pressed (mouse-down before release,
    /// tracked by `TilePressService`'s NSEvent monitor) or active
    /// drop-target. Drives the `.brightness` darken below.
    private var pressDarkenSignal: Bool {
        participatesInPressDarken && (tilePress.pressedTileID == tile.id || isDocumentDropTarget)
    }

    private var showsAppFolderDropBackdrop: Bool {
        isAppContent && isAppFolderDropTarget
    }

    private var tileBodyOpacity: Double {
        1
    }

    /// `brightness(-0.35)` darkens icons in place without thinning them
    /// out the way a 0.5 opacity dim would (since opacity also makes the
    /// background show through, which on a transparent dock reads as
    /// "fading away" rather than "being pressed").
    private var pressDarkenAmount: Double {
        pressDarkenSignal ? -0.35 : 0
    }

    /// Background drawn behind the tile when the cursor is over it.
    /// Drives the Win10-style "lighten on hover" treatment; respects
    /// the theme/user-supplied color, image, opacity, and clip radius.
    /// `EmptyView` when no source is set so the tile stays transparent.
    @ViewBuilder
    private var hoverBackground: some View {
        if isHovering, hasHoverBackground {
            let cornerRadius = preferences.effectiveTileHoverBackgroundCornerRadius
            let opacity = preferences.effectiveTileHoverBackgroundOpacity
            ZStack {
                if let url = preferences.effectiveTileHoverBackgroundImageURL,
                   let image = IconCacheService.shared.image(forImageFileURL: url) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else if let color = preferences.effectiveTileHoverBackgroundColor {
                    Color(nsColor: color)
                }
            }
            .opacity(opacity)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .allowsHitTesting(false)
        }
    }

    private var hasHoverBackground: Bool {
        guard supportsHoverBackground else { return false }
        return preferences.effectiveTileHoverBackgroundImageURL != nil
            || preferences.effectiveTileHoverBackgroundColor != nil
    }

    /// Only "tappable" tiles (icons that act like apps or files) get
    /// the hover treatment. Widgets, smart stacks, and structural
    /// fixtures (dividers, spacers) stay flat, a hover halo on a
    /// widget reads as a misfire.
    private var supportsHoverBackground: Bool {
        switch tile.content {
        case .app, .appFolder, .folder, .trash, .launchpad, .startMenu:
            true
        case .widget, .smartStack, .divider, .spacer, .flexibleSpacer,
             .minimizedWindow:
            false
        }
    }

    /// Background drawn under the *foreground* (frontmost) app's tile.
    /// Independent of hover, both can stack, with hover painted on top.
    /// Updates live via `WorkspaceService.frontmostBundleIdentifier`.
    @ViewBuilder
    private var activeBackground: some View {
        if isFrontmostTile, hasActiveBackground {
            let cornerRadius = preferences.effectiveTileActiveBackgroundCornerRadius
            let opacity = preferences.effectiveTileActiveBackgroundOpacity
            ZStack {
                if let url = preferences.effectiveTileActiveBackgroundImageURL,
                   let image = IconCacheService.shared.image(forImageFileURL: url) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                } else if let color = preferences.effectiveTileActiveBackgroundColor {
                    Color(nsColor: color)
                }
            }
            .opacity(opacity)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .allowsHitTesting(false)
        }
    }

    private var hasActiveBackground: Bool {
        preferences.effectiveTileActiveBackgroundImageURL != nil
            || preferences.effectiveTileActiveBackgroundColor != nil
    }

    /// True when this tile represents the currently foreground app
    /// (or any app inside a grouped folder is foreground).
    private var isFrontmostTile: Bool {
        switch tile.content {
        case .app(let app):
            return workspace.isFrontmost(bundleIdentifier: app.bundleIdentifier)
        case .appFolder(let folder):
            return folder.apps.contains { app in
                workspace.isFrontmost(bundleIdentifier: app.bundleIdentifier)
            }
        case .folder, .launchpad, .startMenu, .widget, .smartStack, .spacer, .flexibleSpacer, .divider, .trash, .minimizedWindow:
            return false
        }
    }

    /// Notification badge text to paint over this tile, or `nil` when the
    /// feature is off or the app has no badge. App folders show the summed
    /// numeric badge of the apps they contain (mirroring how the count rolls
    /// up when running apps collapse into a folder).
    private var badgeText: String? {
        guard preferences.showsAppBadges else { return nil }
        switch tile.content {
        case .app(let app):
            return dockBadges.badge(forBundleIdentifier: app.bundleIdentifier)
        case .appFolder(let folder):
            // In per-app mode the badges are painted on the individual
            // preview icons instead of rolled up here — but the grid
            // preview is the only layout that can show them. Stack mode
            // can't badge buried icons, so it falls back to the combined
            // total like `.combined` does.
            if preferences.folderBadgeMode == .perApp, appFolderDisplayMode == .grid {
                return nil
            }
            let total = folder.apps.reduce(0) { sum, app in
                sum + (dockBadges.badge(forBundleIdentifier: app.bundleIdentifier).flatMap(Int.init) ?? 0)
            }
            return total > 0 ? String(total) : nil
        case .folder, .launchpad, .startMenu, .widget, .smartStack, .spacer, .flexibleSpacer, .divider, .trash, .minimizedWindow:
            return nil
        }
    }

    /// Effective drop shadow applied behind the tile's icon content.
    /// Returns `Color.clear` when no shadow color is set, combined
    /// with a 0 radius below, that makes `.shadow(...)` a true no-op.
    private var iconShadowColor: Color {
        guard let nsColor = preferences.effectiveIconShadowColor else {
            return Color.clear
        }
        return Color(nsColor: nsColor)
            .opacity(preferences.effectiveIconShadowOpacity)
    }

    private var iconShadowRadius: CGFloat {
        preferences.effectiveIconShadowColor == nil ? 0 : preferences.effectiveIconShadowRadius
    }

    var body: some View {
        #if DEBUG
        let _ = Self._printChanges()
        #endif

        tileBody
    }

    private var tileBody: some View {
        laidOutContent
            // Icon-only padding: shrinks the rendered icon without
            // touching the tile's layout box. Sized per theme/user.
            .padding(appliedTileIconPadding)
            .scaleEffect(isHovering ? preferences.effectiveTileHoverScale : 1)
            .shadow(color: iconShadowColor, radius: iconShadowRadius)
            .opacity(tileBodyOpacity * (isHovering ? preferences.effectiveTileHoverOpacity : 1))
            .brightness(pressDarkenAmount)
            .animation(.easeInOut(duration: 0.12), value: pressDarkenSignal)
            .animation(.easeInOut(duration: 0.15), value: isHovering)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            .background(hoverBackground)
            .background(activeBackground)
            .overlay(alignment: runningIndicatorAlignment) {
                runningIndicator
                    .padding(runningIndicatorEdge, runningIndicatorInset)
                    .offset(x: runningIndicatorOffsetVector.width, y: runningIndicatorOffsetVector.height)
            }
            .overlay(alignment: .topTrailing) {
                if let badgeText {
                    DockBadgeView(text: badgeText)
                        .padding(appliedTileIconPadding)
                }
            }
            .contentShape(Rectangle())
            .onHover(perform: updateHoverState)
            .onTapGesture(perform: handleTap)
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .global)
            } action: { newFrame in
                globalTileFrameBox.rect = newFrame
            }
            .onChange(of: isHovering) { isHovering in
                TilePressService.shared.registerHover(tileID: tile.id, isHovering: isHovering)
                updateWidgetExpansionPresentation(isHovering: isHovering, sourceFrame: globalTileFrame)
            }
            .onDisappear {
                tooltipDelayTask?.cancel()
                tooltipDelayTask = nil
                widgetExpansionTask?.cancel()
                widgetExpansionTask = nil
                windowPreviewDelayTask?.cancel()
                windowPreviewDelayTask = nil
                isHovering = false
                WidgetExpansionWindowController.shared.dismiss(sourceTileID: tile.id)
                isTooltipPresented = false
                isFolderPopoverPresented = false
                isFolderListMenuPresented = false
                isAppFolderPopoverPresented = false
                isAppFolderListMenuPresented = false
                isContextMenuPresented = false
                WindowPreviewWindowController.shared.dismiss(sourceTileID: tile.id)
                TilePressService.shared.clearHover(tileID: tile.id)
            }
            .onChange(of: isFolderPopoverPresented) { isPresented in
                updateTooltipPresentation()
                guard !isPresented else { return }
                lastFolderPopoverDismissedAt = Date.timeIntervalSinceReferenceDate
            }
            .onChange(of: isFolderListMenuPresented) { _ in
                updateTooltipPresentation()
            }
            .onChange(of: isAppFolderListMenuPresented) { _ in
                updateTooltipPresentation()
            }
            .onChange(of: editMode.isActive) { isActive in
                guard isActive else { return }
                widgetExpansionTask?.cancel()
                widgetExpansionTask = nil
                WidgetExpansionWindowController.shared.dismiss(sourceTileID: tile.id)
            }
            .onChange(of: windowPreview.activeSourceTileID) { _ in
                updateTooltipPresentation()
            }
            .onChange(of: dockDrag.springLoadedTileID) { springLoaded in
                guard springLoaded == tile.id else { return }
                switch tile.content {
                case .appFolder:
                    if !isAppFolderPopoverPresented {
                        isAppFolderPopoverPresented = true
                    }
                case .folder:
                    if !isFolderPopoverPresented {
                        isFolderPopoverPresented = true
                    }
                default:
                    return
                }
            }
            .background {
                ContextActionMenuPresenter(
                    actionProvider: contextActions(modifierFlags:),
                    preferredEdge: inwardMenuEdge,
                    onPresentationChanged: updateContextMenuPresentation
                )

                if let tooltipTitle {
                    TileTooltipPopoverPresenter(
                        title: tooltipTitle,
                        isPresented: isTooltipPresented,
                        preferredEdge: inwardPopoverEdge,
                        repositionKey: isTooltipPresented ? (effectiveTileSize / 4).rounded() : 0
                    )
                    .allowsHitTesting(false)
                }

                if case .folder(let folder) = tile.content {
                    if folderContentViewMode == .list {
                        FolderListMenuPresenter(
                            tile: FolderTile(
                                url: folder.url,
                                displayName: folder.displayName,
                                displayMode: folderDisplayMode,
                                contentViewMode: folderContentViewMode,
                                sortMode: folderSortMode
                            ),
                            isPresented: $isFolderListMenuPresented,
                            preferredEdge: inwardPopoverEdge
                        )
                    } else if folderContentViewMode == .fan,
                              position == .bottom,
                              case .loaded(let snapshotItems) = folderSnapshot,
                              snapshotItems.count <= FolderFanView.maximumItemCount {
                        // Fan mode: bottom-anchored parabolic overlay,
                        // only when the folder fits in a single bow.
                        // Larger folders silently fall through to the
                        // grid popover below — `>10 items → grid` is
                        // intentional per spec.
                        // Keep the sort order as-is. The fan curve
                        // already places item 0 at the bottom of the
                        // arc (closest to the tile) and the last item
                        // at the top — so the newest entry (sorted
                        // first) sits near the tile and the oldest
                        // ends up at the top of the fan naturally.
                        let fanItems = FolderAccessService.shared.sortedItems(
                            in: snapshotItems,
                            sortMode: folderSortMode
                        )
                        FolderFanPresenter(
                            folderURL: folder.url,
                            items: fanItems,
                            isPresented: $isFolderPopoverPresented
                        )
                    } else {
                        FolderPopoverPresenter(
                            tile: FolderTile(
                                url: folder.url,
                                displayName: folder.displayName,
                                displayMode: folderDisplayMode,
                                contentViewMode: folderContentViewMode,
                                sortMode: folderSortMode
                            ),
                            initialSnapshot: folderSnapshot,
                            isPresented: $isFolderPopoverPresented,
                            preferredEdge: inwardPopoverEdge
                        )
                    }
                }

                if case .appFolder(let folder) = tile.content {
                    let presentedFolder = AppFolderTile(
                        identifier: folder.identifier,
                        displayName: folder.displayName,
                        apps: folder.apps,
                        displayMode: appFolderDisplayMode,
                        contentViewMode: appFolderContentViewMode
                    )

                    if appFolderContentViewMode == .list {
                        AppFolderListMenuPresenter(
                            tile: presentedFolder,
                            tileID: tile.id,
                            isPresented: $isAppFolderListMenuPresented,
                            preferredEdge: inwardPopoverEdge
                        )
                    } else if appFolderContentViewMode == .grid {
                        AppFolderPopoverPresenter(
                            tile: presentedFolder,
                            tileID: tile.id,
                            isPresented: $isAppFolderPopoverPresented,
                            preferredEdge: inwardPopoverEdge
                        )
                    }
                }
            }
    }

    @ViewBuilder
    private var laidOutContent: some View {
        switch tile.content {
        case .app(let app) where app.displayedWidget != nil:
            GeometryReader { proxy in
                displayedContent
                    .frame(
                        width: max(0, proxy.size.width - contentInsets.width * 2),
                        height: max(0, proxy.size.height - contentInsets.height * 2)
                    )
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        case .appFolder, .launchpad, .startMenu, .widget, .smartStack:
            GeometryReader { proxy in
                displayedContent
                    .frame(
                        width: max(0, proxy.size.width - contentInsets.width * 2),
                        height: max(0, proxy.size.height - contentInsets.height * 2)
                    )
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
        case .folder, .trash:
            displayedContent
                .padding(contentPaddingEdges, contentPadding)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .app, .minimizedWindow, .spacer, .flexibleSpacer, .divider:
            displayedContent
                .background(appFolderDropTargetBackdrop)
                .padding(contentPaddingEdges, contentPadding)
                .animation(.bouncy(duration: 0.4, extraBounce: 0.05), value: showsAppFolderDropBackdrop)
        }
    }

    private var displayedContent: some View {
        content
    }

    @ViewBuilder
    private var runningIndicator: some View {
        if showsRunningIndicator {
            switch preferences.effectiveActiveIndicatorShape {
            case .none:
                EmptyView()
            case .dot, .pill, .underline:
                runningIndicatorShape
                    .frame(width: runningIndicatorSize.width, height: runningIndicatorSize.height)
                    .foregroundStyle(Color(nsColor: preferences.effectiveActiveIndicatorColor).opacity(0.9))
            case .image:
                if let runningIndicatorImage {
                    // Render the artwork in its natural (horizontal)
                    // orientation, rotate, then claim the post-rotation
                    // bounding box. Without the rotation the outer frame
                    // is tall+narrow on vertical docks but aspect-fit
                    // letterboxes the wide artwork into a sliver.
                    Image(nsImage: runningIndicatorImage)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(
                            maxWidth: runningIndicatorImageLength,
                            maxHeight: runningIndicatorImageThickness
                        )
                        .rotationEffect(runningIndicatorImageRotation)
                        .frame(
                            maxWidth: runningIndicatorSize.width,
                            maxHeight: runningIndicatorSize.height
                        )
                }
            }
        }
    }

    private var showsRunningIndicator: Bool {
        switch tile.content {
        case .app(let app):
            workspace.isRunning(bundleIdentifier: app.bundleIdentifier)
        case .minimizedWindow:
            false
        case .appFolder(let folder):
            folder.apps.contains { app in
                workspace.isRunning(bundleIdentifier: app.bundleIdentifier)
            }
        case .launchpad, .startMenu, .widget, .smartStack, .folder, .spacer, .flexibleSpacer, .divider, .trash:
            false
        }
    }

    @ViewBuilder
    private var runningIndicatorShape: some View {
        switch preferences.effectiveActiveIndicatorShape {
        case .none, .image:
            EmptyView()
        case .dot:
            Circle()
        case .pill:
            Capsule()
        case .underline:
            // Sharp-cornered rectangle that spans the icon edge ,
            // Windows 10-style accent line under running apps.
            Rectangle()
        }
    }

    private var runningIndicatorSize: CGSize {
        switch preferences.effectiveActiveIndicatorShape {
        case .none:
            .zero
        case .dot:
            CGSize(width: runningIndicatorThickness, height: runningIndicatorThickness)
        case .pill:
            if position.isVertical {
                CGSize(width: runningIndicatorThickness, height: runningIndicatorLength)
            } else {
                CGSize(width: runningIndicatorLength, height: runningIndicatorThickness)
            }
        case .underline:
            // Span the icon's full extent along the dock axis; stay
            // thin along the screen-facing axis. The overlay alignment +
            // existing offset keep it flush against the screen-facing
            // edge.
            if position.isVertical {
                CGSize(width: runningIndicatorThickness, height: effectiveTileSize)
            } else {
                CGSize(width: effectiveTileSize, height: runningIndicatorThickness)
            }
        case .image:
            if position.isVertical {
                CGSize(width: runningIndicatorImageThickness, height: runningIndicatorImageLength)
            } else {
                CGSize(width: runningIndicatorImageLength, height: runningIndicatorImageThickness)
            }
        }
    }

    private var runningIndicatorThickness: CGFloat {
        4 * runningIndicatorScale
    }

    private var runningIndicatorLength: CGFloat {
        12 * runningIndicatorScale
    }

    private var runningIndicatorImageThickness: CGFloat {
        10 * runningIndicatorScale
    }

    private var runningIndicatorImageLength: CGFloat {
        20 * runningIndicatorScale
    }

    private var runningIndicatorImageRotation: Angle {
        position.isVertical ? .degrees(90) : .zero
    }

    private var runningIndicatorInset: CGFloat {
        max(1, round(2 * runningIndicatorScale))
    }

    private var runningIndicatorScale: CGFloat {
        let baseScale = max(0.5, min(1, effectiveTileSize / 48))
        return baseScale * max(0.25, preferences.effectiveActiveIndicatorScale)
    }

    private var runningIndicatorOffsetVector: CGSize {
        let baseInward = max((layout.scaled(preferences.effectiveTileVerticalPadding) / 2), 2)
        let totalInward = baseInward + preferences.effectiveActiveIndicatorOffset

        switch position {
        case .top:
            return CGSize(width: 0, height: totalInward)
        case .bottom:
            return CGSize(width: 0, height: -totalInward)
        case .left:
            return CGSize(width: totalInward, height: 0)
        case .right:
            return CGSize(width: -totalInward, height: 0)
        }
    }

    private var runningIndicatorImage: NSImage? {
        guard let url = preferences.effectiveActiveIndicatorImageURL else {
            return nil
        }

        return IconCacheService.shared.image(forImageFileURL: url)
    }

    private var contentPadding: CGFloat {
        switch tile.content {
        case .divider:
            0
        default:
            layout.scaled(preferences.effectiveTileVerticalPadding)
        }
    }

    private var contentPaddingEdges: Edge.Set {
        position.isVertical ? .horizontal : .vertical
    }

    private var nonAppContentPadding: CGFloat {
        // Per-span widget override wins for widget-hosting tiles ,
        // a theme/user can collapse padding to 0 on 2x/3x widgets for
        // an edge-to-edge taskbar look without touching 1x.
        if let span = widgetRenderedSpan,
           let override = preferences.effectiveWidgetContentPadding(for: span) {
            return override
        }
        switch tile.content {
        case .app(let app) where app.displayedWidget != nil:
            return tileChromeInset
        case .appFolder, .widget, .smartStack, .folder, .trash:
            return tileChromeInset
        case .app, .launchpad, .startMenu, .minimizedWindow, .spacer, .flexibleSpacer, .divider:
            return 0
        }
    }

    /// Resolved tile icon padding. Widget tiles whose span opts out
    /// (via the theme's `ignoresAddedPaddings` escape hatch) collapse
    /// to zero so the widget can fill its tile box, needed when a
    /// theme adds icon padding for chunky app tiles but wants 2x/3x
    /// widgets edge-to-edge.
    private var appliedTileIconPadding: CGFloat {
        if let span = widgetRenderedSpan,
           preferences.effectiveWidgetIgnoresAddedPaddings(for: span) {
            return 0
        }
        return layout.scaled(preferences.effectiveTileIconPadding)
    }

    /// Returns the widget's *rendered* span (compressed to .one when
    /// overflow compaction or vertical orientation forces it) for any
    /// tile that hosts a widget. `nil` for non-widget tiles.
    private var widgetRenderedSpan: TileSpan? {
        switch tile.content {
        case .widget(let widget):
            return renderedWidgetSpan(for: widget.effectiveSpan)
        case .smartStack(let stack):
            return renderedWidgetSpan(for: stack.span)
        case .app(let app) where app.displayedWidget != nil:
            return renderedWidgetSpan(for: app.displayedWidget?.effectiveSpan ?? .one)
        default:
            return nil
        }
    }

    private var tileChromeInset: CGFloat {
        floor(effectiveTileSize * 3 / 32)
    }

    private var contentInsets: CGSize {
        CGSize(
            width: nonAppContentPadding + (position.isVertical ? contentPadding : 0),
            height: nonAppContentPadding + (position.isVertical ? 0 : contentPadding)
        )
    }

    private var effectiveTileSize: CGFloat {
        renderedTileSize ?? layout.scaled(dockSettings.displayTileSize)
    }

    private func renderedWidgetSpan(for span: TileSpan) -> TileSpan {
        if layout.compactsWidgetsForOverflow || position.isVertical {
            return .one
        }

        return span
    }

    private var availableWidgetSpans: [TileSpan] {
        // `.four` is theme-only: it can be injected via
        // `layout.insertions` but is not surfaced in the user's "Span"
        // submenu / palette so the widget editor stays focused on the
        // three user-facing sizes.
        let userFacing = TileSpan.allCases.filter { $0 != .four }
        return position.isVertical ? [.one] : userFacing
    }

    private var nonAppTileCornerRadius: CGFloat {
        let maximumCornerRadius = max(0, (effectiveTileSize - nonAppContentPadding * 2) / 2)
        // Per-span override wins for widget tiles. Clamp to the
        // maximum so a theme that sets `cornerRadius: 999` doesn't
        // produce a malformed clip when the tile is small.
        if let span = widgetRenderedSpan,
           let override = preferences.effectiveWidgetCornerRadius(for: span) {
            return min(override, maximumCornerRadius)
        }
        return preferences.effectiveTileClipShape.resolvedCornerRadius(
            base: effectiveTileSize * 0.225,
            maximum: maximumCornerRadius
        )
    }

    /// Corner radius used when painting the app-folder-drop intent backdrop
    /// behind a plain `.app` tile. Mirrors `AppFolderTileView.iconGrid`'s
    /// container so the in-progress folder visually matches a finished one.
    private var appFolderDropTargetCornerRadius: CGFloat {
        let maximumCornerRadius = max(0, effectiveTileSize / 2)
        return preferences.effectiveTileClipShape.resolvedCornerRadius(
            base: effectiveTileSize * 0.225,
            maximum: maximumCornerRadius
        )
    }

    @ViewBuilder
    private var appFolderDropTargetBackdrop: some View {
        if isAppFolderDropTarget && isAppContent {
            RoundedRectangle(
                cornerRadius: appFolderDropTargetCornerRadius,
                style: .continuous
            )
            .fill(Color.black.opacity(0.18))
            .allowsHitTesting(false)
            .transition(.scale)
        }
    }

    private var position: ResolvedDockWindowPosition {
        preferences.windowPosition.resolved(systemOrientation: dockSettings.orientation)
    }

    private var runningIndicatorAlignment: Alignment {
        switch position {
        case .top:
            .top
        case .left:
            .leading
        case .right:
            .trailing
        case .bottom:
            .bottom
        }
    }

    private var runningIndicatorEdge: Edge.Set {
        switch position {
        case .top:
            .top
        case .left:
            .leading
        case .right:
            .trailing
        case .bottom:
            .bottom
        }
    }

    private var inwardPopoverEdge: NSRectEdge {
        switch position {
        case .top:
            .minY
        case .left:
            .maxX
        case .right:
            .minX
        case .bottom:
            .maxY
        }
    }

    private var inwardMenuEdge: NSRectEdge {
        inwardPopoverEdge
    }

    @ViewBuilder
    private var content: some View {
        switch tile.content {
        case .app(let app):
            if let displayedWidget = app.displayedWidget {
                WidgetTileView(
                    tile: displayedWidget,
                    cornerRadius: nonAppTileCornerRadius,
                    renderedSpan: renderedWidgetSpan(for: displayedWidget.effectiveSpan),
                    isWithinStack: false,
                    isExpanded: false,
                    isExpandedPreviewOpen: widgetExpansion.activeSourceTileID == tile.id
                )
            } else {
                AppTileView(
                    tile: app,
                    clipShape: preferences.effectiveTileClipShape,
                    transparencyCompensationInset: tileChromeInset
                )
            }
        case .minimizedWindow(let window):
            MinimizedWindowTileView(tile: window)
        case .appFolder(let folder):
            AppFolderTileView(
                tile: folder,
                cornerRadius: nonAppTileCornerRadius,
                suppressesGroupedOpenedBackdrop: isDragging
            )
        case .launchpad(let launchpad):
            AppTileView(
                tile: AppTile(
                    bundleIdentifier: LaunchpadTile.spotlightBundleIdentifier,
                    displayName: launchpad.title
                ),
                clipShape: preferences.effectiveTileClipShape,
                transparencyCompensationInset: 0,
                iconOverrideURL: preferences.effectiveLaunchpadIconOverrideURL,
                iconOverridePaddingFraction: preferences.launchpadIconPaddingFraction
            )
        case .startMenu(let menu):
            AppTileView(
                tile: AppTile(
                    bundleIdentifier: StartMenuTile.iconBundleIdentifier,
                    displayName: menu.title
                ),
                clipShape: preferences.effectiveTileClipShape,
                transparencyCompensationInset: 0,
                iconOverrideURL: preferences.effectiveStartMenuIconOverrideURL,
                iconOverridePaddingFraction: preferences.effectiveStartMenuIconOverridePadding
            )
        case .widget(let widget):
            WidgetTileView(
                tile: widget,
                cornerRadius: nonAppTileCornerRadius,
                renderedSpan: renderedWidgetSpan(for: widget.effectiveSpan),
                isWithinStack: false,
                isExpanded: false,
                isExpandedPreviewOpen: widgetExpansion.activeSourceTileID == tile.id
            )
        case .smartStack(let stack):
            SmartStackTileView(
                tile: stack,
                cornerRadius: nonAppTileCornerRadius,
                renderedSpan: renderedWidgetSpan(for: stack.span)
            )
        case .folder(let folder):
            FolderTileView(
                tile: FolderTile(
                    url: folder.url,
                    displayName: folder.displayName,
                    displayMode: folderDisplayMode,
                    contentViewMode: folderContentViewMode,
                    sortMode: folderSortMode
                ),
                isOpen: isFolderPopoverPresented,
            )
        case .spacer, .flexibleSpacer:
            SpacerTileView()
        case .divider:
            DividerTileView(tileID: tile.id)
        case .trash:
            TrashTileView(isDropTarget: isTrashDropTarget)
        }
    }

    private var tooltipTitle: String? {
        switch tile.content {
        case .app(let app):
            app.displayName
        case .minimizedWindow(let window):
            window.windowTitle
        case .appFolder(let folder):
            folder.displayName
        case .launchpad(let launchpad):
            launchpad.title
        case .startMenu(let menu):
            menu.title
        case .widget(let widget):
            widget.title
        case .smartStack(let stack):
            stack.title
        case .folder(let folder):
            folder.displayName
        case .trash:
            "Trash"
        case .spacer, .flexibleSpacer, .divider:
            nil
        }
    }

    private func updateHoverState(isHovering newValue: Bool) {
        guard expandableWidget != nil else {
            applyHoverState(newValue)
            return
        }

        if newValue {
            applyHoverState(true)
            return
        }

        applyHoverState(false)
    }

    private func applyHoverState(_ isHovering: Bool) {
        self.isHovering = isHovering
        updateTooltipPresentation()
        updateWindowPreviewPresentation(isHovering: isHovering)
    }

    /// Hover-dwell trigger for the per-tile window preview window. Mirrors
    /// the widget expansion contract: present after a delay on hover-in,
    /// requestDismiss on hover-out (with a short grace so the cursor can
    /// transition into the preview window without dropping it). Both `.app`
    /// and `.appFolder` tiles participate, the app-folder case aggregates
    /// windows from every contained app.
    private func updateWindowPreviewPresentation(isHovering: Bool) {
        // Freeze preview state while a context menu is open on this tile ,
        // the menu's mouse handling can drop us out of hover and prematurely
        // dismiss, or restart the dwell once the user moves off. The
        // preview's own hover monitor still keeps it alive if the cursor is
        // over it; we just don't react from the tile side.
        if isContextMenuPresented { return }

        windowPreviewDelayTask?.cancel()
        windowPreviewDelayTask = nil

        let bundleIDs = windowPreviewBundleIdentifiers
        guard !bundleIDs.isEmpty,
              !editMode.isActive,
              !isAppFolderPopoverPresented,
              !isAppFolderListMenuPresented
        else {
            WindowPreviewWindowController.shared.requestDismiss(sourceTileID: tile.id)
            return
        }

        if !isHovering {
            WindowPreviewWindowController.shared.requestDismiss(sourceTileID: tile.id)
            return
        }

        let workspace = WorkspaceService.shared
        let hasAnyWindow = bundleIDs.contains { id in
            !workspace.appWindows(bundleIdentifier: id).isEmpty
        }
        guard hasAnyWindow else {
            WindowPreviewWindowController.shared.requestDismiss(sourceTileID: tile.id)
            return
        }

        let delay = max(0, preferences.windowPreviewHoverDelay)
        windowPreviewDelayTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, self.isHovering else { return }
            WindowPreviewWindowController.shared.present(
                forBundleIdentifiers: bundleIDs,
                sourceTileID: tile.id,
                sourceFrame: globalTileFrame,
                preferredEdge: inwardPopoverEdge
            )
        }
    }

    /// Bundle identifiers whose windows should be merged into the hover
    /// preview for this tile. `.app` returns its single bundle; `.appFolder`
    /// returns every contained app's bundle.
    private var windowPreviewBundleIdentifiers: [String] {
        switch tile.content {
        case .app(let app) where app.displayedWidget == nil:
            return app.bundleIdentifier.isEmpty ? [] : [app.bundleIdentifier]
        case .appFolder(let folder):
            return folder.apps
                .map(\.bundleIdentifier)
                .filter { !$0.isEmpty }
        default:
            return []
        }
    }

    private var expandableWidget: WidgetTile? {
        let candidate: WidgetTile?
        switch tile.content {
        case .widget(let widget):
            candidate = widget
        case .app(let app) where app.displayedWidget != nil:
            candidate = app.displayedWidget
        default:
            candidate = nil
        }
        guard let candidate, candidate.kind.isExpandable else { return nil }
        return candidate
    }

    private var expandableWidgetRenderedSpan: TileSpan {
        switch tile.content {
        case .widget(let widget):
            return renderedWidgetSpan(for: widget.effectiveSpan)
        case .app(let app):
            return renderedWidgetSpan(for: app.displayedWidget?.effectiveSpan ?? .one)
        default:
            return .one
        }
    }

    private func updateWidgetExpansionPresentation(isHovering: Bool, sourceFrame: CGRect) {
        widgetExpansionTask?.cancel()
        widgetExpansionTask = nil

        guard preferences.enablesWidgetHoverPreview,
              preferences.widgetHoverPreviewSpans.contains(expandableWidgetRenderedSpan),
              isHovering,
              let widget = expandableWidget,
              !isContextMenuPresented,
              !editMode.isActive
        else {
            WidgetExpansionWindowController.shared.requestDismiss(sourceTileID: tile.id)
            return
        }

        widgetExpansionTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(max(0, preferences.widgetHoverPreviewDelay)))
            guard !Task.isCancelled else { return }
            guard self.isHovering, !self.isContextMenuPresented, !self.editMode.isActive else { return }
            WidgetExpansionWindowController.shared.present(
                widget: widget,
                sourceTileID: tile.id,
                sourceFrame: sourceFrame,
                cornerRadius: nonAppTileCornerRadius,
                renderedSpan: expandableWidgetRenderedSpan
            )
        }
    }

    private func updateContextMenuPresentation(isPresented: Bool) {
        isContextMenuPresented = isPresented
        updateTooltipPresentation()

        if isPresented {
            // Cancel any in-flight preview dwell and dismiss whatever is
            // already on screen, the context menu takes over input and
            // the preview shouldn't sit underneath it.
            windowPreviewDelayTask?.cancel()
            windowPreviewDelayTask = nil
            WindowPreviewWindowController.shared.dismiss(sourceTileID: tile.id)

            if expandableWidget != nil {
                widgetExpansionTask?.cancel()
                widgetExpansionTask = nil
                WidgetExpansionWindowController.shared.dismiss(sourceTileID: tile.id)
            }
        }
    }

    private static let tooltipShowDelay: Duration = .milliseconds(120)

    private func updateTooltipPresentation() {
        tooltipDelayTask?.cancel()
        tooltipDelayTask = nil

        let shouldShow = isHovering
            && tooltipTitle != nil
            && !isFolderPopoverPresented
            && !isFolderListMenuPresented
            && !isAppFolderPopoverPresented
            && !isAppFolderListMenuPresented
            && !isContextMenuPresented
            && windowPreview.activeSourceTileID != tile.id

        guard shouldShow else {
            isTooltipPresented = false
            return
        }

        guard !isTooltipPresented else { return }

        tooltipDelayTask = Task { @MainActor in
            try? await Task.sleep(for: Self.tooltipShowDelay)
            guard !Task.isCancelled else { return }
            guard isHovering,
                  tooltipTitle != nil,
                  !isFolderPopoverPresented,
                  !isFolderListMenuPresented,
                  !isAppFolderPopoverPresented,
                  !isAppFolderListMenuPresented,
                  !isContextMenuPresented,
                  windowPreview.activeSourceTileID != tile.id
            else { return }
            isTooltipPresented = true
        }
    }

    private var tileContentKindDescription: String {
        switch tile.content {
        case .app: return "app"
        case .minimizedWindow: return "minimizedWindow"
        case .appFolder: return "appFolder"
        case .folder: return "folder"
        case .launchpad: return "launchpad"
        case .startMenu: return "startMenu"
        case .widget: return "widget"
        case .smartStack: return "smartStack"
        case .trash: return "trash"
        case .spacer: return "spacer"
        case .flexibleSpacer: return "flexibleSpacer"
        case .divider: return "divider"
        }
    }

    private func handleTap() {
        Self.logger.info("handleTap tileID=\(tile.id, privacy: .public) contentKind=\(tileContentKindDescription, privacy: .public)")
        // Tap-to-act always supersedes the hover preview.
        windowPreviewDelayTask?.cancel()
        windowPreviewDelayTask = nil
        WindowPreviewWindowController.shared.dismiss(sourceTileID: tile.id)

        // If the Start menu is open, taps on other tiles should dismiss
        // it (the dock-window event monitor stays out of the way so the
        // tile's own logic can run). Skip the tiles that own the toggle:
        // start-menu tile, and Finder when the override is enabled.
        if StartMenuService.shared.isPresented {
            let ownsStartMenuToggle: Bool
            switch tile.content {
            case .startMenu:
                ownsStartMenuToggle = true
            case .app(let app) where app.bundleIdentifier == "com.apple.finder"
                 && preferences.opensStartMenuFromFinderTile
                 && preferences.enablesStartMenuOverlay:
                ownsStartMenuToggle = true
            default:
                ownsStartMenuToggle = false
            }
            if !ownsStartMenuToggle {
                StartMenuService.shared.dismiss()
            }
        }

        switch tile.content {
        case .app(let app):
            isTooltipPresented = false
            // Finder override: when the preference is on, clicking the
            // Finder tile opens the Start menu instead of activating
            // Finder. Gated on the Start menu being enabled so flipping
            // that toggle off keeps the tile behaving normally.
            if app.bundleIdentifier == "com.apple.finder",
               preferences.opensStartMenuFromFinderTile,
               preferences.enablesStartMenuOverlay {
                StartMenuService.shared.toggle()
                return
            }
            WorkspaceService.shared.activateOrOpen(bundleIdentifier: app.bundleIdentifier)
        case .minimizedWindow(let window):
            isTooltipPresented = false
            _ = WorkspaceService.shared.restoreMinimizedWindow(window)
        case .appFolder:
            isTooltipPresented = false

            if appFolderContentViewMode == .inline,
               case .appFolder(let folder) = tile.content {
                isAppFolderPopoverPresented = false
                isAppFolderListMenuPresented = false
                TileStore.shared.toggleInlineAppFolderExpansion(folderID: folder.identifier)
                return
            }

            if appFolderContentViewMode == .list {
                isAppFolderPopoverPresented = false
                guard !isAppFolderListMenuPresented else { return }
                isAppFolderListMenuPresented = true
                return
            }

            if isAppFolderPopoverPresented {
                isAppFolderPopoverPresented = false
                return
            }

            isAppFolderPopoverPresented = true
        case .launchpad:
            isTooltipPresented = false
            guard preferences.enablesLaunchpadOverlay else { return }
            LaunchpadOverlayService.shared.toggle()
        case .startMenu:
            isTooltipPresented = false
            guard preferences.enablesStartMenuOverlay else { return }
            StartMenuService.shared.toggle()
        case .widget(let widget):
            isTooltipPresented = false
            handleWidgetTap(widget)
        case .smartStack:
            isTooltipPresented = false
            return
        case .folder(let folder):
            isTooltipPresented = false

            if folderContentViewMode == .finder {
                isFolderPopoverPresented = false
                Task {
                    _ = await AppleScriptService.shared.openFinderWindow(for: folder.url)
                }
                return
            }

            if folderContentViewMode == .list {
                isFolderPopoverPresented = false
                guard !isFolderListMenuPresented else { return }
                isFolderListMenuPresented = true
                return
            }

            if isFolderPopoverPresented {
                // In fan mode the dismissal is animated by the fan
                // window's own click-away monitor, which has already
                // fired by the time this tap reaches `handleTap`.
                // Flipping the binding here would race that animation
                // — the tile's `isOpen` would go false and reveal
                // the preview stack underneath while the fan items
                // are still sliding back to the tile. Bail out and
                // let the fan's `tearDown` flip the binding when the
                // close animation finishes.
                if folderContentViewMode == .fan {
                    return
                }

                isFolderPopoverPresented = false
                return
            }

            let now = Date.timeIntervalSinceReferenceDate
            guard now - lastFolderPopoverDismissedAt > Self.folderPopoverRetapGuardInterval else {
                return
            }

            folderSnapshot = FolderAccessService.shared.snapshot(of: folder.url)
            isFolderPopoverPresented = true
        case .trash:
            isTooltipPresented = false
            Task {
                _ = await AppleScriptService.shared.openTrash()
            }
        case .spacer, .flexibleSpacer, .divider:
            return
        }
    }

    /// Children for the "View Content as" submenu on a folder tile.
    /// Always shows Grid and List; only shows Fan when the dock is at
    /// the bottom edge, since Fan rendering is hard-coded to sweep
    /// upward from the tile and only works visually for `.bottom`.
    private func viewContentSubmenuChildren(folder: FolderTile) -> [ContextAction] {
        var children: [ContextAction] = [
            .action(L("Grid"), isOn: folderContentViewMode == .grid) {
                TileStore.shared.setFolderContentViewMode(tileID: tile.id, folderURL: folder.url, mode: .grid)
            },
            .action(L("List"), isOn: folderContentViewMode == .list) {
                TileStore.shared.setFolderContentViewMode(tileID: tile.id, folderURL: folder.url, mode: .list)
            }
        ]

        if position == .bottom {
            children.append(
                .action(L("Fan"), isOn: folderContentViewMode == .fan) {
                    TileStore.shared.setFolderContentViewMode(tileID: tile.id, folderURL: folder.url, mode: .fan)
                }
            )
        }

        children.append(.divider)
        children.append(
            .action(L("Finder Window"), isOn: folderContentViewMode == .finder) {
                TileStore.shared.setFolderContentViewMode(tileID: tile.id, folderURL: folder.url, mode: .finder)
            }
        )

        return children
    }

    private func appFolderContextActions(for folder: AppFolderTile) -> [ContextAction] {
        var actions = customTileActions

        if !folder.apps.isEmpty {
            if !actions.isEmpty {
                actions.append(.divider)
            }
            actions.append(.action(L("Open All")) {
                for app in folder.apps {
                    WorkspaceService.shared.activateOrOpen(bundleIdentifier: app.bundleIdentifier)
                }
            })
        }

        if let windowsSubmenu = appFolderWindowsSubmenu(for: folder) {
            if !actions.isEmpty {
                actions.append(.divider)
            }
            actions.append(windowsSubmenu)
        }

        let appActions = folder.apps.map { app in
            ContextAction.submenu(app.displayName, children: [
                .action(L("Open")) {
                    WorkspaceService.shared.activateOrOpen(bundleIdentifier: app.bundleIdentifier)
                },
                .action(L("Remove from Folder")) {
                    TileStore.shared.removeAppFromFolder(tileID: tile.id, bundleIdentifier: app.bundleIdentifier)
                }
            ])
        }

        if !appActions.isEmpty {
            if !actions.isEmpty {
                actions.append(.divider)
            }
            actions.append(.submenu(L("Apps"), children: appActions))
        }

        return actions
    }

    /// "Windows" submenu for the folder tile: lists every visible (non-
    /// minimized) window across the folder's apps in WindowRegistry MRU
    /// order, each focusable, plus a Tile sub-section for arranging the top
    /// two (or four) windows side-by-side / stacked / in quarters. Returns
    /// nil when there are no visible windows so the submenu doesn't appear.
    private func appFolderWindowsSubmenu(for folder: AppFolderTile) -> ContextAction? {
        let bundleIDs = Set(folder.apps.map(\.bundleIdentifier))
        guard !bundleIDs.isEmpty else { return nil }

        let windows = WindowRegistry.shared.windows.filter { window in
            bundleIDs.contains(window.bundleIdentifier) && !window.isMinimized
        }
        guard !windows.isEmpty else { return nil }

        var children: [ContextAction] = windows.map { window in
            .action(appWindowMenuTitle(for: window)) {
                _ = WorkspaceService.shared.focus(window: window)
            }
        }

        if windows.count >= 2 {
            let workspace = WorkspaceService.shared
            children.append(.divider)
            children.append(contentsOf: [
                .action(
                    "Left and Right",
                    image: contextMenuSymbol("rectangle.lefthalf.filled")
                ) { _ = workspace.tile(windows: windows, layout: .leftRight) },
                .action(
                    "Right and Left",
                    image: contextMenuSymbol("rectangle.righthalf.filled")
                ) { _ = workspace.tile(windows: windows, layout: .rightLeft) },
                .action(
                    "Top and Bottom",
                    image: contextMenuSymbol("rectangle.tophalf.filled")
                ) { _ = workspace.tile(windows: windows, layout: .topBottom) },
                .action(
                    "Bottom and Top",
                    image: contextMenuSymbol("rectangle.bottomhalf.filled")
                ) { _ = workspace.tile(windows: windows, layout: .bottomTop) },
            ])
            if windows.count >= 3 {
                children.append(
                    .action(
                        "Quarters",
                        image: contextMenuSymbol("rectangle.split.2x2")
                    ) { _ = workspace.tile(windows: windows, layout: .quarters) }
                )
            }
        }

        return .submenu(L("Windows"), children: children)
    }

    private func appContextActions(
        for app: AppTile,
        modifierFlags: NSEvent.ModifierFlags,
        baseActions: [ContextAction]? = nil
    ) -> [ContextAction] {
        guard !app.bundleIdentifier.isEmpty else {
            return []
        }

        let workspace = WorkspaceService.shared
        let windows = workspace.appWindows(bundleIdentifier: app.bundleIdentifier)
        let actions = if let baseActions {
            injectingAppOptions(into: baseActions, for: app)
        } else {
            fallbackAppContextActions(for: app, modifierFlags: modifierFlags)
        }
        let withWindows = injectingAppWindowActions(windows, into: actions)
        let withFinder = injectingFinderHomeNavigation(into: withWindows, for: app)
        return injectingRemoveFromFolder(into: withFinder, for: app)
    }

    /// Tile id format for inline / grouped-opened children of an app folder:
    /// `folder-running:<folderID>:<bundleIdentifier>`. When the tile under
    /// the cursor matches this shape, surface a "Remove from Folder" action
    /// so the user has a non-drag path to detach the app from its folder.
    private func injectingRemoveFromFolder(
        into actions: [ContextAction],
        for app: AppTile
    ) -> [ContextAction] {
        let prefix = "folder-running:"
        let suffix = ":\(app.bundleIdentifier)"
        guard tile.id.hasPrefix(prefix),
              tile.id.hasSuffix(suffix),
              tile.id.count > prefix.count + suffix.count else {
            return actions
        }
        // Inline-child tile ids embed the folder's raw identifier; the
        // store looks folders up by their pinned-tile id ("pinned:<id>"),
        // so re-prefix before calling removeAppFromFolder.
        let rawFolderID = String(tile.id.dropFirst(prefix.count).dropLast(suffix.count))
        let folderTileID = "pinned:\(rawFolderID)"
        let bundleIdentifier = app.bundleIdentifier

        var result = actions
        if !result.isEmpty, result.last?.kind != .divider {
            result.append(.divider)
        }
        result.append(.action(
            L("Remove from Folder"),
            image: NSImage(systemSymbolName: "folder.badge.minus", accessibilityDescription: nil)
        ) {
            TileStore.shared.removeAppFromFolder(
                tileID: folderTileID,
                bundleIdentifier: bundleIdentifier
            )
        })
        return result
    }

    private func injectingFinderHomeNavigation(
        into actions: [ContextAction],
        for app: AppTile
    ) -> [ContextAction] {
        guard app.bundleIdentifier == Self.finderBundleIdentifier else {
            return actions
        }

        let homeURL = FileManager.default.homeDirectoryForCurrentUser
        let homeName = (try? homeURL.resourceValues(forKeys: [.localizedNameKey]).localizedName)
            ?? homeURL.lastPathComponent
        let homeIcon = IconCacheService.shared.icon(forFileURL: homeURL)

        let homeSubmenu = ContextAction.lazySubmenu(homeName, image: homeIcon) {
            folderNavigationContextActions(for: homeURL)
        }

        // Touch the singleton so its Spotlight query is running by the
        // time the user opens the menu. First-ever right-click may still
        // produce an empty list until the initial gather finishes.
        _ = RecentFilesService.shared
        let recentEntries = recentFilesContextActions()

        var result: [ContextAction] = [homeSubmenu]
        if !recentEntries.isEmpty {
            result.append(.divider)
            result.append(contentsOf: recentEntries)
        }
        if let first = actions.first, first.kind != .divider {
            result.append(.divider)
        }
        result.append(contentsOf: actions)
        return result
    }

    private func injectingAppOptions(into actions: [ContextAction], for app: AppTile) -> [ContextAction] {
        var customOptions: [ContextAction] = []

        if let showAsWidgetAction = showAsWidgetAction(for: app) {
            customOptions.append(showAsWidgetAction)
        }

        if let hideInDockAction = hideInDockAction(for: app) {
            if !customOptions.isEmpty {
                customOptions.append(.divider)
            }
            customOptions.append(hideInDockAction)
        }

        guard !customOptions.isEmpty else {
            return actions
        }

        var result = actions
        if let optionsIndex = result.firstIndex(where: {
            $0.kind == .submenu && $0.title == "Options"
        }) {
            var children = result[optionsIndex].children
            if !children.isEmpty, children.last?.kind != .divider {
                children.append(.divider)
            }
            children.append(contentsOf: customOptions)
            result[optionsIndex] = .submenu(L("Options"), children: children)
            return result
        }

        if !result.isEmpty, result.last?.kind != .divider {
            result.append(.divider)
        }
        result.append(.submenu(L("Options"), children: customOptions))
        return result
    }

    private func fallbackAppContextActions(
        for app: AppTile,
        modifierFlags: NSEvent.ModifierFlags
    ) -> [ContextAction] {
        let workspace = WorkspaceService.shared
        let isRunning = workspace.isRunning(bundleIdentifier: app.bundleIdentifier)
        let isPinned = tile.id.hasPrefix("pinned:")
        let canTogglePinned = app.bundleIdentifier != Self.finderBundleIdentifier
        let useForceQuit = modifierFlags.contains(.option)
        var actions: [ContextAction] = [
            .action(L("Open")) {
                workspace.activateOrOpen(bundleIdentifier: app.bundleIdentifier)
            }
        ]

        if isRunning {
            actions.append(.action(L("Show All Windows")) {
                workspace.showAllWindows(bundleIdentifier: app.bundleIdentifier)
            })
        }

        actions.append(.divider)
        actions.append(.submenu(L("Options"), children: appOptionsActions(for: app, isPinned: isPinned, canTogglePinned: canTogglePinned)))

        if isPinnedTile || isTrailingTile {
            actions.append(.divider)
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        if isRunning && app.bundleIdentifier != Self.finderBundleIdentifier {
            actions.append(.divider)
            actions.append(.action(L("Hide")) {
                workspace.hide(bundleIdentifier: app.bundleIdentifier)
            })
            actions.append(.action(
                useForceQuit ? "Force Quit" : "Quit",
                isDestructive: useForceQuit
            ) {
                workspace.quit(bundleIdentifier: app.bundleIdentifier, force: useForceQuit)
            })
        }

        return actions
    }


    private func minimizedWindowContextActions(
        for window: AppWindow,
        modifierFlags _: NSEvent.ModifierFlags
    ) -> [ContextAction] {
        let workspace = WorkspaceService.shared
        return [
            .action(L("Restore Window")) {
                _ = workspace.restoreMinimizedWindow(window)
            },
            .action(L("Close Window")) {
                _ = workspace.closeMinimizedWindow(window)
            }
        ]
    }

    private func appOptionsActions(
        for app: AppTile,
        isPinned: Bool,
        canTogglePinned: Bool
    ) -> [ContextAction] {
        var actions: [ContextAction] = []

        if canTogglePinned {
            actions.append(.action(L("Keep in Dock"), isOn: isPinned) {
                _ = TileStore.shared.setPinnedApp(
                    bundleIdentifier: app.bundleIdentifier,
                    pinned: !isPinned
                )
            })
        }

        if let showAsWidgetAction = showAsWidgetAction(for: app) {
            actions.append(showAsWidgetAction)
        }

        if let hideInDockAction = hideInDockAction(for: app) {
            actions.append(hideInDockAction)
        }

        actions.append(.action(L("Show in Finder")) {
            WorkspaceService.shared.revealApplicationInFinder(bundleIdentifier: app.bundleIdentifier)
        })

        return actions
    }

    private func hideInDockAction(for app: AppTile) -> ContextAction? {
        guard app.bundleIdentifier != Self.finderBundleIdentifier,
              !preferences.isAppHiddenInDock(bundleIdentifier: app.bundleIdentifier) else {
            return nil
        }

        return .action(L("Hide in Dock")) {
            preferences.setAppHiddenInDock(bundleIdentifier: app.bundleIdentifier, isHidden: true)
        }
    }

    private func showAsWidgetAction(for app: AppTile) -> ContextAction? {
        guard !TileStore.shared.isAppInFolder(bundleIdentifier: app.bundleIdentifier) else {
            return nil
        }

        let candidates = TileStore.shared.appWidgetCandidates(bundleIdentifier: app.bundleIdentifier)
        let configuredDisplay = TileStore.shared.appWidgetDisplay(bundleIdentifier: app.bundleIdentifier)
        let currentKind = configuredDisplay?.kind

        guard !candidates.isEmpty || currentKind != nil else {
            return nil
        }

        var actions: [ContextAction] = [
            .action(L("App Icon"), isOn: currentKind == nil) {
                TileStore.shared.removeAppWidgetDisplay(bundleIdentifier: app.bundleIdentifier)
            }
        ]

        if !candidates.isEmpty {
            actions.append(.divider)
            actions.append(contentsOf: candidates.map { widget in
                .action(widget.title, isOn: currentKind == widget.kind) {
                    TileStore.shared.setAppWidgetDisplay(
                        bundleIdentifier: app.bundleIdentifier,
                        kind: widget.kind
                    )
                }
            })
        }

        if let configuredDisplay {
            let availableSpans = availableAppWidgetSpans(for: configuredDisplay.kind)
            if availableSpans.count > 1 {
                actions.append(.divider)
                actions.append(.submenu(L("Span"), children: availableSpans.map { span in
                    .action(spanTitle(for: span), isOn: configuredDisplay.span == span) {
                        TileStore.shared.setAppWidgetDisplaySpan(
                            bundleIdentifier: app.bundleIdentifier,
                            span: span
                        )
                    }
                }))
            }
        }

        return .submenu(L("Show as Widget"), children: actions)
    }

    private func widgetContextActions(for widget: WidgetTile) -> [ContextAction] {
        switch widget.kind {
        case .calendar:
            var actions: [ContextAction] = []

            if let quickJoinURL = CalendarService.shared.nextEvent?.quickJoinURL {
                actions.append(.action(L("Quick Join")) {
                    NSWorkspace.shared.open(quickJoinURL)
                })
            }

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                appendDividerIfNeeded(to: &actions)
                actions.append(spanMenuAction)
            }

            appendDividerIfNeeded(to: &actions)
            actions.append(.action(L("Refresh Calendar")) {
                CalendarService.shared.refresh(force: true)
            })
            actions.append(.divider)
            actions.append(.action(L("Open Calendar")) {
                WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.calendar)
            })
            if let settingsAction = widgetSettingsAction(for: widget) {
                actions.append(.divider)
                actions.append(settingsAction)
            }
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .calendarDate:
            return [
                .action(L("Open Calendar")) {
                    WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.calendar)
                },
                .divider,
                widgetRemovalAction(for: widget)
            ]
        case .reminders:
            var actions: [ContextAction] = []

            let completionActions = RemindersService.shared.snapshot?.completionCandidates.map { item in
                ContextAction.action(reminderCompletionTitle(for: item, now: Date())) {
                    Task {
                        _ = await RemindersService.shared.completeReminder(identifier: item.identifier)
                    }
                }
            } ?? []

            if !completionActions.isEmpty {
                actions.append(.submenu(L("Complete"), children: completionActions))
            }

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                appendDividerIfNeeded(to: &actions)
                actions.append(spanMenuAction)
            }

            appendDividerIfNeeded(to: &actions)
            actions.append(.action(L("Refresh Reminders")) {
                RemindersService.shared.refresh(force: true)
            })
            actions.append(.divider)
            actions.append(.action(L("Open Reminders")) {
                WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.reminders)
            })
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .batteries:
            var actions: [ContextAction] = [
                .action(L("Refresh Batteries")) {
                    BatteriesService.shared.refresh(force: true)
                }
            ]

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(.divider)
                actions.append(spanMenuAction)
            }

            actions.append(.divider)
            actions.append(.action(L("Open Battery Settings")) {
                BatteriesService.shared.openInBatterySettings()
            })
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .systemStatus:
            var actions: [ContextAction] = [
                .action(L("Refresh Status")) {
                    SystemStatusService.shared.refresh(force: true)
                }
            ]

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(.divider)
                actions.append(spanMenuAction)
            }

            actions.append(.divider)
            actions.append(.action(L("Open Activity Monitor")) {
                SystemStatusService.shared.openInActivityMonitor()
            })
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .nowPlaying:
            var actions: [ContextAction] = []

            if let bundleIdentifier = mediaPlayback.resolvedBundleIdentifier(for: widget.ownerBundleIdentifier) {
                actions.append(.action(L("Open App")) {
                    WorkspaceService.shared.activateOrOpen(bundleIdentifier: bundleIdentifier)
                })
                actions.append(.divider)
            }

            actions.append(contentsOf: [
                .action(L("Play/Pause")) {
                    Task {
                        await mediaPlayback.togglePlayPause(for: widget.ownerBundleIdentifier)
                    }
                },
                .action(L("Previous Track")) {
                    Task {
                        await mediaPlayback.skipToPrevious(for: widget.ownerBundleIdentifier)
                    }
                },
                .action(L("Next Track")) {
                    Task {
                        await mediaPlayback.skipToNext(for: widget.ownerBundleIdentifier)
                    }
                },
            ])

            if let playbackState = mediaPlayback.state(for: widget.ownerBundleIdentifier), playbackState.supportsFavorite {
                actions.append(.action(playbackState.isFavorite ? "Unfavorite" : "Favorite") {
                    Task {
                        await mediaPlayback.setFavorite(!playbackState.isFavorite, for: widget.ownerBundleIdentifier)
                    }
                })
            }

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(.divider)
                actions.append(spanMenuAction)
            }

            if let settingsAction = widgetSettingsAction(for: widget) {
                actions.append(.divider)
                actions.append(settingsAction)
            }
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget, fallbackTitle: "Remove Stack"))
            return actions
        case .weather:
            var actions: [ContextAction] = [
                .action(L("Refresh Weather")) {
                    WeatherService.shared.refresh(force: true)
                }
            ]

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(.divider)
                actions.append(spanMenuAction)
            }

            actions.append(.divider)
            actions.append(.action(L("Open Weather")) {
                WeatherService.shared.openInWeatherApp()
            })
            if let settingsAction = widgetSettingsAction(for: widget) {
                actions.append(.divider)
                actions.append(settingsAction)
            }
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .search:
            var actions: [ContextAction] = []
            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(spanMenuAction)
                actions.append(.divider)
            }
            actions.append(.action(L("Open Google")) {
                if let url = URL(string: "https://www.google.com") {
                    NSWorkspace.shared.open(url)
                }
            })
            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .photoFrame:
            var actions: [ContextAction] = [
                .action(L("Choose Photos…")) {
                    PhotoFrameService.shared.choosePhotos()
                }
            ]

            if PhotoFrameService.shared.hasPhotos {
                if PhotoFrameService.shared.photoCount > 1 {
                    actions.append(.action(L("Next Photo")) {
                        PhotoFrameService.shared.advance()
                    })
                }
                actions.append(.action(L("Clear Photos")) {
                    PhotoFrameService.shared.clearPhotos()
                })
            }

            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(.divider)
                actions.append(spanMenuAction)
            }

            actions.append(.divider)
            actions.append(widgetRemovalAction(for: widget))
            return actions
        case .external,
             .stashClock, .stashPomodoro, .stashFileShelf, .stashClipboard, .stashQuickNote,
             .stashScreenshot, .stashColorPicker, .stashUnitConverter, .stashBookmarks:
            var actions: [ContextAction] = []
            if let spanMenuAction = widgetSpanMenuAction(for: widget) {
                actions.append(spanMenuAction)
                actions.append(.divider)
            }
            if let settingsAction = widgetSettingsAction(for: widget) {
                actions.append(settingsAction)
                actions.append(.divider)
            }
            actions.append(widgetRemovalAction(for: widget))
            return actions
        }
    }

    /// Only pinned/trailing widgets carry per-instance identity, so only they get settings.
    private func widgetSettingsAction(for widget: WidgetTile) -> ContextAction? {
        guard isPinnedTile || isTrailingTile else {
            return nil
        }
        guard widget.kind.hasConfigurableSettings else {
            return nil
        }

        return .action(L("Widget Settings…")) {
            WidgetSettingsPanelController.shared.present(
                widget: widget,
                tileID: tile.id,
                sourceFrame: globalTileFrame
            )
        }
    }

    private func widgetSpanMenuAction(for widget: WidgetTile) -> ContextAction? {
        guard isPinnedTile || isTrailingTile else {
            return nil
        }

        let availableSpans = availableWidgetSpans(for: widget)
        guard availableSpans.count > 1 else {
            return nil
        }

        return .submenu(L("Span"), children: availableSpans.map { span in
            ContextAction.action(spanTitle(for: span), isOn: widget.span == span) {
                applyWidgetSpan(span)
            }
        })
    }

    private func availableWidgetSpans(for widget: WidgetTile) -> [TileSpan] {
        if position.isVertical {
            return [.one]
        }

        return widget.kind.supportedSpans.filter { $0 != .four }
    }

    private func availableAppWidgetSpans(for kind: WidgetKind) -> [TileSpan] {
        if position.isVertical {
            return [.one]
        }

        return kind.supportedSpans.filter { $0 != .four }
    }

    private func applyWidgetSpan(_ span: TileSpan) {
        if isPinnedTile {
            TileStore.shared.setPinnedWidgetSpan(tileID: tile.id, span: span)
        } else if isTrailingTile {
            TileStore.shared.setTrailingWidgetSpan(tileID: tile.id, span: span)
        }
    }

    private func widgetRemovalAction(for widget: WidgetTile, fallbackTitle: String = "Remove Widget") -> ContextAction {
        if isPinnedTile || isTrailingTile {
            return .action(L("Remove from Dock")) {
                removeTile()
            }
        }

        return .action(fallbackTitle) {
            TileStore.shared.removeWidget(
                kind: widget.kind,
                ownerBundleIdentifier: widget.ownerBundleIdentifier
            )
        }
    }

    private func appendDividerIfNeeded(to actions: inout [ContextAction]) {
        guard !actions.isEmpty, actions.last?.kind != .divider else {
            return
        }

        actions.append(.divider)
    }

    private func reminderCompletionTitle(for item: ReminderItemSnapshot, now: Date) -> String {
        let detail = reminderCompletionDetail(for: item, now: now)
        return detail.isEmpty ? item.title : "\(item.title) - \(detail)"
    }

    private func reminderCompletionDetail(for item: ReminderItemSnapshot, now: Date) -> String {
        switch item.timingCategory(relativeTo: now) {
        case .overdue:
            return "overdue"
        case .today:
            return "today"
        case .upcoming:
            return "upcoming"
        case .unscheduled:
            return item.listTitle
        }
    }

    private func smartStackContextActions(for stack: SmartStackTile) -> [ContextAction] {
        var actions: [ContextAction] = []
        let widgetVisibilityActions = TileStore.shared.smartStackWidgetCandidates(tileID: tile.id).map { widget in
            ContextAction.action(
                widget.title,
                isOn: TileStore.shared.isSmartStackWidgetVisible(
                    tileID: tile.id,
                    ownerBundleIdentifier: widget.ownerBundleIdentifier
                )
            ) {
                let isVisible = TileStore.shared.isSmartStackWidgetVisible(
                    tileID: tile.id,
                    ownerBundleIdentifier: widget.ownerBundleIdentifier
                )
                TileStore.shared.setSmartStackWidgetVisibility(
                    tileID: tile.id,
                    ownerBundleIdentifier: widget.ownerBundleIdentifier,
                    isVisible: !isVisible
                )
            }
        }

        if !widgetVisibilityActions.isEmpty {
            actions.append(.submenu(L("Widgets"), children: widgetVisibilityActions))
        }

        if isPinnedTile || isTrailingTile {
            if !actions.isEmpty {
                actions.append(.divider)
            }
            actions.append(.action(L("Edit Dock...")) {
                DockEditModeService.shared.enter()
            })
            actions.append(.action(L("Remove from Dock")) {
                removeTile()
            })
        }

        return actions
    }
    private func handleWidgetTap(_ widget: WidgetTile) {
        switch widget.kind {
        case .calendar:
            let status = CalendarService.shared.permissionStatus
            if status == .granted {
                WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.calendar)
            } else {
                requestOrOpenSettings(for: .calendar, status: status)
            }
        case .calendarDate:
            WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.calendar)
        case .reminders:
            let status = RemindersService.shared.permissionStatus
            if status == .granted {
                WorkspaceService.shared.activateOrOpen(bundleIdentifier: WidgetOwnerBundleIdentifiers.reminders)
            } else {
                requestOrOpenSettings(for: .reminders, status: status)
            }
        case .batteries:
            BatteriesService.shared.openInBatterySettings()
        case .systemStatus:
            SystemStatusService.shared.openInActivityMonitor()
        case .nowPlaying:
            Task {
                await mediaPlayback.togglePlayPause(for: widget.ownerBundleIdentifier)
            }
        case .weather:
            WeatherService.shared.openInWeatherApp()
        case .search:
            // 2x / 3x widgets render an inline text field, clicks there
            // should focus the field, not open Google. Only the 1x form
            // (no text input fits) acts as a one-click Google launcher.
            if widget.effectiveSpan == .one,
               let url = URL(string: "https://www.google.com") {
                NSWorkspace.shared.open(url)
            }
        case .photoFrame:
            // Empty frame: tapping is the primary way to add photos (the
            // tile shows an "add photos" CTA). Populated: tap advances the
            // slideshow so the frame is interactive.
            if PhotoFrameService.shared.hasPhotos {
                PhotoFrameService.shared.advance()
            } else {
                PhotoFrameService.shared.choosePhotos()
            }
        case .external,
             .stashClock, .stashPomodoro, .stashFileShelf, .stashClipboard, .stashQuickNote,
             .stashScreenshot, .stashColorPicker, .stashUnitConverter, .stashBookmarks:
            break
        }
    }

    private func requestOrOpenSettings(for permission: Permission, status: PermissionStatus) {
        NSApp.activate(ignoringOtherApps: true)
        if status == .denied {
            PermissionsService.shared.openSystemSettings(for: permission)
        } else {
            Task {
                _ = await PermissionsService.shared.requestPermission(for: permission)
            }
        }
    }

    private func spanTitle(for span: TileSpan) -> String {
        switch span {
        case .one:
            "1 Tile"
        case .two:
            "2 Tiles"
        case .three:
            "3 Tiles"
        case .four:
            "4 Tiles"
        }
    }

}

