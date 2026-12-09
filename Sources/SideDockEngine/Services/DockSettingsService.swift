//
//  DockSettingsService.swift
//  MacStash
//
//  Reads system Dock preferences (com.apple.dock) and republishes them.
//
//  Reads from `CFPreferences` on `com.apple.dock`.
//

import AppKit
import Combine
import Observation

@Observable
final class DockSettingsService {
    static let shared = DockSettingsService()

    enum Orientation: String {
        case bottom, left, right
    }

    enum MinimizeEffect: String {
        case genie, scale, suck
    }

    private(set) var orientation: Orientation = .bottom
    private(set) var tileSize: CGFloat = 48
    private(set) var largeSize: CGFloat = 64
    private(set) var magnification: Bool = false
    private(set) var autohide: Bool = false
    private(set) var autohideDelay: TimeInterval = 0.5
    private(set) var autohideTimeModifier: Double = 1.0
    private(set) var minimizeEffect: MinimizeEffect = .genie
    private(set) var minimizeToApplication: Bool = false
    private(set) var showRecents: Bool = true
    private(set) var showProcessIndicators: Bool = true

    /// Effective tile size used by every dock-rendering surface. Falls
    /// through to the active theme's `behavior.tileSize` when the user
    /// hasn't moved the size slider in this build; otherwise returns
    /// the user's value. Override marking happens in `setTileSize`.
    var displayTileSize: CGFloat {
        if !SideDockPreferences.shared.isAppearanceOverridden(Keys.tileSize),
           let themed = ThemeManager.shared.activeManifest?.behavior?.tileSize,
           themed > 0 {
            return themed
        }
        return tileSize
    }

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private var dockPrefObserver: NSObjectProtocol?

