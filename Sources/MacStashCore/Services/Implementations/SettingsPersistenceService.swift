import Foundation
import CoreGraphics

public struct AppSettings: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var isEnabled: Bool
    public var isCornerDialsEnabled: Bool
    public var isEdgeSlidersEnabled: Bool
    public var edgeBarShowMediaControls: Bool
    public var edgeBarVisualizerEnabled: Bool

    // Hot Corners
    public var cornerSensitivityPoints: CGFloat
    public var cornerDwellDelaySeconds: TimeInterval
    public var cornerHideDelaySeconds: TimeInterval
    public var suppressWhenMousePressed: Bool
    public var suppressInFullscreen: Bool
    public var onlyOuterCorners: Bool
    public var scrollAdjustmentEnabled: Bool
    public var excludedBundleIDs: [String]
    public var cornerEnabled: [CornerPosition: Bool]
    public var cornerActions: [CornerPosition: ControlAction]
    public var cornerDisplayTarget: HotCornerDisplayTarget

    // General & MenuBar
    public var launchAtLogin: Bool
    public var showMenuBarIcon: Bool
    public var language: String

    // Appearance
    public var dialRadiusPoints: CGFloat
    public var dialOpacity: Double
    public var appearanceTheme: String
    public var animationSpeedMultiplier: Double
    public var respectReduceMotion: Bool

    // Displays
    public var displayBrightnessProfiles: [String: DisplayBrightnessProfile]
    public var brightnessStepFraction: Float
    public var minBrightnessClamp: Float
    public var maxBrightnessClamp: Float

    // Pomodoro
    public var pomodoroFocusDurationMinutes: Int
    public var pomodoroShortBreakMinutes: Int
    public var pomodoroLongBreakMinutes: Int
    public var pomodoroRoundsBeforeLongBreak: Int
    public var pomodoroAutoStartBreaks: Bool
    public var pomodoroSoundEnabled: Bool

    // Keep Awake (Caffeine)
    public var isKeepAwakeEnabled: Bool
    public var keepAwakeDefaultMinutes: Int

    // Edge Slider Placement
    public var edgeSliderPlacement: EdgeSliderPlacement
    public var edgeSliderPosition: EdgePosition

    // Cursor Palette
    public var isCursorPaletteEnabled: Bool

    // Radial App Launcher
    public var isRadialLauncherEnabled: Bool

    // Screenshot Shelf
    public var isScreenshotShelfEnabled: Bool
    public var screenshotShelfConfig: ScreenshotShelfConfig

    // Trackpad Pad (virtual trackpad control surface)
    public var isTrackpadPadEnabled: Bool
    public var trackpadPadConfig: TrackpadPadConfig

    // Audio & Feedback
    public var isSoundEnabled: Bool
    public var soundVolume: Float
    public var hapticFeedbackEnabled: Bool
    public var hapticIntensity: String

    // Shortcuts
    public var screenshotShelfShortcut: String
    public var cursorPaletteShortcut: String
    public var radialLauncherShortcut: String
    public var secondDockShortcut: String

    // Application Profiles (unified inside AppSettings so backup/restore preserves edge actions)
    public var appProfiles: [AppProfile]

    // Advanced
    public var debugLoggingEnabled: Bool

    public init(
        schemaVersion: Int = Defaults.schemaVersion,
        isEnabled: Bool = true,
        isCornerDialsEnabled: Bool = true,
        isEdgeSlidersEnabled: Bool = true,
        edgeBarShowMediaControls: Bool = true,
        edgeBarVisualizerEnabled: Bool = true,
        cornerSensitivityPoints: CGFloat = Defaults.HotCorner.defaultHitZoneSizePoints,
        cornerDwellDelaySeconds: TimeInterval = Defaults.HotCorner.defaultDwellDelaySeconds,
        cornerHideDelaySeconds: TimeInterval = Defaults.HotCorner.defaultHideDelaySeconds,
        suppressWhenMousePressed: Bool = true,
        suppressInFullscreen: Bool = true,
        onlyOuterCorners: Bool = false,
        scrollAdjustmentEnabled: Bool = true,
        excludedBundleIDs: [String] = [],
        cornerEnabled: [CornerPosition: Bool] = [
            .topLeft: true,
            .topRight: true,
            .bottomLeft: true,
            .bottomRight: true
        ],
        cornerActions: [CornerPosition: ControlAction] = [
            .bottomRight: .volume,
            .topRight: .brightness,
            .bottomLeft: .timer,
            .topLeft: .keyboardBrightness
        ],
        cornerDisplayTarget: HotCornerDisplayTarget = Defaults.HotCorner.defaultCornerDisplayTarget,
        launchAtLogin: Bool = false,
        showMenuBarIcon: Bool = true,
        language: String = "system",
        dialRadiusPoints: CGFloat = Defaults.HotCorner.defaultDialRadiusPoints,
        dialOpacity: Double = 0.95,
        appearanceTheme: String = "system",
        animationSpeedMultiplier: Double = 1.0,
        respectReduceMotion: Bool = true,
        displayBrightnessProfiles: [String: DisplayBrightnessProfile] = [:],
        brightnessStepFraction: Float = Defaults.Brightness.stepFraction,
        minBrightnessClamp: Float = Defaults.Brightness.minLevel,
        maxBrightnessClamp: Float = Defaults.Brightness.maxLevel,
        pomodoroFocusDurationMinutes: Int = 25,
        pomodoroShortBreakMinutes: Int = 5,
        pomodoroLongBreakMinutes: Int = 15,
        pomodoroRoundsBeforeLongBreak: Int = Defaults.Pomodoro.defaultRoundsBeforeLongBreak,
        pomodoroAutoStartBreaks: Bool = false,
        pomodoroSoundEnabled: Bool = true,
        isKeepAwakeEnabled: Bool = true,
        keepAwakeDefaultMinutes: Int = Defaults.KeepAwake.defaultDurationMinutes,
        edgeSliderPlacement: EdgeSliderPlacement = .both,
        edgeSliderPosition: EdgePosition = Defaults.EdgeSliders.defaultPosition,
        isCursorPaletteEnabled: Bool = true,
        isRadialLauncherEnabled: Bool = Defaults.RadialLauncher.defaultEnabled,
        isScreenshotShelfEnabled: Bool = Defaults.ScreenshotShelf.defaultEnabled,
        screenshotShelfConfig: ScreenshotShelfConfig = ScreenshotShelfConfig(),
        isTrackpadPadEnabled: Bool = Defaults.TrackpadPad.defaultEnabled,
        trackpadPadConfig: TrackpadPadConfig = TrackpadPadConfig(),
        isSoundEnabled: Bool = true,
        soundVolume: Float = Defaults.Audio.defaultSoundVolume,
        hapticFeedbackEnabled: Bool = true,
        hapticIntensity: String = "medium",
        screenshotShelfShortcut: String = Defaults.ScreenshotShelf.defaultShortcut,
        cursorPaletteShortcut: String = "Option+Space",
        radialLauncherShortcut: String = Defaults.RadialLauncher.defaultShortcut,
        secondDockShortcut: String = Defaults.SecondDock.defaultShortcut,
        appProfiles: [AppProfile] = [.defaultProfile],
        debugLoggingEnabled: Bool = false
    ) {
        self.schemaVersion = schemaVersion
        self.isEnabled = isEnabled
        self.isCornerDialsEnabled = isCornerDialsEnabled
        self.isEdgeSlidersEnabled = isEdgeSlidersEnabled
        self.edgeBarShowMediaControls = edgeBarShowMediaControls
        self.edgeBarVisualizerEnabled = edgeBarVisualizerEnabled
        self.cornerSensitivityPoints = max(Defaults.HotCorner.minHitZoneSizePoints, min(Defaults.HotCorner.maxHitZoneSizePoints, cornerSensitivityPoints))
        self.cornerDwellDelaySeconds = max(Defaults.HotCorner.minDwellDelaySeconds, min(Defaults.HotCorner.maxDwellDelaySeconds, cornerDwellDelaySeconds))
        self.cornerHideDelaySeconds = max(Defaults.HotCorner.minHideDelaySeconds, min(Defaults.HotCorner.maxHideDelaySeconds, cornerHideDelaySeconds))
        self.suppressWhenMousePressed = suppressWhenMousePressed
        self.suppressInFullscreen = suppressInFullscreen
        self.onlyOuterCorners = onlyOuterCorners
        self.scrollAdjustmentEnabled = scrollAdjustmentEnabled
        self.excludedBundleIDs = excludedBundleIDs
        self.cornerEnabled = cornerEnabled
        self.cornerActions = cornerActions
        self.cornerDisplayTarget = cornerDisplayTarget
        self.launchAtLogin = launchAtLogin
        self.showMenuBarIcon = showMenuBarIcon
        self.language = language
        self.dialRadiusPoints = max(100.0, min(250.0, dialRadiusPoints))
        self.dialOpacity = max(0.2, min(1.0, dialOpacity))
        self.appearanceTheme = appearanceTheme
        self.animationSpeedMultiplier = max(0.5, min(2.0, animationSpeedMultiplier))
        self.respectReduceMotion = respectReduceMotion
        self.displayBrightnessProfiles = displayBrightnessProfiles
        self.brightnessStepFraction = max(0.01, min(0.25, brightnessStepFraction))
        self.minBrightnessClamp = max(0.0, min(0.5, minBrightnessClamp))
        self.maxBrightnessClamp = max(0.5, min(1.0, maxBrightnessClamp))
        self.pomodoroFocusDurationMinutes = max(1, min(120, pomodoroFocusDurationMinutes))
        self.pomodoroShortBreakMinutes = max(1, min(60, pomodoroShortBreakMinutes))
        self.pomodoroLongBreakMinutes = max(1, min(90, pomodoroLongBreakMinutes))
        self.pomodoroRoundsBeforeLongBreak = max(1, min(12, pomodoroRoundsBeforeLongBreak))
        self.pomodoroAutoStartBreaks = pomodoroAutoStartBreaks
        self.pomodoroSoundEnabled = pomodoroSoundEnabled
        self.isKeepAwakeEnabled = isKeepAwakeEnabled
        self.keepAwakeDefaultMinutes = keepAwakeDefaultMinutes
        self.edgeSliderPlacement = edgeSliderPlacement
        self.edgeSliderPosition = edgeSliderPosition
        self.isCursorPaletteEnabled = isCursorPaletteEnabled
        self.isRadialLauncherEnabled = isRadialLauncherEnabled
        self.isScreenshotShelfEnabled = isScreenshotShelfEnabled
        self.screenshotShelfConfig = screenshotShelfConfig
        self.isTrackpadPadEnabled = isTrackpadPadEnabled
        self.trackpadPadConfig = trackpadPadConfig
        self.isSoundEnabled = isSoundEnabled
        self.soundVolume = max(0.0, min(1.0, soundVolume))
        self.hapticFeedbackEnabled = hapticFeedbackEnabled
        self.hapticIntensity = hapticIntensity
        self.screenshotShelfShortcut = screenshotShelfShortcut
        self.cursorPaletteShortcut = cursorPaletteShortcut
        self.radialLauncherShortcut = radialLauncherShortcut
        self.secondDockShortcut = secondDockShortcut
        self.appProfiles = appProfiles.isEmpty ? [.defaultProfile] : appProfiles
        self.debugLoggingEnabled = debugLoggingEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let def = AppSettings.defaultSettings

        let schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? def.schemaVersion
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? def.isEnabled
        let isCornerDialsEnabled = try container.decodeIfPresent(Bool.self, forKey: .isCornerDialsEnabled) ?? def.isCornerDialsEnabled
        let isEdgeSlidersEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEdgeSlidersEnabled) ?? def.isEdgeSlidersEnabled
        let edgeBarShowMediaControls = try container.decodeIfPresent(Bool.self, forKey: .edgeBarShowMediaControls) ?? def.edgeBarShowMediaControls
        let edgeBarVisualizerEnabled = try container.decodeIfPresent(Bool.self, forKey: .edgeBarVisualizerEnabled) ?? def.edgeBarVisualizerEnabled
        let cornerSensitivityPoints = try container.decodeIfPresent(CGFloat.self, forKey: .cornerSensitivityPoints) ?? def.cornerSensitivityPoints
        let cornerDwellDelaySeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .cornerDwellDelaySeconds) ?? def.cornerDwellDelaySeconds
        let cornerHideDelaySeconds = try container.decodeIfPresent(TimeInterval.self, forKey: .cornerHideDelaySeconds) ?? def.cornerHideDelaySeconds
        let suppressWhenMousePressed = try container.decodeIfPresent(Bool.self, forKey: .suppressWhenMousePressed) ?? def.suppressWhenMousePressed
        let suppressInFullscreen = try container.decodeIfPresent(Bool.self, forKey: .suppressInFullscreen) ?? def.suppressInFullscreen
        let onlyOuterCorners = try container.decodeIfPresent(Bool.self, forKey: .onlyOuterCorners) ?? false
        let scrollAdjustmentEnabled = try container.decodeIfPresent(Bool.self, forKey: .scrollAdjustmentEnabled) ?? def.scrollAdjustmentEnabled
        let excludedBundleIDs = try container.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? def.excludedBundleIDs
        let cornerEnabled = try container.decodeIfPresent([CornerPosition: Bool].self, forKey: .cornerEnabled) ?? def.cornerEnabled
        let cornerActions = try container.decodeIfPresent([CornerPosition: ControlAction].self, forKey: .cornerActions) ?? def.cornerActions
        let cornerDisplayTarget = try container.decodeIfPresent(HotCornerDisplayTarget.self, forKey: .cornerDisplayTarget) ?? def.cornerDisplayTarget
        let launchAtLogin = try container.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? def.launchAtLogin
        let showMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? def.showMenuBarIcon
        let language = try container.decodeIfPresent(String.self, forKey: .language) ?? def.language
        let dialRadiusPoints = try container.decodeIfPresent(CGFloat.self, forKey: .dialRadiusPoints) ?? def.dialRadiusPoints
        let dialOpacity = try container.decodeIfPresent(Double.self, forKey: .dialOpacity) ?? def.dialOpacity
        let appearanceTheme = try container.decodeIfPresent(String.self, forKey: .appearanceTheme) ?? def.appearanceTheme
        let animationSpeedMultiplier = try container.decodeIfPresent(Double.self, forKey: .animationSpeedMultiplier) ?? def.animationSpeedMultiplier
        let respectReduceMotion = try container.decodeIfPresent(Bool.self, forKey: .respectReduceMotion) ?? def.respectReduceMotion
        let displayBrightnessProfiles = try container.decodeIfPresent([String: DisplayBrightnessProfile].self, forKey: .displayBrightnessProfiles) ?? def.displayBrightnessProfiles
        let brightnessStepFraction = try container.decodeIfPresent(Float.self, forKey: .brightnessStepFraction) ?? def.brightnessStepFraction
        let minBrightnessClamp = try container.decodeIfPresent(Float.self, forKey: .minBrightnessClamp) ?? def.minBrightnessClamp
        let maxBrightnessClamp = try container.decodeIfPresent(Float.self, forKey: .maxBrightnessClamp) ?? def.maxBrightnessClamp
        let pomodoroFocusDurationMinutes = try container.decodeIfPresent(Int.self, forKey: .pomodoroFocusDurationMinutes) ?? def.pomodoroFocusDurationMinutes
        let pomodoroShortBreakMinutes = try container.decodeIfPresent(Int.self, forKey: .pomodoroShortBreakMinutes) ?? def.pomodoroShortBreakMinutes
        let pomodoroLongBreakMinutes = try container.decodeIfPresent(Int.self, forKey: .pomodoroLongBreakMinutes) ?? def.pomodoroLongBreakMinutes
        let pomodoroRoundsBeforeLongBreak = try container.decodeIfPresent(Int.self, forKey: .pomodoroRoundsBeforeLongBreak) ?? def.pomodoroRoundsBeforeLongBreak
        let pomodoroAutoStartBreaks = try container.decodeIfPresent(Bool.self, forKey: .pomodoroAutoStartBreaks) ?? def.pomodoroAutoStartBreaks
        let pomodoroSoundEnabled = try container.decodeIfPresent(Bool.self, forKey: .pomodoroSoundEnabled) ?? def.pomodoroSoundEnabled
        let isKeepAwakeEnabled = try container.decodeIfPresent(Bool.self, forKey: .isKeepAwakeEnabled) ?? def.isKeepAwakeEnabled
        let keepAwakeDefaultMinutes = try container.decodeIfPresent(Int.self, forKey: .keepAwakeDefaultMinutes) ?? def.keepAwakeDefaultMinutes
        let decodedPlacement = try container.decodeIfPresent(EdgeSliderPlacement.self, forKey: .edgeSliderPlacement)
        let edgeSliderPosition = try container.decodeIfPresent(EdgePosition.self, forKey: .edgeSliderPosition) ?? def.edgeSliderPosition
        let edgeSliderPlacement: EdgeSliderPlacement
        if let decodedPlacement = decodedPlacement {
            edgeSliderPlacement = decodedPlacement
        } else if let edgePos = try? container.decodeIfPresent(EdgePosition.self, forKey: .edgeSliderPosition) {
            edgeSliderPlacement = edgePos == .left ? .left : (edgePos == .right ? .right : .both)
        } else {
            edgeSliderPlacement = .both
        }
        let isCursorPaletteEnabled = try container.decodeIfPresent(Bool.self, forKey: .isCursorPaletteEnabled) ?? def.isCursorPaletteEnabled
        let isRadialLauncherEnabled = try container.decodeIfPresent(Bool.self, forKey: .isRadialLauncherEnabled) ?? def.isRadialLauncherEnabled
        let isScreenshotShelfEnabled = try container.decodeIfPresent(Bool.self, forKey: .isScreenshotShelfEnabled) ?? def.isScreenshotShelfEnabled
        let screenshotShelfConfig = try container.decodeIfPresent(ScreenshotShelfConfig.self, forKey: .screenshotShelfConfig) ?? def.screenshotShelfConfig
        let isTrackpadPadEnabled = try container.decodeIfPresent(Bool.self, forKey: .isTrackpadPadEnabled) ?? def.isTrackpadPadEnabled
        let trackpadPadConfig = try container.decodeIfPresent(TrackpadPadConfig.self, forKey: .trackpadPadConfig) ?? def.trackpadPadConfig
        let isSoundEnabled = try container.decodeIfPresent(Bool.self, forKey: .isSoundEnabled) ?? def.isSoundEnabled
        let soundVolume = try container.decodeIfPresent(Float.self, forKey: .soundVolume) ?? def.soundVolume
        let hapticFeedbackEnabled = try container.decodeIfPresent(Bool.self, forKey: .hapticFeedbackEnabled) ?? def.hapticFeedbackEnabled
        let hapticIntensity = try container.decodeIfPresent(String.self, forKey: .hapticIntensity) ?? def.hapticIntensity
        let screenshotShelfShortcut = try container.decodeIfPresent(String.self, forKey: .screenshotShelfShortcut) ?? def.screenshotShelfShortcut
        let cursorPaletteShortcut = try container.decodeIfPresent(String.self, forKey: .cursorPaletteShortcut) ?? def.cursorPaletteShortcut
        let radialLauncherShortcut = try container.decodeIfPresent(String.self, forKey: .radialLauncherShortcut) ?? def.radialLauncherShortcut
        let secondDockShortcut = try container.decodeIfPresent(String.self, forKey: .secondDockShortcut) ?? def.secondDockShortcut
        let appProfiles = try container.decodeIfPresent([AppProfile].self, forKey: .appProfiles) ?? def.appProfiles
        let debugLoggingEnabled = try container.decodeIfPresent(Bool.self, forKey: .debugLoggingEnabled) ?? def.debugLoggingEnabled

        self.init(
            schemaVersion: schemaVersion,
            isEnabled: isEnabled,
            isCornerDialsEnabled: isCornerDialsEnabled,
            isEdgeSlidersEnabled: isEdgeSlidersEnabled,
            edgeBarShowMediaControls: edgeBarShowMediaControls,
            edgeBarVisualizerEnabled: edgeBarVisualizerEnabled,
            cornerSensitivityPoints: cornerSensitivityPoints,
            cornerDwellDelaySeconds: cornerDwellDelaySeconds,
            cornerHideDelaySeconds: cornerHideDelaySeconds,
            suppressWhenMousePressed: suppressWhenMousePressed,
            suppressInFullscreen: suppressInFullscreen,
            onlyOuterCorners: onlyOuterCorners,
            scrollAdjustmentEnabled: scrollAdjustmentEnabled,
            excludedBundleIDs: excludedBundleIDs,
            cornerEnabled: cornerEnabled,
            cornerActions: cornerActions,
            cornerDisplayTarget: cornerDisplayTarget,
            launchAtLogin: launchAtLogin,
            showMenuBarIcon: showMenuBarIcon,
            language: language,
            dialRadiusPoints: dialRadiusPoints,
            dialOpacity: dialOpacity,
            appearanceTheme: appearanceTheme,
            animationSpeedMultiplier: animationSpeedMultiplier,
            respectReduceMotion: respectReduceMotion,
            displayBrightnessProfiles: displayBrightnessProfiles,
            brightnessStepFraction: brightnessStepFraction,
            minBrightnessClamp: minBrightnessClamp,
            maxBrightnessClamp: maxBrightnessClamp,
            pomodoroFocusDurationMinutes: pomodoroFocusDurationMinutes,
            pomodoroShortBreakMinutes: pomodoroShortBreakMinutes,
            pomodoroLongBreakMinutes: pomodoroLongBreakMinutes,
            pomodoroRoundsBeforeLongBreak: pomodoroRoundsBeforeLongBreak,
            pomodoroAutoStartBreaks: pomodoroAutoStartBreaks,
            pomodoroSoundEnabled: pomodoroSoundEnabled,
            isKeepAwakeEnabled: isKeepAwakeEnabled,
            keepAwakeDefaultMinutes: keepAwakeDefaultMinutes,
            edgeSliderPlacement: edgeSliderPlacement,
            edgeSliderPosition: edgeSliderPosition,
            isCursorPaletteEnabled: isCursorPaletteEnabled,
            isRadialLauncherEnabled: isRadialLauncherEnabled,
            isScreenshotShelfEnabled: isScreenshotShelfEnabled,
            screenshotShelfConfig: screenshotShelfConfig,
            isTrackpadPadEnabled: isTrackpadPadEnabled,
            trackpadPadConfig: trackpadPadConfig,
            isSoundEnabled: isSoundEnabled,
            soundVolume: soundVolume,
            hapticFeedbackEnabled: hapticFeedbackEnabled,
            hapticIntensity: hapticIntensity,
            screenshotShelfShortcut: screenshotShelfShortcut,
            cursorPaletteShortcut: cursorPaletteShortcut,
            radialLauncherShortcut: radialLauncherShortcut,
            secondDockShortcut: secondDockShortcut,
            appProfiles: appProfiles,
            debugLoggingEnabled: debugLoggingEnabled
        )
    }

    public static var defaultSettings: AppSettings {
        AppSettings()
    }
}

