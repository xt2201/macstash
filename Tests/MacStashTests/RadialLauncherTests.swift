import Foundation
import CoreGraphics
import MacStashCore

enum RadialLauncherTests {
    static func run() {
        testSlotAnglesAndCenters()
        testDeadZoneAndPolarHitTesting()
        testMultiMonitorClampedOrigin()
        testMinimumSlotClearance()
        testLetterKeyMatching()
        testModifierOnlyShortcutFormatting()
        testStorageRoundtripAndCorruptQuarantine()
    }

    private static func testSlotAnglesAndCenters() {
        let top = RadialWheelGeometry.slotCenter(index: 0, count: 4, ringRadius: 100)
        TestAssertion.assertTrue(abs(top.x) < 0.001, "Slot 0 must be centered at x = 0")
        TestAssertion.assertTrue(abs(top.y - (-100)) < 0.001, "Slot 0 must be at 12 o'clock (y = -100)")

        let right = RadialWheelGeometry.slotCenter(index: 1, count: 4, ringRadius: 100)
        TestAssertion.assertTrue(abs(right.x - 100) < 0.001, "Slot 1 of 4 must be at 3 o'clock (x = 100)")
        TestAssertion.assertTrue(abs(right.y) < 0.001, "Slot 1 of 4 must be at y = 0")
    }

    private static func testDeadZoneAndPolarHitTesting() {
        // Inside dead-zone returns nil
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: 10, y: -10), count: 6, deadZoneRadius: 36),
            nil,
            "Cursor inside dead-zone returns nil"
        )

        // Outer flick straight up -> slot 0
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: 0, y: -250), count: 6, deadZoneRadius: 36),
            0,
            "Outer flick straight up selects slot 0"
        )

        // Outer flick straight right -> slot 1 of 4
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: 300, y: 0), count: 4, deadZoneRadius: 36),
            1,
            "Outer flick straight right selects slot 1 of 4"
        )

        // Outer flick straight down -> slot 2 of 4
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: 0, y: 300), count: 4, deadZoneRadius: 36),
            2,
            "Outer flick straight down selects slot 2 of 4"
        )

        // Outer flick straight left -> slot 3 of 4
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: -300, y: 0), count: 4, deadZoneRadius: 36),
            3,
            "Outer flick straight left selects slot 3 of 4"
        )

        // Empty items returns nil
        TestAssertion.assertEqual(
            RadialWheelGeometry.selectedSlotIndex(cursorOffset: CGPoint(x: 100, y: 100), count: 0, deadZoneRadius: 36),
            nil,
            "Empty items returns nil"
        )
    }

    private static func testMultiMonitorClampedOrigin() {
        let vis = CGRect(x: 1512, y: 25, width: 2560, height: 1415)
        let topLeftOrigin = RadialWheelGeometry.clampedWheelOrigin(
            anchorCenter: CGPoint(x: 1515, y: 1435),
            wheelDiameter: 300,
            visibleFrame: vis,
            margin: 12
        )
        TestAssertion.assertEqual(topLeftOrigin.x, 1524, "Clamped X respects left visibleFrame + margin")
        TestAssertion.assertEqual(topLeftOrigin.y, vis.maxY - 300 - 12, "Clamped Y respects top visibleFrame - diameter - margin")
    }

    private static func testMinimumSlotClearance() {
        let clearance = RadialWheelGeometry.minimumSlotClearance(count: 8, ringRadius: 112, iconSize: 38)
        TestAssertion.assertTrue(clearance > 10.0, "8 slots at default radius have positive clearance (\(clearance))")
    }

    private static func testLetterKeyMatching() {
        let items = [
            RadialLauncherItem(kind: .app, path: "/Applications/Safari.app", displayName: "Safari", customShortcutKey: "W"),
            RadialLauncherItem(kind: .app, path: "/System/Applications/Terminal.app", displayName: "Terminal"),
            RadialLauncherItem(kind: .app, path: "/System/Applications/Notes.app", displayName: "Notes")
        ]

        TestAssertion.assertEqual(RadialWheelGeometry.matchLetterKey("w", items: items), 0, "Custom shortcut key matches case-insensitively")
        TestAssertion.assertEqual(RadialWheelGeometry.matchLetterKey("t", items: items), 1, "Prefix fallback matches Terminal")
        TestAssertion.assertEqual(RadialWheelGeometry.matchLetterKey("n", items: items), 2, "Prefix fallback matches Notes")
        TestAssertion.assertEqual(RadialWheelGeometry.matchLetterKey("z", items: items), nil, "Unmatched letter returns nil")
    }

    private static func testModifierOnlyShortcutFormatting() {
        TestAssertion.assertEqual(Defaults.RadialLauncher.defaultShortcut, "Control+Option", "Default shortcut is Control+Option")
        TestAssertion.assertEqual(ShortcutValidator.canonicalize("Control+Option"), "control+option", "Canonicalizes modifier-only shortcut")
        TestAssertion.assertEqual(ShortcutValidator.keycapTokens(for: "Control+Option"), ["⌃", "⌥"], "Formats modifier-only keycap tokens")
        let conflicts = ShortcutValidator.auditConflicts(
            shortcuts: [("App Launcher", Defaults.RadialLauncher.defaultShortcut)],
            language: "en"
        )
        TestAssertion.assertTrue(conflicts.isEmpty, "Control+Option has zero reserved conflicts")
    }

    private static func testStorageRoundtripAndCorruptQuarantine() {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacStashRadialTests-\(UUID().uuidString)", isDirectory: true)
        let jsonURL = tmpDir.appendingPathComponent("radial_launcher.json")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let storage = RadialLauncherStorage(fileURL: jsonURL)
        let config = RadialLauncherConfig(
            placement: .screenCenter,
            triggerStyle: .holdAndRelease,
            defaultMode: .runningApps,
            wheelRadiusPoints: 160,
            iconSizePoints: 42,
            deadZoneRadiusPoints: 40,
            items: [
                RadialLauncherItem(kind: .app, path: "/Applications/Safari.app", bundleIdentifier: "com.apple.Safari", displayName: "Safari", launchBehavior: .hideOthers)
            ]
        )
        storage.save(config)
        let loaded = storage.load()
        TestAssertion.assertEqual(loaded, config, "RadialLauncherConfig atomic save/load roundtrip matches")

        // Export / Import roundtrip
        if let data = try? storage.exportJSONData(from: config),
           let imported = try? storage.importJSONData(data) {
            TestAssertion.assertEqual(imported, config, "JSON export/import roundtrip matches")
        } else {
            TestAssertion.assertTrue(false, "JSON export/import failed")
        }

        // Corrupt quarantine
        do {
            try Data("{invalid json".utf8).write(to: jsonURL)
            let fallback = storage.load()
            TestAssertion.assertTrue(fallback.items.isEmpty, "Corrupt radial_launcher.json returns default empty config")
            let contents = try FileManager.default.contentsOfDirectory(atPath: tmpDir.path)
            let hasQuarantine = contents.contains { $0.hasPrefix("radial_launcher.corrupted.") && $0.hasSuffix(".json") }
            TestAssertion.assertTrue(hasQuarantine, "Corrupt radial_launcher.json is quarantined")
        } catch {
            TestAssertion.assertTrue(false, "Corrupt quarantine test failed: \(error.localizedDescription)")
        }
    }
}
