import Foundation
import MacStashCore

enum AuditRegressionTests {
    static func run() {
        testStashItemFileURLValidation()
        testLocalizationSystemLanguageClearsAppleLanguages()
        testStashShelfStorageQuarantinesCorruptJSON()
    }

    private static func testStashItemFileURLValidation() {
        let webItem = StashItem(
            title: "Example",
            itemType: .url,
            sourceURL: URL(string: "https://example.com/")
        )
        TestAssertion.assertFalse(
            webItem.isExistingFile,
            "Web URL https://example.com/ must not be treated as an existing local file"
        )

        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacStashAuditTest-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let localFile = tmpDir.appendingPathComponent("sample.txt")
            try Data("hello".utf8).write(to: localFile)
            let fileItem = StashItem(
                title: "sample.txt",
                itemType: .file,
                sourceURL: localFile
            )
            TestAssertion.assertTrue(
                fileItem.isExistingFile,
                "Existing local file URL should return true for isExistingFile"
            )
            try? FileManager.default.removeItem(at: tmpDir)
        } catch {
            TestAssertion.assertTrue(false, "Failed to set up temp file test: \(error.localizedDescription)")
        }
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

    private static func testStashShelfStorageQuarantinesCorruptJSON() {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacStashCorruptTest-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let jsonURL = tmpDir.appendingPathComponent("stash_items.json")
            try Data("{not valid json".utf8).write(to: jsonURL)

            let storage = StashShelfStorage(fileURL: jsonURL)
            let loaded = storage.load()
            TestAssertion.assertTrue(loaded.isEmpty, "Corrupt stash_items.json returns empty array")
            TestAssertion.assertFalse(
                FileManager.default.fileExists(atPath: jsonURL.path),
                "Original corrupt stash_items.json should be moved to quarantine"
            )

            let contents = try FileManager.default.contentsOfDirectory(atPath: tmpDir.path)
            let hasQuarantined = contents.contains { $0.hasPrefix("stash_items.corrupted.") && $0.hasSuffix(".json") }
            TestAssertion.assertTrue(hasQuarantined, "Quarantined stash_items.corrupted.<ts>.json file must exist")

            try? FileManager.default.removeItem(at: tmpDir)
        } catch {
            TestAssertion.assertTrue(false, "Corrupt quarantine test setup failed: \(error.localizedDescription)")
        }
    }
}
