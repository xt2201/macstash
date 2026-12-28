import Foundation
import CoreGraphics
import MacStashCore

public enum SettingsPersistenceTests {
    public static func run() {
        testSerializationRoundtrip()
        testExportAndImportJSON()
        testCorruptedJSONRejection()
        testAtomicFileStorageRoundtrip()
        testCorruptedFileQuarantine()
        testLegacyUserDefaultsMigrationToFile()
    }

    private static func testSerializationRoundtrip() {
        var settings = AppSettings.defaultSettings
        TestAssertion.assertEqual(settings.onlyOuterCorners, false)
        TestAssertion.assertEqual(settings.scrollAdjustmentEnabled, true)
        TestAssertion.assertEqual(settings.edgeBarShowMediaControls, true)
        TestAssertion.assertEqual(settings.edgeBarVisualizerEnabled, true)
        TestAssertion.assertEqual(settings.cornerDisplayTarget, .builtIn)
        TestAssertion.assertEqual(settings.edgeSliderPosition, .right)
        TestAssertion.assertEqual(settings.secondDockShortcut, Defaults.SecondDock.defaultShortcut)
        settings.cornerSensitivityPoints = 12.0
        settings.cornerDwellDelaySeconds = 0.35
        settings.isSoundEnabled = false
        settings.onlyOuterCorners = true
        settings.scrollAdjustmentEnabled = false
        settings.edgeBarShowMediaControls = false
        settings.edgeBarVisualizerEnabled = false
        settings.cornerDisplayTarget = .external
        settings.edgeSliderPosition = .left
        settings.secondDockShortcut = "Control+Option+S"

        let suiteName = "com.macstash.test.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            TestAssertion.assertTrue(false, "UserDefaults suite creation failed")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let service = SettingsPersistenceService(userDefaults: defaults)
        service.saveSettings(settings)

        let loaded = service.loadSettings()
        TestAssertion.assertEqual(loaded.cornerSensitivityPoints, CGFloat(12.0))
        TestAssertion.assertEqual(loaded.cornerDwellDelaySeconds, TimeInterval(0.35))
        TestAssertion.assertEqual(loaded.isSoundEnabled, false)
        TestAssertion.assertEqual(loaded.onlyOuterCorners, true)
        TestAssertion.assertEqual(loaded.scrollAdjustmentEnabled, false)
        TestAssertion.assertEqual(loaded.edgeBarShowMediaControls, false)
        TestAssertion.assertEqual(loaded.edgeBarVisualizerEnabled, false)
        TestAssertion.assertEqual(loaded.cornerDisplayTarget, .external)
        TestAssertion.assertEqual(loaded.edgeSliderPosition, .left)
        TestAssertion.assertEqual(loaded.secondDockShortcut, "Control+Option+S")
    }

    private static func testExportAndImportJSON() {
        var settings = AppSettings.defaultSettings
        settings.excludedBundleIDs = ["com.apple.dt.Xcode", "com.google.Chrome"]
        settings.secondDockShortcut = "Option+D"
        var customProfile = AppProfile(
            name: "Xcode",
            bundleIdentifier: "com.apple.dt.Xcode",
            leftEdgeAction: .keyboardBrightness,
            rightEdgeAction: .brightness
        )
        customProfile.cornerActions[.topLeft] = .keepAwake
        settings.appProfiles = [.defaultProfile, customProfile]

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("macstash-exp-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let service = SettingsPersistenceService(storageURL: tempDir.appendingPathComponent("settings.json"))
        do {
            let data = try service.exportJSON(settings: settings)
            TestAssertion.assertFalse(data.isEmpty)

            let imported = try service.importJSON(data: data)
            TestAssertion.assertEqual(imported.excludedBundleIDs, ["com.apple.dt.Xcode", "com.google.Chrome"])
            TestAssertion.assertEqual(imported.secondDockShortcut, "Option+D")
            TestAssertion.assertEqual(imported.appProfiles.count, 2)
            TestAssertion.assertEqual(imported.appProfiles[1].leftEdgeAction, .keyboardBrightness)
            TestAssertion.assertEqual(imported.appProfiles[1].rightEdgeAction, .brightness)
            TestAssertion.assertEqual(imported.appProfiles[1].cornerActions[.topLeft], .keepAwake)
        } catch {
            TestAssertion.assertTrue(false, "Export/Import failed: \(error.localizedDescription)")
        }
    }

    private static func testCorruptedJSONRejection() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("macstash-rej-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let service = SettingsPersistenceService(storageURL: tempDir.appendingPathComponent("settings.json"))
        let corruptedData = Data("invalid json content".utf8)
        TestAssertion.assertThrows({
            try service.importJSON(data: corruptedData)
        })
    }

    private static func testAtomicFileStorageRoundtrip() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("macstash-file-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("settings.json")

        let service = SettingsPersistenceService(storageURL: fileURL)
        var settings = AppSettings.defaultSettings
        settings.dialRadiusPoints = 180.0
        settings.debugLoggingEnabled = true
        service.saveSettings(settings)

        TestAssertion.assertTrue(FileManager.default.fileExists(atPath: fileURL.path), "Atomic file created at storageURL")
        let loaded = service.loadSettings()
        TestAssertion.assertEqual(loaded.dialRadiusPoints, CGFloat(180.0))
        TestAssertion.assertEqual(loaded.debugLoggingEnabled, true)
    }

    private static func testCorruptedFileQuarantine() {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("macstash-corrupt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        let fileURL = tempDir.appendingPathComponent("settings.json")
        try? Data("{ not valid json".utf8).write(to: fileURL)

        let service = SettingsPersistenceService(storageURL: fileURL)
        let recovered = service.loadSettings()
        TestAssertion.assertEqual(recovered.schemaVersion, Defaults.schemaVersion)

        let contents = (try? FileManager.default.contentsOfDirectory(atPath: tempDir.path)) ?? []
        let hasQuarantined = contents.contains { $0.contains(".corrupted.") && $0.hasSuffix(".json") }
        TestAssertion.assertTrue(hasQuarantined, "Corrupted settings file must be quarantined with .corrupted.<timestamp>.json suffix")
    }

    private static func testLegacyUserDefaultsMigrationToFile() {
        let suiteName = "com.macstash.migrate.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            TestAssertion.assertTrue(false, "UserDefaults suite creation failed")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var legacySettings = AppSettings.defaultSettings
        legacySettings.language = "vi"
        let legacyProfile = AppProfile(name: "Figma", bundleIdentifier: "com.figma.Desktop", leftEdgeAction: .volume, rightEdgeAction: .brightness)
        if let settingsData = try? JSONEncoder().encode(legacySettings) {
            defaults.set(settingsData, forKey: "com.macstash.settings.v1")
        }
        if let profilesData = try? JSONEncoder().encode([AppProfile.defaultProfile, legacyProfile]) {
            defaults.set(profilesData, forKey: "stash_appProfiles")
        }

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("macstash-mig-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("settings.json")

        let service = SettingsPersistenceService(userDefaults: defaults, storageURL: fileURL)
        let migrated = service.loadSettings()
        TestAssertion.assertEqual(migrated.language, "vi")
        TestAssertion.assertEqual(migrated.appProfiles.count, 2)
        TestAssertion.assertEqual(migrated.appProfiles[1].bundleIdentifier, "com.figma.Desktop")
        TestAssertion.assertTrue(FileManager.default.fileExists(atPath: fileURL.path), "Migration writes atomic settings file")
    }
}