public final class SettingsPersistenceService: @unchecked Sendable {
    private static let legacySettingsKey = "com.macstash.settings.v1"
    private static let legacyProfilesKey = "stash_appProfiles"

    private let userDefaults: UserDefaults
    private let fileURL: URL?

    public static var defaultStorageURL: URL {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("MacStash", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    public init(userDefaults: UserDefaults = .standard, storageURL: URL? = nil) {
        self.userDefaults = userDefaults
        if let storageURL {
            self.fileURL = storageURL
        } else if userDefaults === UserDefaults.standard {
            self.fileURL = Self.defaultStorageURL
        } else {
            self.fileURL = nil
        }
    }

    public func loadSettings() -> AppSettings {
        if let fileURL {
            return loadFromFile(at: fileURL)
        }
        return loadFromUserDefaults()
    }

    public func saveSettings(_ settings: AppSettings) {
        if let fileURL {
            saveToFile(settings, at: fileURL)
            return
        }
        saveToUserDefaults(settings)
    }

    public func resetToDefaults() -> AppSettings {
        let defaults = AppSettings.defaultSettings
        saveSettings(defaults)
        return defaults
    }

    public func exportJSON(settings: AppSettings) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(settings)
    }

    public func importJSON(data: Data) throws -> AppSettings {
        let decoder = JSONDecoder()
        let settings = try decoder.decode(AppSettings.self, from: data)
        let validated = migrateIfNeeded(settings)
        saveSettings(validated)
        return validated
    }

    private func loadFromFile(at url: URL) -> AppSettings {
        let fm = FileManager.default
        if fm.fileExists(atPath: url.path) {
            do {
                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                let settings = try decoder.decode(AppSettings.self, from: data)
                return migrateIfNeeded(settings)
            } catch {
                quarantineCorruptedFile(at: url, reason: error)
                let fallback = AppSettings.defaultSettings
                saveToFile(fallback, at: url)
                return fallback
            }
        }

        // Migrate cleanly from legacy UserDefaults on first launch after upgrade
        var migrated = loadFromUserDefaults()
        if let legacyProfilesData = userDefaults.data(forKey: Self.legacyProfilesKey) {
            do {
                let decodedProfiles = try JSONDecoder().decode([AppProfile].self, from: legacyProfilesData)
                if !decodedProfiles.isEmpty {
                    migrated.appProfiles = decodedProfiles
                }
            } catch {
                AppLogger.settings.warning("Failed to migrate legacy app profiles from UserDefaults: \(error.localizedDescription, privacy: .public)")
            }
        }
        saveToFile(migrated, at: url)
        return migrated
    }

    private func saveToFile(_ settings: AppSettings, at url: URL) {
        do {
            let dir = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(settings)
            try data.write(to: url, options: .atomic)
        } catch {
            AppLogger.settings.error("Failed to save settings atomically to \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private func quarantineCorruptedFile(at url: URL, reason: Error) {
        let timestamp = Int(Date().timeIntervalSince1970)
        let baseName = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.isEmpty ? "json" : url.pathExtension
        let quarantinedURL = url.deletingLastPathComponent()
            .appendingPathComponent("\(baseName).corrupted.\(timestamp).\(ext)")
        do {
            try FileManager.default.moveItem(at: url, to: quarantinedURL)
            AppLogger.settings.warning("Quarantined corrupted settings to \(quarantinedURL.lastPathComponent, privacy: .public): \(reason.localizedDescription, privacy: .public)")
        } catch {
            AppLogger.settings.error("Failed to quarantine corrupted settings file: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func loadFromUserDefaults() -> AppSettings {
        guard let data = userDefaults.data(forKey: Self.legacySettingsKey) else {
            return .defaultSettings
        }

        do {
            let decoder = JSONDecoder()
            var settings = try decoder.decode(AppSettings.self, from: data)
            settings = migrateIfNeeded(settings)
            return settings
        } catch {
            AppLogger.settings.error("Failed to decode settings from UserDefaults; resetting to defaults: \(error.localizedDescription, privacy: .public)")
            return .defaultSettings
        }
    }

    private func saveToUserDefaults(_ settings: AppSettings) {
        do {
            let encoder = JSONEncoder()
            let data = try encoder.encode(settings)
            userDefaults.set(data, forKey: Self.legacySettingsKey)
        } catch {
            AppLogger.settings.error("Failed to encode settings: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func migrateIfNeeded(_ settings: AppSettings) -> AppSettings {
        var s = settings
        if s.schemaVersion < Defaults.schemaVersion {
            s.schemaVersion = Defaults.schemaVersion
        }
        if s.appProfiles.isEmpty {
            s.appProfiles = [.defaultProfile]
        }
        return s
    }
}
