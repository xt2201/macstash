import Foundation
import MacStashCore

enum AuditRegressionTests {
    static func run() {
        testLocalizationSystemLanguageClearsAppleLanguages()
        testLegacyControlActionDecodesToNone()
        testInfoPlistPrivacyDescriptionsPresent()
        testPowerSourcePolicyAndKeepAwakeModes()
        testScrollInputHorizontalProgressPolicy()
        testStatusItemClickPolicy()
        testPmsetOutputParser()
    }

    private static func testLocalizationSystemLanguageClearsAppleLanguages() {
        let loc = LocalizationService()
        loc.setLanguage(.vietnamese)
        TestAssertion.assertEqual(
            UserDefaults.standard.stringArray(forKey: "AppleLanguages"),
            ["vi"],
            "Setting explicit Vietnamese language updates AppleLanguages"
        )

        loc.setLanguage(.system)
        TestAssertion.assertTrue(
            UserDefaults.standard.stringArray(forKey: "AppleLanguages") != ["vi"],
            "Setting language to .system removes explicit AppleLanguages override"
        )
    }

    private static func testLegacyControlActionDecodesToNone() {
        let json = #"["stashShelf", "scratchpad", "volume"]"#
        let decoded = try? JSONDecoder().decode([ControlAction].self, from: Data(json.utf8))
        TestAssertion.assertEqual(decoded, [.none, .none, .volume], "Legacy shelf/scratchpad actions decode to .none")
    }

    private static func testInfoPlistPrivacyDescriptionsPresent() {
        let infoPlistURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Scripts/Info.plist")
        guard let xml = try? String(contentsOf: infoPlistURL, encoding: .utf8) else {
            TestAssertion.assertTrue(false, "Scripts/Info.plist should be readable from repo root")
            return
        }
        let requiredKeys = [
            "NSCalendarsFullAccessUsageDescription",
            "NSCalendarsUsageDescription",
            "NSRemindersFullAccessUsageDescription",
            "NSRemindersUsageDescription",
            "NSLocationWhenInUseUsageDescription",
            "NSLocationUsageDescription"
        ]
        for key in requiredKeys {
            TestAssertion.assertTrue(xml.contains("<key>\(key)</key>"), "Scripts/Info.plist contains TCC key '\(key)'")
        }
    }

    private static func testPowerSourcePolicyAndKeepAwakeModes() {
        TestAssertion.assertTrue(
            PowerSourcePolicy.shouldAutoDeactivate(isActive: true, isConnectedToAC: false, batteryPercent: 18, batteryCutoffPercent: 20),
            "Should auto-deactivate Keep Awake when battery drops below cutoff on battery power"
        )
        TestAssertion.assertFalse(
            PowerSourcePolicy.shouldAutoDeactivate(isActive: true, isConnectedToAC: true, batteryPercent: 18, batteryCutoffPercent: 20),
            "Should NOT auto-deactivate Keep Awake while connected to AC power"
        )
        TestAssertion.assertFalse(
            PowerSourcePolicy.shouldAutoDeactivate(isActive: true, isConnectedToAC: false, batteryPercent: 15, batteryCutoffPercent: 0),
            "Should NOT auto-deactivate when battery cutoff protection is disabled (0)"
        )
        TestAssertion.assertTrue(
            PowerSourcePolicy.shouldAutoActivate(isConnectedToAC: true, autoOnACPower: true, hasExternalDisplay: false, autoOnExternalDisplay: false),
            "AC trigger activates Keep Awake when plugged in"
        )
        TestAssertion.assertTrue(
            PowerSourcePolicy.shouldAutoActivate(isConnectedToAC: false, autoOnACPower: false, hasExternalDisplay: true, autoOnExternalDisplay: true),
            "External display trigger activates Keep Awake when secondary screen is connected"
        )

        let service = PowerAssertionService()
        let sysOk = service.activate(minutes: 15, sleepMode: .systemOnly)
        TestAssertion.assertTrue(sysOk, "PowerAssertionService should activate in systemOnly mode")
        TestAssertion.assertEqual(service.sleepMode, .systemOnly, "Service stores active sleepMode")

        let restoredOk = service.activate(until: Date().addingTimeInterval(300), sleepMode: .displayAndSystem)
        TestAssertion.assertTrue(restoredOk, "PowerAssertionService should restore session targeting deadline")
        TestAssertion.assertTrue(service.remainingSeconds > 200, "Restored deadline keeps remaining countdown")
        service.deactivate()
        TestAssertion.assertFalse(service.isActive, "Deactivating clears Keep Awake active flag")
    }

