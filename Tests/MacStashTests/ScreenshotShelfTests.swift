import Foundation
import CoreGraphics
import MacStashCore

enum ScreenshotShelfTests {
    static func run() {
        testFolderResolver()
        testFilterPolicyAndFormatting()
        testGeometryClampingAndPlacement()
        testSettingsBackwardCompatibilityRoundtrip()
        testOCRLanguageResolutionPolicy()
    }

    private static func testFolderResolver() {
        let home = "/Users/tester"
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveSystemScreencapturePath(suiteLocation: nil, homeDirectory: home),
            "/Users/tester/Desktop",
            "Nil screencapture location falls back to ~/Desktop"
        )
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveSystemScreencapturePath(suiteLocation: "   ", homeDirectory: home),
            "/Users/tester/Desktop",
            "Blank screencapture location falls back to ~/Desktop"
        )
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveSystemScreencapturePath(suiteLocation: "~/Pictures/Screenshots/", homeDirectory: home),
            "/Users/tester/Pictures/Screenshots",
            "Tilde screencapture location expands and trims trailing slash"
        )

        var cfg = ScreenshotShelfConfig(useSystemScreencaptureFolder: true, customFolderPath: "/tmp/custom")
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveActiveFolder(config: cfg, systemLocation: "~/Captures", homeDirectory: home),
            .systemScreencapture("/Users/tester/Captures"),
            "System mode uses com.apple.screencapture location"
        )

        cfg.useSystemScreencaptureFolder = false
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveActiveFolder(config: cfg, systemLocation: "~/Captures", homeDirectory: home),
            .custom("/tmp/custom"),
            "Custom mode overrides system screencapture folder"
        )

        cfg.customFolderPath = "   "
        TestAssertion.assertEqual(
            ScreenshotFolderResolver.resolveActiveFolder(config: cfg, systemLocation: nil, homeDirectory: home),
            .systemScreencapture("/Users/tester/Desktop"),
            "Empty custom folder falls back to system location"
        )
    }

    private static func testFilterPolicyAndFormatting() {
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: "Shot.PNG"), .image, "Recognizes uppercase PNG")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: "clip.heic"), .image, "Recognizes HEIC")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: "Recording.mov"), .video, "Recognizes MOV video")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: "demo.mp4"), .video, "Recognizes MP4 video")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: ".DS_Store"), nil, "Ignores hidden files")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: ".Screenshot.png.icloud"), nil, "Ignores iCloud placeholders")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.mediaKind(forFileName: "notes.txt"), nil, "Ignores non-media files")

        let now = Date()
        let imgOld = ScreenshotMediaItem(
            url: URL(fileURLWithPath: "/tmp/a.png"),
            kind: .image,
            fileSizeBytes: 1024,
            createdAt: now.addingTimeInterval(-300),
            modifiedAt: now.addingTimeInterval(-300)
        )
        let vidNew = ScreenshotMediaItem(
            url: URL(fileURLWithPath: "/tmp/b.mov"),
            kind: .video,
            fileSizeBytes: 2_097_152,
            createdAt: now.addingTimeInterval(-10),
            modifiedAt: now.addingTimeInterval(-10)
        )
        let imgMid = ScreenshotMediaItem(
            url: URL(fileURLWithPath: "/tmp/c.jpg"),
            kind: .image,
            fileSizeBytes: 512,
            createdAt: now.addingTimeInterval(-60),
            modifiedAt: now.addingTimeInterval(-60)
        )

        let pinnedSorted = ScreenshotShelfFilterPolicy.filterAndSort(
            items: [imgOld, vidNew, imgMid],
            mode: .all,
            pinnedPaths: [imgOld.id],
            maxItems: 10
        )
        TestAssertion.assertEqual(pinnedSorted.map(\.id), [imgOld.id, vidNew.id, imgMid.id], "Pinned item sorts first, then newest modified")

        let videosOnly = ScreenshotShelfFilterPolicy.filterAndSort(
            items: [imgOld, vidNew, imgMid],
            mode: .videos,
            pinnedPaths: [imgOld.id],
            maxItems: 10
        )
        TestAssertion.assertEqual(videosOnly.map(\.id), [vidNew.id], "Videos filter returns only video items")

        let capped = ScreenshotShelfFilterPolicy.filterAndSort(
            items: [imgOld, vidNew, imgMid],
            mode: .all,
            pinnedPaths: [],
            maxItems: 2
        )
        TestAssertion.assertEqual(capped.count, 2, "Respects maxItems limit")

        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatDuration(5.4), "0:05", "Formats seconds")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatDuration(83), "1:23", "Formats minutes and seconds")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatDuration(3725), "1:02:05", "Formats hours")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatFileSize(500), "500 B", "Formats bytes")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatFileSize(2048), "2 KB", "Formats kilobytes")
        TestAssertion.assertEqual(ScreenshotShelfFilterPolicy.formatFileSize(2_621_440), "2.5 MB", "Formats megabytes")
    }

    private static func testGeometryClampingAndPlacement() {
        let secondaryScreen = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let shelfSize = CGSize(width: 584, height: 178)

        let originLeft = ScreenshotShelfGeometry.clampedShelfOrigin(
            anchorPoint: CGPoint(x: -1915, y: 500),
            panelSize: shelfSize,
            visibleFrame: secondaryScreen,
            margin: 12
        )
        TestAssertion.assertEqual(originLeft.x, -1908, "Clamps left edge on secondary negative-coordinate display")
        TestAssertion.assertTrue(originLeft.y >= secondaryScreen.minY + 12, "Clamps bottom margin")

        let nearTopShelf = CGRect(x: 400, y: 800, width: 584, height: 178)
        let vis = CGRect(x: 0, y: 25, width: 1440, height: 875)
        let preview = ScreenshotShelfGeometry.previewFrame(
            relativeTo: nearTopShelf,
            previewSize: CGSize(width: 380, height: 280),
            visibleFrame: vis
        )
        TestAssertion.assertTrue(preview.maxY <= nearTopShelf.minY, "Flips preview below shelf when top space is insufficient")
        TestAssertion.assertTrue(preview.minY >= vis.minY + 12, "Clamps flipped preview inside bottom margin")

        let leftPeek = ScreenshotShelfGeometry.edgePeekFrame(
            edge: .left,
            panelSize: CGSize(width: 244, height: 74),
            visibleFrame: vis
        )
        TestAssertion.assertEqual(leftPeek.minX, vis.minX + 14, "Left edge peek aligns to left inset")
    }

    private static func testSettingsBackwardCompatibilityRoundtrip() {
        let legacyJSON = """
        {
            "schemaVersion": 1,
            "isEnabled": true,
            "globalToggleDialsShortcut": "Option+D",
            "cursorPaletteShortcut": "Option+Space"
        }
        """
        do {
            let decoded = try JSONDecoder().decode(AppSettings.self, from: Data(legacyJSON.utf8))
            TestAssertion.assertEqual(decoded.isScreenshotShelfEnabled, true, "Legacy JSON defaults isScreenshotShelfEnabled to true")
            TestAssertion.assertEqual(decoded.screenshotShelfShortcut, "Option+S", "Legacy JSON defaults screenshotShelfShortcut to Option+S")
            TestAssertion.assertEqual(decoded.screenshotShelfConfig.autoPeekOnNewCapture, true, "Legacy JSON defaults autoPeekOnNewCapture to true")
            TestAssertion.assertEqual(decoded.cursorPaletteShortcut, "Option+Space", "Legacy JSON preserves cursorPaletteShortcut")
        } catch {
            TestAssertion.assertTrue(false, "Legacy AppSettings decode failed: \(error.localizedDescription)")
        }

        var updated = AppSettings.defaultSettings
        updated.screenshotShelfShortcut = "Command+Shift+S"
        updated.screenshotShelfConfig.useSystemScreencaptureFolder = false
        updated.screenshotShelfConfig.customFolderPath = "/tmp/shots"
        updated.screenshotShelfConfig.layoutMode = .grid
        updated.screenshotShelfConfig.pinnedFilePaths = ["/tmp/shots/a.png"]

        do {
            let data = try JSONEncoder().encode(updated)
            let roundtrip = try JSONDecoder().decode(AppSettings.self, from: data)
            TestAssertion.assertEqual(roundtrip.screenshotShelfShortcut, "Command+Shift+S", "Roundtrips screenshotShelfShortcut")
            TestAssertion.assertEqual(roundtrip.screenshotShelfConfig, updated.screenshotShelfConfig, "Roundtrips screenshotShelfConfig")
        } catch {
            TestAssertion.assertTrue(false, "ScreenshotShelf AppSettings roundtrip failed: \(error.localizedDescription)")
        }
    }

    private static func testOCRLanguageResolutionPolicy() {
        let supported = ["en-US", "fr-FR", "de-DE", "zh-Hans", "vi-VN", "ja-JP"]
        let resolvedDefault = ScreenshotOCRPolicy.resolveRecognitionLanguages(
            preferredLanguages: ["en-US", "vi-VN"],
            supportedLanguages: supported
        )
        TestAssertion.assertEqual(resolvedDefault, ["en-US", "vi-VN"], "Resolves explicit EN + VI without sweeping all scripts")

        let resolvedWithExtra = ScreenshotOCRPolicy.resolveRecognitionLanguages(
            preferredLanguages: ["ja-JP", "fr-FR"],
            supportedLanguages: supported
        )
        TestAssertion.assertEqual(resolvedWithExtra, ["en-US", "vi-VN", "ja-JP"], "Caps recognition languages to max 3")

        let resolvedPrefix = ScreenshotOCRPolicy.resolveRecognitionLanguages(
            preferredLanguages: ["fr"],
            supportedLanguages: ["en-US", "fr-FR"]
        )
        TestAssertion.assertEqual(resolvedPrefix, ["en-US", "fr-FR"], "Matches prefix fallback for user locale")

        let resolvedEmpty = ScreenshotOCRPolicy.resolveRecognitionLanguages(
            preferredLanguages: ["en-US"],
            supportedLanguages: []
        )
        TestAssertion.assertTrue(resolvedEmpty.isEmpty, "Returns empty when no supported languages reported")
    }
}
