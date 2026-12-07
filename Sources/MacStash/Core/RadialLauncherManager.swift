import Foundation
import AppKit
import Combine
import MacStashCore

/// Coordinator for the Launchy-style Radial App Launcher & Switcher.
/// Manages palette persistence, running app snapshots, icon caching, and item launching.
@MainActor
public final class RadialLauncherManager: ObservableObject {
    public static let shared = RadialLauncherManager()

    @Published public var config: RadialLauncherConfig {
        didSet {
            scheduleSave()
        }
    }
    @Published public var isPresented: Bool = false
    @Published public var activeMode: RadialLauncherMode = .customPalette
    @Published public var selectedIndex: Int? = nil
    @Published public var filterQuery: String = ""
    @Published public private(set) var runningAppItems: [RadialLauncherItem] = []
    @Published public private(set) var runningBundleIDs: Set<String> = []
    @Published public private(set) var frontmostBundleID: String? = nil

    private let storage = RadialLauncherStorage()
    private let iconCache = NSCache<NSString, NSImage>()
    private var saveWorkItem: DispatchWorkItem?

    private init() {
        var loaded = storage.load()
        if !storage.hasSavedConfig && loaded.items.isEmpty {
            loaded.items = Self.seedDefaultApps()
            storage.save(loaded)
        }
        self.config = loaded
        self.activeMode = loaded.defaultMode
        self.iconCache.countLimit = 64
    }

