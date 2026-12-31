import AppKit
import Foundation

extension TileStore {
    func displayedAppWidget(for bundleIdentifier: String) -> WidgetTile? {
        guard let display = appWidgetDisplay(bundleIdentifier: bundleIdentifier),
              !isAppInFolder(bundleIdentifier: bundleIdentifier),
              isAppWidgetDisplayActive(display) else {
            return nil
        }

        return Self.makeWidgetTile(
            kind: display.kind,
            ownerBundleIdentifier: bundleIdentifier,
            span: display.span
        )
    }

    func isAppWidgetDisplayActive(_ display: AppWidgetDisplay) -> Bool {
        switch display.kind {
        case .nowPlaying:
            mediaPlayback.state(for: display.bundleIdentifier)?.hasContent == true
        case .calendar, .calendarDate, .reminders, .batteries, .systemStatus, .weather, .search, .photoFrame,
             .stashClock, .stashPomodoro, .stashFileShelf, .stashClipboard, .stashQuickNote,
             .stashScreenshot, .stashColorPicker, .stashUnitConverter, .stashBookmarks:
            true
        case .external:
            true
        }
    }

    func defaultAppWidgetSpan(kind: WidgetKind, ownerBundleIdentifier: String) -> TileSpan {
        WidgetCatalog.staticRegistrations.first {
            $0.kind == kind && $0.ownerBundleIdentifier == ownerBundleIdentifier
        }?.defaultSpan ?? .three
    }

    func allSmartStackWidgets() -> [WidgetTile] {
        let staticWidgets = WidgetCatalog.smartStackRegistrations.map {
            $0.makeTile()
        }

        let nowPlayingWidgets = mediaPlayback.statesByBundleIdentifier.values
            .filter(\.hasContent)
            .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
            .map { state in
                Self.makeWidgetTile(
                    kind: .nowPlaying,
                    ownerBundleIdentifier: state.bundleIdentifier,
                    span: .three
                )
            }

        return staticWidgets + nowPlayingWidgets
    }

    func visibleSmartStackWidgets(hiddenOwnerBundleIdentifiers: [String]) -> [WidgetTile] {
        let hiddenOwnerBundleIdentifierSet = Set(hiddenOwnerBundleIdentifiers)
        return allSmartStackWidgets().filter { !hiddenOwnerBundleIdentifierSet.contains($0.ownerBundleIdentifier) }
    }

    static func makeSmartStackTile(identifier: String, widgets: [WidgetTile]) -> SmartStackTile {
        SmartStackTile(
            identifier: identifier,
            title: "Smart Stack",
            widgets: widgets,
            span: .three
        )
    }

