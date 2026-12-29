import Foundation
import CoreGraphics
import MacStashCore

public enum CornerQuickHubPolicyTests {
    public static func run() {
        testPrimaryClickBehaviors()
        testQuickHubKindMapping()
        testAudioDeviceClassification()
        testPanelFrameClampingAllCorners()
        testCenterBadgeHitDetection()
    }

    private static func testPrimaryClickBehaviors() {
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .volume),
            .toggleMute,
            "Volume center badge tap toggles mute/unmute immediately"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .brightness),
            .toggleBlackout,
            "Brightness center badge toggles full display blackout"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .mediaPlayback),
            .togglePlayPause,
            "Media corner center badge toggles play/pause immediately"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .timer),
            .togglePomodoro,
            "Timer corner center badge toggles Pomodoro"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .keepAwake),
            .toggleKeepAwake,
            "Keep Awake corner center badge toggles Keep Awake"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .keyboardBrightness),
            .toggleKeyboardBacklight,
            "Keyboard corner center badge toggles backlight"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.primaryClickBehavior(for: .none),
            .none,
            "None action yields no behavior"
        )
    }

    private static func testQuickHubKindMapping() {
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .volume), .audio, "Volume maps to .audio hub")
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .mediaPlayback), .audio, "Media maps to .audio hub")
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .brightness), .display, "Brightness maps to .display hub")
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .timer), .timer, "Timer maps to .timer hub")
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .keepAwake), .keepAwake, "KeepAwake maps to .keepAwake hub")
        TestAssertion.assertEqual(CornerQuickHubPolicy.quickHubKind(for: .keyboardBrightness), .keyboard, "Keyboard maps to .keyboard hub")
        TestAssertion.assertTrue(CornerQuickHubPolicy.quickHubKind(for: .none) == nil, "None maps to nil hub")
    }

    private static func testAudioDeviceClassification() {
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "AirPods Pro", transportType: CornerQuickHubPolicy.transportBluetooth),
            .airPods,
            "AirPods recognized as .airPods"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "Sony WH-1000XM5", transportType: CornerQuickHubPolicy.transportBluetooth),
            .headphones,
            "Sony WH headphones recognized as .headphones"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "JBL Charge 5", transportType: CornerQuickHubPolicy.transportBluetooth),
            .bluetooth,
            "Bluetooth speaker recognized as .bluetooth"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "MacBook Pro Speakers", transportType: CornerQuickHubPolicy.transportBuiltIn),
            .builtIn,
            "Built-in speakers recognized as .builtIn"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "LG UltraFine", transportType: CornerQuickHubPolicy.transportDisplayPort),
            .display,
            "DisplayPort audio recognized as .display"
        )
        TestAssertion.assertEqual(
            CornerQuickHubPolicy.classifyAudioDevice(name: "BlackHole 2ch", transportType: CornerQuickHubPolicy.transportVirtual),
            .virtual,
            "Virtual device recognized as .virtual"
        )
        TestAssertion.assertTrue(
            AudioDeviceCategory.airPods.sortPriority < AudioDeviceCategory.builtIn.sortPriority,
            "AirPods sort above built-in speakers"
        )
        TestAssertion.assertTrue(
            AudioDeviceCategory.builtIn.sortPriority < AudioDeviceCategory.virtual.sortPriority,
            "Built-in speakers sort above virtual devices"
        )
    }

    private static func testPanelFrameClampingAllCorners() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let visible = CGRect(x: 0, y: 48, width: 1440, height: 828)
        let panelSize = CGSize(width: 314, height: 320)

        for corner in CornerPosition.allCases {
            let rect = CornerQuickHubPolicy.panelFrame(
                corner: corner,
                dialSize: 165,
                panelSize: panelSize,
                screenFrame: screen,
                visibleFrame: visible,
                edgeMargin: 8,
                dialGap: 8
            )
            TestAssertion.assertTrue(
                rect.minX >= visible.minX + 8 - 0.01 && rect.maxX <= visible.maxX - 8 + 0.01,
                "Quick hub X stays inside visibleFrame for \(corner.rawValue)"
            )
            TestAssertion.assertTrue(
                rect.minY >= visible.minY + 8 - 0.01 && rect.maxY <= visible.maxY - 8 + 0.01,
                "Quick hub Y stays inside visibleFrame for \(corner.rawValue)"
            )

            // Verify zero overlap with the quarter-circle corner dial
            let dialSize: CGFloat = 165
            let vertexX: CGFloat = (corner == .bottomLeft || corner == .topLeft) ? screen.minX : screen.maxX
            let nearestX = (corner == .bottomLeft || corner == .topLeft) ? rect.minX : (vertexX - rect.maxX) + vertexX
            TestAssertion.assertTrue(
                abs(nearestX - vertexX) >= dialSize + 7.9,
                "Quick hub stays horizontally clear of corner dial for \(corner.rawValue)"
            )
        }

        // Narrow screen fallback: vertical clearance prevents clamping back onto the corner dial
        let narrowScreen = CGRect(x: 0, y: 0, width: 520, height: 800)
        let narrowVisible = CGRect(x: 0, y: 40, width: 520, height: 736)
        let narrowRect = CornerQuickHubPolicy.panelFrame(
            corner: .bottomLeft,
            dialSize: 220,
            panelSize: panelSize,
            screenFrame: narrowScreen,
            visibleFrame: narrowVisible,
            edgeMargin: 10,
            dialGap: 10
        )
        TestAssertion.assertTrue(
            narrowRect.minY >= narrowScreen.minY + 220 + 9.9,
            "Narrow display stacks Quick Hub vertically clear of large corner dial"
        )
    }

    private static func testCenterBadgeHitDetection() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let dialSize: CGFloat = 160
        let metrics = CornerDialMetrics(dialSize: dialSize)
        let axis = metrics.badgeCenterAxisDistance

        TestAssertion.assertTrue(
            CornerQuickHubPolicy.isPointInCenterBadge(
                point: CGPoint(x: axis, y: axis),
                corner: .bottomLeft,
                screenFrame: screen,
                dialSize: dialSize
            ),
            "Exact center of bottomLeft badge hits"
        )
        TestAssertion.assertFalse(
            CornerQuickHubPolicy.isPointInCenterBadge(
                point: CGPoint(x: 300, y: 300),
                corner: .bottomLeft,
                screenFrame: screen,
                dialSize: dialSize
            ),
            "Far point outside bottomLeft badge misses"
        )
        TestAssertion.assertTrue(
            CornerQuickHubPolicy.isPointInCenterBadge(
                point: CGPoint(x: 1440 - axis, y: 900 - axis),
                corner: .topRight,
                screenFrame: screen,
                dialSize: dialSize
            ),
            "Exact center of topRight badge hits"
        )
    }
}