    /// Active items for the currently selected mode (`customPalette` or `runningApps`),
    /// narrowed by `filterQuery` when the user types while the wheel is open.
    public var activeItems: [RadialLauncherItem] {
        let base: [RadialLauncherItem]
        switch activeMode {
        case .customPalette:
            base = config.items
        case .runningApps:
            base = runningAppItems
        }
        let query = filterQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return base }
        return base.filter { $0.displayName.localizedCaseInsensitiveContains(query) }
    }

    public var ringRadius: CGFloat {
        max(config.deadZoneRadiusPoints + (config.iconSizePoints * 0.65), config.wheelRadiusPoints - (config.iconSizePoints * 0.85))
    }

    public var panelDiameter: CGFloat {
        (config.wheelRadiusPoints * 2.0) + 72.0
    }

    // MARK: - Lifecycle & Running App Snapshot

    public func prepareForPresentation() {
        activeMode = config.defaultMode
        selectedIndex = nil
        filterQuery = ""
        refreshRunningAppsSnapshot()
    }

    public func refreshRunningAppsSnapshot() {
        let workspace = NSWorkspace.shared
        frontmostBundleID = workspace.frontmostApplication?.bundleIdentifier

        let regularApps = workspace.runningApplications.filter { app in
            app.activationPolicy == .regular && !app.isTerminated
        }
        runningBundleIDs = Set(regularApps.compactMap(\.bundleIdentifier))

        let selfBundleID = Bundle.main.bundleIdentifier
        let existingByKey = Dictionary(uniqueKeysWithValues: runningAppItems.map { ($0.bundleIdentifier ?? $0.path, $0.id) })
        runningAppItems = regularApps
            .filter { $0.bundleIdentifier != selfBundleID }
            .prefix(Defaults.RadialLauncher.maxItems)
            .compactMap { app in
                guard let url = app.bundleURL else { return nil }
                let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
                let key = app.bundleIdentifier ?? url.path
                return RadialLauncherItem(
                    id: existingByKey[key] ?? UUID(),
                    kind: .app,
                    path: url.path,
                    bundleIdentifier: app.bundleIdentifier,
                    displayName: name
                )
            }
    }

    public func icon(for item: RadialLauncherItem) -> NSImage {
        let cacheKey = item.path as NSString
        if let cached = iconCache.object(forKey: cacheKey) {
            return cached
        }
        let icon = NSWorkspace.shared.icon(forFile: item.path)
        icon.size = NSSize(width: 64, height: 64)
        iconCache.setObject(icon, forKey: cacheKey)
        return icon
    }

    public func isRunning(_ item: RadialLauncherItem) -> Bool {
        guard let bid = item.bundleIdentifier else { return false }
        return runningBundleIDs.contains(bid)
    }

    // MARK: - Selection & Navigation

    public func toggleMode() {
        if activeMode == .customPalette {
            refreshRunningAppsSnapshot()
            activeMode = .runningApps
        } else {
            activeMode = .customPalette
        }
        selectedIndex = filterQuery.isEmpty ? nil : (activeItems.isEmpty ? nil : 0)
    }

    public func selectNext() {
        let count = activeItems.count
        guard count > 0 else { return }
        if let current = selectedIndex {
            selectedIndex = (current + 1) % count
        } else {
            selectedIndex = 0
        }
    }

    public func selectPrevious() {
        let count = activeItems.count
        guard count > 0 else { return }
        if let current = selectedIndex {
            selectedIndex = (current - 1 + count) % count
        } else {
            selectedIndex = count - 1
        }
    }

    public func selectByLetter(_ letter: String) -> Bool {
        guard let match = RadialWheelGeometry.matchLetterKey(letter, items: activeItems) else {
            return false
        }
        selectedIndex = match
        return true
    }

    public func handleTypedCharacter(_ letter: String) -> Bool {
        // If no filter is active yet and a custom shortcut key matches directly, select it;
        // otherwise refine the live type-to-filter query.
        if filterQuery.isEmpty,
           let customMatch = activeItems.firstIndex(where: { $0.customShortcutKey?.lowercased() == letter.lowercased() }) {
            selectedIndex = customMatch
            return true
        }
        filterQuery.append(letter)
        selectedIndex = activeItems.isEmpty ? nil : 0
        return true
    }

    @discardableResult
    public func backspaceFilter() -> Bool {
        guard !filterQuery.isEmpty else { return false }
        filterQuery.removeLast()
        selectedIndex = activeItems.isEmpty ? nil : 0
        return true
    }

    public func clearFilter() {
        filterQuery = ""
        selectedIndex = nil
    }

    // MARK: - Activation

    @discardableResult
    public func activateSelected(revealInFinder: Bool = false) -> Bool {
        guard let index = selectedIndex, activeItems.indices.contains(index) else {
            return false
        }
        return activateItem(activeItems[index], revealInFinder: revealInFinder)
    }

    @discardableResult
    public func activateItem(at index: Int, revealInFinder: Bool = false) -> Bool {
        guard activeItems.indices.contains(index) else { return false }
        return activateItem(activeItems[index], revealInFinder: revealInFinder)
    }

    @discardableResult
    public func activateItem(_ item: RadialLauncherItem, revealInFinder: Bool = false) -> Bool {
        let resolvedURL: URL? = {
            if FileManager.default.fileExists(atPath: item.path) {
                return URL(fileURLWithPath: item.path)
            }
            if let bid = item.bundleIdentifier {
                return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid)
            }
            return nil
        }()
        guard let url = resolvedURL else {
            AppLogger.lifecycle.warning("RadialLauncher item missing at path: \(item.path, privacy: .public)")
            return false
        }

        if item.kind != .app {
            if revealInFinder {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } else {
                NSWorkspace.shared.open(url)
            }
            return true
        }

        if revealInFinder {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return true
        }

        let runningApp: NSRunningApplication? = {
            if let bid = item.bundleIdentifier {
                return NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bid && !$0.isTerminated })
            }
            return NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.path == url.path && !$0.isTerminated })
        }()

        if let app = runningApp, item.launchBehavior != .standard {
            if item.launchBehavior == .toggleHideIfActive && app.isActive {
                app.hide()
                return true
            }
            app.unhide()
            app.activate(options: [.activateAllWindows])
            if item.launchBehavior == .hideOthers {
                hideOtherRegularApps(except: app.bundleIdentifier)
            }
            return true
        }

        let openConfig = NSWorkspace.OpenConfiguration()
        openConfig.activates = true
        let behavior = item.launchBehavior
        let bid = item.bundleIdentifier
        NSWorkspace.shared.openApplication(at: url, configuration: openConfig) { _, error in
            if let error {
                AppLogger.lifecycle.error("Failed to launch \(item.displayName, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return
            }
            if behavior == .hideOthers {
                Task { @MainActor in
                    RadialLauncherManager.shared.hideOtherRegularApps(except: bid)
                }
            }
        }
        return true
    }

    private func hideOtherRegularApps(except bundleID: String?) {
        let selfBID = Bundle.main.bundleIdentifier
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            if app.bundleIdentifier != bundleID && app.bundleIdentifier != selfBID {
                app.hide()
            }
        }
    }

    // MARK: - Palette Editing & Backup

    public func addURLs(_ urls: [URL]) {
        for url in urls {
            guard config.items.count < Defaults.RadialLauncher.maxItems else { break }
            let path = url.path
            guard !config.items.contains(where: { $0.path == path }) else { continue }

            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else { continue }

            let kind: RadialLauncherItemKind
            var bundleID: String? = nil
            if url.pathExtension.lowercased() == "app" {
                kind = .app
                bundleID = Bundle(url: url)?.bundleIdentifier
            } else if isDir.boolValue {
                kind = .folder
            } else {
                kind = .file
            }

            let name = FileManager.default.displayName(atPath: path)
                .replacingOccurrences(of: ".app", with: "")
            let newItem = RadialLauncherItem(
                kind: kind,
                path: path,
                bundleIdentifier: bundleID,
                displayName: name
            )
            config.items.append(newItem)
        }
    }

    public func removeItem(id: UUID) {
        config.items.removeAll { $0.id == id }
        let count = activeItems.count
        if count == 0 {
            selectedIndex = nil
        } else if let sel = selectedIndex, sel >= count {
            selectedIndex = count - 1
        }
    }

    public func moveItem(id: UUID, direction: Int) {
        guard let idx = config.items.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard config.items.indices.contains(target) else { return }
        config.items.swapAt(idx, target)
    }

    public func moveItem(fromID sourceID: UUID, toID targetID: UUID) {
        guard sourceID != targetID,
              let fromIndex = config.items.firstIndex(where: { $0.id == sourceID }),
              let toIndex = config.items.firstIndex(where: { $0.id == targetID }) else { return }
        let item = config.items.remove(at: fromIndex)
        config.items.insert(item, at: toIndex)
    }

    public func revealInFinder(_ item: RadialLauncherItem) {
        let url: URL? = FileManager.default.fileExists(atPath: item.path)
            ? URL(fileURLWithPath: item.path)
            : item.bundleIdentifier.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        guard let url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    public func hideApp(_ item: RadialLauncherItem) {
        guard let bid = item.bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bid) {
            app.hide()
        }
    }

    public func quitApp(_ item: RadialLauncherItem) {
        guard let bid = item.bundleIdentifier else { return }
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: bid) {
            app.terminate()
        }
        refreshRunningAppsSnapshot()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshRunningAppsSnapshot()
        }
    }

    public func resetPaletteToDefaults() {
        config.items = Self.seedDefaultApps()
    }

    public func exportJSONData() throws -> Data {
        try storage.exportJSONData(from: config)
    }

    public func importJSONData(_ data: Data) throws {
        let imported = try storage.importJSONData(data)
        self.config = imported
        storage.save(imported)
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let snapshot = config
        let item = DispatchWorkItem { [storage] in
            storage.save(snapshot)
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    public static func seedDefaultApps() -> [RadialLauncherItem] {
        let candidates: [(path: String, bundleID: String, name: String)] = [
            ("/System/Library/CoreServices/Finder.app", "com.apple.finder", "Finder"),
            ("/Applications/Safari.app", "com.apple.Safari", "Safari"),
            ("/System/Applications/Utilities/Terminal.app", "com.apple.Terminal", "Terminal"),
            ("/System/Applications/Notes.app", "com.apple.Notes", "Notes"),
            ("/System/Applications/System Settings.app", "com.apple.systempreferences", "System Settings"),
            ("/System/Applications/Calculator.app", "com.apple.calculator", "Calculator")
        ]
        return candidates.compactMap { c in
            guard FileManager.default.fileExists(atPath: c.path) else { return nil }
            return RadialLauncherItem(
                kind: .app,
                path: c.path,
                bundleIdentifier: c.bundleID,
                displayName: c.name
            )
        }
    }
}