    private init() {
        if defaults.bool(forKey: Keys.hasImportedSystemDockSettings) {
            loadPersistedValues()
        } else {
            refresh(syncToSideDockPreferences: true)
        }

        dockPrefObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.dock.prefchanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard !SystemDockVisibilityService.shared.isWritingDockPreferences else { return }
            self?.refresh(syncToSideDockPreferences: SideDockPreferences.shared.syncsSystemDockSettings)
        }
    }

    static func macOSDockAnimationDuration(timeModifier: Double) -> TimeInterval {
        // macOS default Dock show/hide slide duration is ~0.5s * autohide-time-modifier
        min(1.0, max(0.0, 0.5 * timeModifier))
    }

    static func clampedAutohideDelay(_ rawDelay: Double) -> TimeInterval {
        min(5.0, max(0.0, rawDelay))
    }

    func refresh(syncToSideDockPreferences: Bool = false) {
        var values = DockPlistReader.read() ?? [:]
        // Never import MacStash's own hidden sentinel values (autohide-delay >= 100s)
        let currentDelay = (values["autohide-delay"] as? NSNumber)?.doubleValue ?? 0
        if SystemDockVisibilityService.shared.hasSnapshot || currentDelay >= 100.0,
           let snapshot = SystemDockVisibilityService.shared.userDockSnapshotForSync() {
            for (k, v) in snapshot {
                values[k] = v
            }
        }
        guard !values.isEmpty else { return }
        applyValues(values)
        persistValues(hasImportedSystemDockSettings: true)

        if syncToSideDockPreferences {
            syncPreferencesToSideDock()
        }
    }

    func syncPreferencesToSideDock() {
        let prefs = SideDockPreferences.shared
        prefs.autohidesWindow = autohide
        prefs.autohideWindowDelay = Self.clampedAutohideDelay(autohideDelay)
        prefs.autohideAnimationDuration = Self.macOSDockAnimationDuration(timeModifier: autohideTimeModifier)
        prefs.showsRunningApps = showProcessIndicators
    }

    func setTileSize(_ size: CGFloat) {
        tileSize = size
        if largeSize < tileSize {
            largeSize = tileSize
        }
        persistValues()
        SideDockPreferences.shared.markAppearanceOverride(Keys.tileSize)
    }

    func setLargeSize(_ size: CGFloat) {
        largeSize = max(tileSize, size)
        persistValues()
        SideDockPreferences.shared.markAppearanceOverride(Keys.largeSize)
    }

    func setMagnification(_ isEnabled: Bool) {
        magnification = isEnabled
        persistValues()
        SideDockPreferences.shared.markAppearanceOverride(Keys.magnification)
    }

    private func loadPersistedValues() {
        if let raw = defaults.string(forKey: Keys.orientation), let value = Orientation(rawValue: raw) {
            orientation = value
        }
        if let value = defaults.object(forKey: Keys.tileSize) as? Double {
            tileSize = CGFloat(value)
        }
        if let value = defaults.object(forKey: Keys.largeSize) as? Double {
            largeSize = CGFloat(value)
        }
        if let value = defaults.object(forKey: Keys.magnification) as? Bool {
            magnification = value
        }
        if let value = defaults.object(forKey: Keys.autohide) as? Bool {
            autohide = value
        }
        if let value = defaults.object(forKey: Keys.autohideDelay) as? Double {
            autohideDelay = value
        }
        if let value = defaults.object(forKey: Keys.autohideTimeModifier) as? Double {
            autohideTimeModifier = value
        }
        if let raw = defaults.string(forKey: Keys.minimizeEffect), let value = MinimizeEffect(rawValue: raw) {
            minimizeEffect = value
        }
        if let value = defaults.object(forKey: Keys.minimizeToApplication) as? Bool {
            minimizeToApplication = value
        }
        if let value = defaults.object(forKey: Keys.showRecents) as? Bool {
            showRecents = value
        }
        if let value = defaults.object(forKey: Keys.showProcessIndicators) as? Bool {
            showProcessIndicators = value
        }

        clampLargeSize()
    }

    private func applyValues(_ values: [String: Any]) {
        if let raw = values["orientation"] as? String, let value = Orientation(rawValue: raw) {
            orientation = value
        }
        if let value = (values["tilesize"] as? NSNumber)?.doubleValue {
            tileSize = CGFloat(value)
        }
        if let value = (values["largesize"] as? NSNumber)?.doubleValue {
            largeSize = CGFloat(value)
        }
        if let value = (values["magnification"] as? NSNumber)?.boolValue {
            magnification = value
        }
        if let value = (values["autohide"] as? NSNumber)?.boolValue {
            autohide = value
        }
        if let value = (values["autohide-delay"] as? NSNumber)?.doubleValue {
            autohideDelay = value
        }
        if let value = (values["autohide-time-modifier"] as? NSNumber)?.doubleValue {
            autohideTimeModifier = value
        }
        if let raw = values["mineffect"] as? String, let value = MinimizeEffect(rawValue: raw) {
            minimizeEffect = value
        }
        if let value = (values["minimize-to-application"] as? NSNumber)?.boolValue {
            minimizeToApplication = value
        }
        if let value = (values["show-recents"] as? NSNumber)?.boolValue {
            showRecents = value
        }
        if let value = (values["show-process-indicators"] as? NSNumber)?.boolValue {
            showProcessIndicators = value
        }

        clampLargeSize()
    }

    private func clampLargeSize() {
        if largeSize < tileSize {
            largeSize = tileSize
        }
    }

    private func persistValues(hasImportedSystemDockSettings: Bool? = nil) {
        defaults.set(orientation.rawValue, forKey: Keys.orientation)
        defaults.set(Double(tileSize), forKey: Keys.tileSize)
        defaults.set(Double(largeSize), forKey: Keys.largeSize)
        defaults.set(magnification, forKey: Keys.magnification)
        defaults.set(autohide, forKey: Keys.autohide)
        defaults.set(autohideDelay, forKey: Keys.autohideDelay)
        defaults.set(autohideTimeModifier, forKey: Keys.autohideTimeModifier)
        defaults.set(minimizeEffect.rawValue, forKey: Keys.minimizeEffect)
        defaults.set(minimizeToApplication, forKey: Keys.minimizeToApplication)
        defaults.set(showRecents, forKey: Keys.showRecents)
        defaults.set(showProcessIndicators, forKey: Keys.showProcessIndicators)

        if let hasImportedSystemDockSettings {
            defaults.set(hasImportedSystemDockSettings, forKey: Keys.hasImportedSystemDockSettings)
        }
    }

    private enum Keys {
        static let hasImportedSystemDockSettings = "com.macstash.sidedock.dockSettings.hasImportedSystemDockSettings"
        static let orientation = "com.macstash.sidedock.dockSettings.orientation"
        static let tileSize = "com.macstash.sidedock.dockSettings.tileSize"
        static let largeSize = "com.macstash.sidedock.dockSettings.largeSize"
        static let magnification = "com.macstash.sidedock.dockSettings.magnification"
        static let autohide = "com.macstash.sidedock.dockSettings.autohide"
        static let autohideDelay = "com.macstash.sidedock.dockSettings.autohideDelay"
        static let autohideTimeModifier = "com.macstash.sidedock.dockSettings.autohideTimeModifier"
        static let minimizeEffect = "com.macstash.sidedock.dockSettings.minimizeEffect"
        static let minimizeToApplication = "com.macstash.sidedock.dockSettings.minimizeToApplication"
        static let showRecents = "com.macstash.sidedock.dockSettings.showRecents"
        static let showProcessIndicators = "com.macstash.sidedock.dockSettings.showProcessIndicators"
    }

}
