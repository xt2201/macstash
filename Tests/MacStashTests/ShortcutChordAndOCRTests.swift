import Foundation
import MacStashCore

public enum ShortcutChordAndOCRTests {
    public static func run() {
        testShortcutChordParsing()
        testModifierOnlyDetection()
        testTransientFileFiltering()
        testOCRReadingOrderSorting()
    }

    private static func testShortcutChordParsing() {
        let optS = ShortcutChord.parse("Option+S")
        TestAssertion.assertTrue(optS != nil, "Option+S parses into a ShortcutChord")
        TestAssertion.assertEqual(optS?.keyCode, 1, "S maps to Carbon virtual keyCode 1")
        TestAssertion.assertEqual(optS?.carbonModifiers, ShortcutChord.carbonOptionKey, "Option maps to carbonOptionKey")
        TestAssertion.assertEqual(optS?.canonicalString, "option+s", "Canonical string matches")

        let ctrlOptD = ShortcutChord.parse("Control+Option+D")
        TestAssertion.assertEqual(ctrlOptD?.keyCode, 2, "D maps to keyCode 2")
        TestAssertion.assertEqual(
            ctrlOptD?.carbonModifiers,
            ShortcutChord.carbonControlKey | ShortcutChord.carbonOptionKey,
            "Control+Option bitwise modifiers match"
        )

        let cmdShiftSpace = ShortcutChord.parse("⌘⇧Space")
        TestAssertion.assertEqual(cmdShiftSpace?.keyCode, 49, "Space maps to keyCode 49")
        TestAssertion.assertEqual(
            cmdShiftSpace?.carbonModifiers,
            ShortcutChord.carbonCmdKey | ShortcutChord.carbonShiftKey,
            "Cmd+Shift bitwise modifiers match"
        )

        let f5 = ShortcutChord.parse("Command+F5")
        TestAssertion.assertEqual(f5?.keyCode, 96, "F5 maps to keyCode 96")

        TestAssertion.assertTrue(ShortcutChord.parse("") == nil, "Empty shortcut returns nil")
        TestAssertion.assertTrue(ShortcutChord.parse("Control+Option") == nil, "Modifier-only shortcut returns nil")
        TestAssertion.assertTrue(ShortcutChord.parse("Option+UnknownKey") == nil, "Unknown key returns nil")
    }

    private static func testModifierOnlyDetection() {
        TestAssertion.assertTrue(ShortcutChord.isModifierOnly("Control+Option"), "Control+Option is modifier-only")
        TestAssertion.assertTrue(ShortcutChord.isModifierOnly("⌘⌥"), "⌘⌥ is modifier-only")
        TestAssertion.assertFalse(ShortcutChord.isModifierOnly("Option+S"), "Option+S is not modifier-only")
        TestAssertion.assertFalse(ShortcutChord.isModifierOnly(""), "Empty string is not modifier-only")
    }

    private static func testTransientFileFiltering() {
        TestAssertion.assertTrue(ScreenshotOCRPolicy.isTransientFileName(".Screenshot 2026-12-29.png"), "Hidden dotfile screenshot is transient")
        TestAssertion.assertTrue(ScreenshotOCRPolicy.isTransientFileName("capture.tmp"), ".tmp is transient")
        TestAssertion.assertTrue(ScreenshotOCRPolicy.isTransientFileName("video.crdownload"), ".crdownload is transient")
        TestAssertion.assertTrue(ScreenshotOCRPolicy.isTransientFileName("~$document.png"), "~$ temp prefix is transient")
        TestAssertion.assertFalse(ScreenshotOCRPolicy.isTransientFileName("Screenshot 2026-12-29 at 08.00.00.png"), "Normal screenshot is not transient")
        TestAssertion.assertFalse(ScreenshotOCRPolicy.isTransientFileName("Screen Recording.mov"), "Normal screen recording is not transient")
    }

    private static func testOCRReadingOrderSorting() {
        // Vision coordinates: bottom-left origin, higher midY = higher on screen
        let scrambled: [OCRTextBlock] = [
            OCRTextBlock(text: "World", minX: 0.35, midY: 0.80, height: 0.04),
            OCRTextBlock(text: "Line2", minX: 0.10, midY: 0.60, height: 0.04),
            OCRTextBlock(text: "Hello", minX: 0.10, midY: 0.81, height: 0.04),
            OCRTextBlock(text: "End", minX: 0.45, midY: 0.59, height: 0.04),
            OCRTextBlock(text: "   ", minX: 0.20, midY: 0.90, height: 0.04)
        ]

        let sorted = ScreenshotOCRPolicy.sortInReadingOrder(scrambled)
        TestAssertion.assertEqual(sorted.count, 2, "Blocks cluster cleanly into 2 visual rows")
        TestAssertion.assertEqual(sorted[0], "Hello World", "Top row sorts left-to-right")
        TestAssertion.assertEqual(sorted[1], "Line2 End", "Second row sorts left-to-right")
    }
}