    private static func testScrollInputHorizontalProgressPolicy() {
        // Vertical-dominant scroll should yield nil so ScrollViews keep scrolling vertically
        let vertical = ScrollInputPolicy.adjustedHorizontalProgress(
            current: 0.5,
            rawDeltaX: 2.0,
            rawDeltaY: 14.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            trackWidth: 180.0
        )
        TestAssertion.assertTrue(vertical == nil, "Vertical-dominant scroll yields nil for horizontal slider")

        // Rightward swipe on Natural Scrolling ON increases value
        let increased = ScrollInputPolicy.adjustedHorizontalProgress(
            current: 0.5,
            rawDeltaX: 30.0,
            rawDeltaY: 1.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            trackWidth: 180.0
        )
        TestAssertion.assertTrue((increased ?? 0.0) > 0.5, "Horizontal swipe right increases slider progress")

        // Clamping at bounds 0.0...1.0
        let upper = ScrollInputPolicy.adjustedHorizontalProgress(
            current: 0.98,
            rawDeltaX: 500.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            trackWidth: 180.0
        )
        TestAssertion.assertEqual(upper, 1.0, "Horizontal slider clamps upper bound at 1.0")

        let lower = ScrollInputPolicy.adjustedHorizontalProgress(
            current: 0.02,
            rawDeltaX: -500.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            trackWidth: 180.0
        )
        TestAssertion.assertEqual(lower, 0.0, "Horizontal slider clamps lower bound at 0.0")
    }

    private static func testStatusItemClickPolicy() {
        // Two-finger/right-click toggles Keep Awake directly regardless of popover state or bounce
        TestAssertion.assertEqual(
            StatusItemClickPolicy.resolve(isSecondaryClick: true, isPopoverShown: false, secondsSincePopoverClosed: 0.01),
            .toggleKeepAwake,
            "Secondary click toggles Keep Awake directly even within close bounce window"
        )
        TestAssertion.assertEqual(
            StatusItemClickPolicy.resolve(isSecondaryClick: true, isPopoverShown: true, secondsSincePopoverClosed: 5.0),
            .toggleKeepAwake,
            "Secondary click toggles Keep Awake directly while popover is shown"
        )

        // Primary click opens cleanly outside bounce window
        TestAssertion.assertEqual(
            StatusItemClickPolicy.resolve(isSecondaryClick: false, isPopoverShown: false, secondsSincePopoverClosed: 0.5),
            .openPopover,
            "Primary click opens popover when previously closed"
        )

        // Primary click inside transient close bounce (< 0.15s) does not flicker reopen
        TestAssertion.assertEqual(
            StatusItemClickPolicy.resolve(isSecondaryClick: false, isPopoverShown: false, secondsSincePopoverClosed: 0.05),
            .ignoreBounce,
            "Primary click within transient close bounce window ignores reopen"
        )

        // Primary click when popover still shown closes popover
        TestAssertion.assertEqual(
            StatusItemClickPolicy.resolve(isSecondaryClick: false, isPopoverShown: true, secondsSincePopoverClosed: 5.0),
            .closePopover,
            "Primary click while popover shown closes popover"
        )
    }

    private static func testPmsetOutputParser() {
        let enabledOutput = """
        System-wide power settings:
        Currently in use:
         standby              1
         SleepDisabled        1
         hibernatemode        3
        """
        TestAssertion.assertTrue(
            PmsetOutputParser.isSleepDisabled(fromPmsetOutput: enabledOutput),
            "Detects SleepDisabled = 1 from pmset -g"
        )

        let disabledOutput = """
        Currently in use:
         SleepDisabled        0
         sleep                1
        """
        TestAssertion.assertFalse(
            PmsetOutputParser.isSleepDisabled(fromPmsetOutput: disabledOutput),
            "Detects SleepDisabled = 0 from pmset -g"
        )
    }
}