    /// Preserves rightmost-unpinned-app position across exits. Rules:
    ///   - Still-running apps keep their display slot.
    ///   - Newly-launched apps append to the end.
    ///   - A non-rightmost exit drops the tile (shifts remaining left).
    ///   - A rightmost exit holds the slot as a ghost until something newer
    ///     launches to take its place (or the ghost's bundle gets pinned).
    func resolveDisplayedRunning(
        currentUnpinned: [RunningApp],
        pinnedBundleIDs: Set<String>
    ) -> [RunningApp] {
        let hiddenBundleIDs = Set(preferences.hiddenAppBundleIdentifiers)
        let currentMap = Dictionary(
            currentUnpinned.map { ($0.bundleIdentifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let lastIndex = displayedRunning.count - 1

        var survived: [RunningApp] = []
        var pendingGhost: RunningApp?

        for (index, existing) in displayedRunning.enumerated() {
            if pinnedBundleIDs.contains(existing.bundleIdentifier)
                || hiddenBundleIDs.contains(existing.bundleIdentifier) {
                continue
            }
            if let live = currentMap[existing.bundleIdentifier] {
                survived.append(live)
            } else if index == lastIndex {
                pendingGhost = existing
            }
        }

        let existingIDs = Set(displayedRunning.map(\.bundleIdentifier))
        for app in currentUnpinned
        where !existingIDs.contains(app.bundleIdentifier)
            && !hiddenBundleIDs.contains(app.bundleIdentifier) {
            survived.append(app)
        }

        if let ghost = pendingGhost,
           !hiddenBundleIDs.contains(ghost.bundleIdentifier) {
            let ghostLaunch = ghost.launchDate ?? .distantPast
            let hasNewer = survived.contains { app in
                (app.launchDate ?? .distantPast) > ghostLaunch
            }
            if !hasNewer {
                survived.append(ghost)
            }
        }

        return survived
    }

    static func bundleIdentifiers(in tiles: [Tile]) -> Set<String> {
        var ids: Set<String> = []
        for tile in tiles {
            if case .app(let app) = tile.content, !app.bundleIdentifier.isEmpty {
                ids.insert(app.bundleIdentifier)
            } else if case .appFolder(let folder) = tile.content {
                ids.formUnion(folder.bundleIdentifiers)
            }
        }
        return ids
    }

    static func isFinder(_ tile: Tile) -> Bool {
        if case .app(let app) = tile.content {
            return app.bundleIdentifier == finderBundleID
        }
        return false
    }

    static func finderTile() -> Tile {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: finderBundleID)
        let name = url.map { FileManager.default.displayName(atPath: $0.path) } ?? "Finder"
        return Tile(
            id: "pinned:\(finderBundleID)",
            content: .app(AppTile(
                bundleIdentifier: finderBundleID,
                displayName: name
            ))
        )
    }

    nonisolated static func tile(for minimizedWindow: AppWindow) -> Tile {
        Tile(id: "minimized-window:\(minimizedWindow.windowIdentifier)", content: .minimizedWindow(minimizedWindow))
    }

    nonisolated static func pinnedItem(from tile: Tile) -> PinnedTileItem? {
        switch tile.content {
        case .app(let app):
            guard !app.bundleIdentifier.isEmpty else {
                return nil
            }
            return .app(bundleIdentifier: app.bundleIdentifier)
        case .appFolder(let folder):
            guard folder.bundleIdentifiers.count >= 2 else {
                return nil
            }
            return .appFolder(
                id: folder.identifier,
                displayName: folder.displayName,
                bundleIdentifiers: folder.bundleIdentifiers,
                displayMode: folder.displayMode,
                contentViewMode: folder.contentViewMode
            )
        case .launchpad(let launchpad):
            return .launchpad(id: launchpad.identifier)
        case .startMenu(let menu):
            return .startMenu(id: menu.identifier)
        case .widget, .smartStack:
            return nil
        case .spacer:
            return PinnedTileItem(
                id: tile.id,
                kind: .spacer,
                bundleIdentifier: nil,
                folderDisplayName: nil,
                folderBundleIdentifiers: [],
                appFolderDisplayMode: nil,
                folderContentViewMode: nil,
                widgetKind: nil,
                widgetOwnerBundleIdentifier: nil,
                widgetSpan: nil,
                hiddenWidgetOwnerBundleIdentifiers: []
            )
        case .flexibleSpacer:
            return PinnedTileItem(
                id: tile.id,
                kind: .flexibleSpacer,
                bundleIdentifier: nil,
                folderDisplayName: nil,
                folderBundleIdentifiers: [],
                appFolderDisplayMode: nil,
                folderContentViewMode: nil,
                widgetKind: nil,
                widgetOwnerBundleIdentifier: nil,
                widgetSpan: nil,
                hiddenWidgetOwnerBundleIdentifiers: []
            )
        case .divider:
            return PinnedTileItem(
                id: tile.id,
                kind: .divider,
                bundleIdentifier: nil,
                folderDisplayName: nil,
                folderBundleIdentifiers: [],
                appFolderDisplayMode: nil,
                folderContentViewMode: nil,
                widgetKind: nil,
                widgetOwnerBundleIdentifier: nil,
                widgetSpan: nil,
                hiddenWidgetOwnerBundleIdentifiers: []
            )
        case .folder, .trash, .minimizedWindow:
            return nil
        }
    }

    static func pinnedTileID(for item: PinnedTileItem) -> String {
        "pinned:\(item.id)"
    }

    static func trailingTileID(for item: TrailingTileItem) -> String {
        "trailing:\(item.id)"
    }

    static func matchesImportedPinnedItem(_ existing: PinnedTileItem, _ imported: PinnedTileItem) -> Bool {
        guard existing.kind == imported.kind else {
            return false
        }

        switch imported.kind {
        case .app:
            return existing.bundleIdentifier == imported.bundleIdentifier
        case .launchpad, .startMenu:
            return existing.id == imported.id
        case .spacer, .flexibleSpacer, .divider:
            return existing.id == imported.id
        case .appFolder:
            return existing.id == imported.id
        case .widget, .smartStack:
            return false
        }
    }

    func launchpadApps() -> [AppTile] {
        Self.installedApplications().map { app in
            AppTile(bundleIdentifier: app.bundleIdentifier, displayName: app.displayName)
        }
    }

    nonisolated static func trailingItem(from tile: Tile) -> TrailingTileItem? {
        switch tile.content {
        case .folder(let folder):
            return .folder(
                sourceTileID: tile.id,
                displayMode: folder.displayMode,
                contentViewMode: folder.contentViewMode
            )
        case .trash:
            return .trash()
        case .launchpad, .startMenu, .widget, .smartStack, .app, .appFolder, .spacer, .flexibleSpacer, .divider, .minimizedWindow:
            return nil
        }
    }

    func normalizeAppFolderDisplayName(_ value: String) -> String {
        let normalized = value
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? "Folder" : normalized
    }


    // MARK: - Parsing plist entries

    static func parse(entry: [String: Any], fallbackID: String) -> Tile? {
        let tileType = entry["tile-type"] as? String
        let tileData = entry["tile-data"] as? [String: Any] ?? [:]
        let guid = (entry["GUID"] as? NSNumber)?.stringValue ?? fallbackID

        switch tileType {
        case "file-tile":
            return parseAppTile(id: guid, data: tileData)
        case "directory-tile":
            return parseFolderTile(id: guid, data: tileData)
        case "spacer-tile", "small-spacer-tile":
            return Tile(id: guid, content: .spacer)
        default:
            return nil
        }
    }

    static func parseAppTile(id: String, data: [String: Any]) -> Tile? {
        let label = (data["file-label"] as? String) ?? "Unknown"
        let fileData = data["file-data"] as? [String: Any]
        let urlString = fileData?["_CFURLString"] as? String
        let url = urlString.flatMap { URL(string: $0) }
        let bundleIdentifier = (data["bundle-identifier"] as? String)
            ?? inferBundleIdentifier(from: url)
            ?? ""
        return Tile(id: id, content: .app(AppTile(
            bundleIdentifier: bundleIdentifier,
            displayName: label
        )))
    }

    static func makePinnedTile(from tile: Tile, item: PinnedTileItem) -> Tile? {
        guard case .app(let app) = tile.content else {
            return nil
        }

        return Tile(
            id: pinnedTileID(for: item),
            content: .app(AppTile(bundleIdentifier: item.bundleIdentifier ?? "", displayName: app.displayName))
        )
    }

    static func makePinnedTile(bundleIdentifier: String, item: PinnedTileItem) -> Tile? {
        guard let app = makeAppTile(bundleIdentifier: bundleIdentifier) else {
            return nil
        }

        return Tile(
            id: pinnedTileID(for: item),
            content: .app(app)
        )
    }

    nonisolated static func makeAppTile(bundleIdentifier: String) -> AppTile? {
        guard !bundleIdentifier.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }

        return AppTile(
            bundleIdentifier: bundleIdentifier,
            displayName: FileManager.default.displayName(atPath: url.path)
        )
    }

    static func makeWidgetTile(
        kind: WidgetKind,
        ownerBundleIdentifier: String,
        span: TileSpan,
        settings: WidgetSettings = [:]
    ) -> WidgetTile {
        WidgetTile(
            identifier: "\(ownerBundleIdentifier):\(kind.rawValue)",
            title: kind.title,
            kind: kind,
            ownerBundleIdentifier: ownerBundleIdentifier,
            span: span,
            settings: settings
        )
    }

    static func parseFolderTile(id: String, data: [String: Any]) -> Tile? {
        let label = (data["file-label"] as? String) ?? "Folder"
        let fileData = data["file-data"] as? [String: Any]
        guard let urlString = fileData?["_CFURLString"] as? String,
              let url = URL(string: urlString) else {
            return nil
        }

        let displayMode = parseFolderDisplayMode(from: data["displayas"])
        let contentViewMode = parseFolderContentViewMode(from: data["showas"])
        return Tile(
            id: id,
            content: .folder(FolderTile(
                url: url,
                displayName: label,
                displayMode: displayMode,
                contentViewMode: contentViewMode
            ))
        )
    }

    static func parseFolderDisplayMode(from rawValue: Any?) -> FolderTileDisplayMode {
        guard (rawValue as? NSNumber)?.intValue == 1 else {
            return .contents
        }

        return .folder
    }

    static func parseFolderContentViewMode(from rawValue: Any?) -> FolderTileContentViewMode {
        switch (rawValue as? NSNumber)?.intValue {
        case 3:
            return .list
        case 1, 2, nil:
            return .grid
        default:
            return .grid
        }
    }

    static func inferBundleIdentifier(from url: URL?) -> String? {
        guard let url else { return nil }
        return Bundle(url: url)?.bundleIdentifier
    }

    static func fallbackTileID(for entry: [String: Any], at index: Int, section: String) -> String {
        let tileType = (entry["tile-type"] as? String) ?? "unknown"
        let tileData = entry["tile-data"] as? [String: Any] ?? [:]
        let fileData = tileData["file-data"] as? [String: Any]
        let urlString = fileData?["_CFURLString"] as? String
        let bundleIdentifier = tileData["bundle-identifier"] as? String
        let label = tileData["file-label"] as? String

        let signature = [tileType, bundleIdentifier, urlString, label]
            .compactMap { $0?.replacingOccurrences(of: ":", with: "_") }
            .joined(separator: ":")

        if signature.isEmpty {
            return "\(section):\(index):\(tileType)"
        }

        return "\(section):\(index):\(signature)"
    }

    // MARK: - Running-but-not-pinned tiles

    nonisolated static func tile(for app: RunningApp) -> Tile {
        Tile(
            id: "running:\(app.bundleIdentifier)",
            content: .app(AppTile(
                bundleIdentifier: app.bundleIdentifier,
                displayName: app.localizedName
            ))
        )
    }
}
