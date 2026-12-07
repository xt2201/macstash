import Foundation
import MacStashCore

enum AuditRegressionTests {
    static func run() {
        testLocalizationSystemLanguageClearsAppleLanguages()
        testLegacyControlActionDecodesToNone()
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
}
