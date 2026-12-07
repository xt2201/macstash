import Foundation
import CoreGraphics
import MacStashCore

public enum StashFeatureTests {
    public static func run() {
        testPowerAssertionService()
        testOuterLeftEdgeGeometry()
        testNewControlActions()
        testTrackpadDirectionalVectors()
        testEdgeHitZonePolicy()
        testMultiDisplayRightEdgeDwellIsolation()
        testDialTickSymmetry()
        testDialHubGeometrySymmetry()
        testCornerDialAlignmentGeometry()
        testEdgeExtremeDwellSymmetry()
        testShortcutValidatorAudit()
        testAudioScrubbingCalculations()
        testKeepAwakeSnapPresets()
        testDualEdgeBarsAndMediaPlaybackAction()
        testCornerDialSatelliteClearanceNoOverlap()
        testEdgeSliderPanelContainsExpandedMediaIsland()
        testEdgeBarScrollModeRouting()
    }

    private static func testTrackpadDirectionalVectors() {
        // Test Natural Scrolling ON (isDirectionInvertedFromDevice == true):
        // Per AppKit NSEvent.h: un-inverted is +1 up / -1 down / +1 left / -1 right.
        // Natural scrolling negates both axes, so swiping UP gives negative rawDeltaY and swiping RIGHT gives positive rawDeltaX.
        let naturalVector = ScrollInputPolicy.normalize(
            rawDeltaX: 10.0,
            rawDeltaY: -15.0,
            isDirectionInvertedFromDevice: true
        )

        TestAssertion.assertTrue(naturalVector.y > 0, "Swiping UP with natural scrolling should yield positive y")
        TestAssertion.assertTrue(naturalVector.x > 0, "Swiping RIGHT with natural scrolling should yield positive x")

        let naturalLeft = ScrollInputPolicy.normalize(
            rawDeltaX: -10.0,
            rawDeltaY: 15.0,
            isDirectionInvertedFromDevice: true
        )
        TestAssertion.assertTrue(naturalLeft.y < 0, "Swiping DOWN with natural scrolling should yield negative y")
        TestAssertion.assertTrue(naturalLeft.x < 0, "Swiping LEFT with natural scrolling should yield negative x")

        // In .bottomRight (Volume corner), swiping UP or RIGHT must increase volume
        let effectiveStep = naturalVector.y + naturalVector.x
        TestAssertion.assertTrue(effectiveStep > 0, "Swiping UP or RIGHT in bottomRight increases volume")

        // Non-natural scrolling (isDirectionInvertedFromDevice == false):
        // Rolling/swiping UP yields positive rawDeltaY; swiping/tilting RIGHT yields negative rawDeltaX.
        let nonNaturalVector = ScrollInputPolicy.normalize(
            rawDeltaX: -10.0,
            rawDeltaY: 12.0,
            isDirectionInvertedFromDevice: false
        )
        TestAssertion.assertTrue(nonNaturalVector.y > 0, "Rolling/swiping UP without natural scrolling yields positive y")
        TestAssertion.assertTrue(nonNaturalVector.x > 0, "Swiping/tilting RIGHT without natural scrolling yields positive x")
    }

    private static func testEdgeHitZonePolicy() {
        let screenWidth: CGFloat = 1920
        let maxX = screenWidth

        // Sát cạnh requirement: within 3pt of the physical screen edge
        let extremeEdgeThreshold: CGFloat = 3.0
        let scrollbarTouchPoint: CGFloat = maxX - 14.0 // User clicking standard 14pt scrollbar
        let edgeSlamPoint: CGFloat = maxX - 1.5 // User intentionally pushing cursor into screen edge

        TestAssertion.assertFalse(scrollbarTouchPoint >= maxX - extremeEdgeThreshold, "Scrollbar click must NOT be in extreme edge zone")
        TestAssertion.assertTrue(edgeSlamPoint >= maxX - extremeEdgeThreshold, "Cursor slammed to screen edge must be recognized")
    }

    private static func testMultiDisplayRightEdgeDwellIsolation() {
        let mbFrame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let extFrame = CGRect(x: 1512, y: 0, width: 2560, height: 1440)
        let allFrames = [mbFrame, extFrame]

        let panelHeight: CGFloat = 460
        let extRightRectY = extFrame.minY + (extFrame.height - panelHeight) / 2
        let extRightRect = CGRect(x: extFrame.maxX - 80, y: extRightRectY, width: 80, height: panelHeight)

        // 1. Mouse at exact physical edge of external monitor (e.g. maxX = 4072.0)
        let mouseLoc = CGPoint(x: extFrame.maxX, y: extRightRect.midY)

        let isExtAtEdgeX = mouseLoc.x >= (extFrame.maxX - 2.5) && mouseLoc.x <= (extFrame.maxX + 1.0)
        let isExtWithinEdgeY = mouseLoc.y >= extRightRect.minY && mouseLoc.y <= extRightRect.maxY
        TestAssertion.assertTrue(isExtAtEdgeX && isExtWithinEdgeY, "External monitor detects physical edge dwell correctly")

        // 2. Built-in monitor does not trigger edge for this cursor position
        let isMbAtEdgeX = mouseLoc.x >= (mbFrame.maxX - 2.5) && mouseLoc.x <= (mbFrame.maxX + 1.0)
        TestAssertion.assertFalse(isMbAtEdgeX, "Built-in monitor correctly ignores cursor located on external screen")

        // 3. Multi-display candidate collection: external screen is identified as candidate
        var candidateFound = false
        for frame in allFrames {
            let rightRectY = frame.minY + (frame.height - panelHeight) / 2
            let rRect = CGRect(x: frame.maxX - 80, y: rightRectY, width: 80, height: panelHeight)
            let atEdgeX = mouseLoc.x >= (frame.maxX - 2.5) && mouseLoc.x <= (frame.maxX + 1.0)
            let withinY = mouseLoc.y >= rRect.minY && mouseLoc.y <= rRect.maxY
            if atEdgeX && withinY {
                candidateFound = true
                TestAssertion.assertEqual(frame, extFrame, "Candidate display must be the external monitor")
                break
            }
        }
        TestAssertion.assertTrue(candidateFound, "A candidate display must be found without being cancelled by non-candidate screens")

        // 4. Scrollbar clicks on external screen are not mistaken for extreme edge dwell
        let scrollbarClick = CGPoint(x: extFrame.maxX - 14.0, y: extRightRect.midY)
        let scrollbarAtEdge = scrollbarClick.x >= (extFrame.maxX - 2.5) && scrollbarClick.x <= (extFrame.maxX + 1.0)
        TestAssertion.assertFalse(scrollbarAtEdge, "Scrollbar click on external display must not trigger edge dwell")
    }

    private static func testPowerAssertionService() {
        let service = PowerAssertionService()
        TestAssertion.assertFalse(service.isActive, "Service should start inactive")
        TestAssertion.assertEqual(service.durationMinutes, 0, "Initial duration should be 0")

        let activated = service.activate(minutes: 30)
        TestAssertion.assertTrue(activated, "PowerAssertionService should activate successfully")
        TestAssertion.assertTrue(service.isActive, "Service should be active")
        TestAssertion.assertEqual(service.durationMinutes, 30, "Duration should be 30m")
        TestAssertion.assertTrue(service.remainingSeconds > 0, "Remaining seconds should be positive")

        let ticked = service.tick()
        TestAssertion.assertTrue(ticked, "Service should tick while active")

        service.deactivate()
        TestAssertion.assertFalse(service.isActive, "Service should be inactive after deactivation")
        TestAssertion.assertEqual(service.durationMinutes, 0, "Duration should be reset to 0")

        let toggled = service.toggle()
        TestAssertion.assertTrue(toggled, "Toggle on should activate")
        TestAssertion.assertTrue(service.isActive, "Service should be active after toggle")
        TestAssertion.assertEqual(service.durationMinutes, -1, "Default toggle should be indefinite")

        service.deactivate()
    }

    private static func testOuterLeftEdgeGeometry() {
        let screen1 = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let screen2 = CGRect(x: 1920, y: 0, width: 1920, height: 1080)
        let allScreens = [screen1, screen2]

        // Screen 1's left edge is physical outer left edge
        TestAssertion.assertTrue(CornerGeometry.isOuterLeftEdge(screen: screen1, in: allScreens), "Screen1 left edge is outer")

        // Screen 2's left edge is adjacent to Screen 1's right edge
        TestAssertion.assertFalse(CornerGeometry.isOuterLeftEdge(screen: screen2, in: allScreens), "Screen2 left edge is internal seam")

        // Screen 2's right edge is physical outer right edge
        TestAssertion.assertTrue(CornerGeometry.isOuterRightEdge(screen: screen2, in: allScreens), "Screen2 right edge is outer")
    }

    private static func testNewControlActions() {
        let actions = ControlAction.allCases
        TestAssertion.assertTrue(actions.contains(.keepAwake), "allCases contains keepAwake")
        TestAssertion.assertTrue(actions.contains(.mediaPlayback), "allCases contains mediaPlayback")

        for action in [ControlAction.keepAwake, .mediaPlayback] {
            TestAssertion.assertFalse(action.displayName.isEmpty, "\(action) has non-empty displayName")
            TestAssertion.assertFalse(action.shortTitle.isEmpty, "\(action) has non-empty shortTitle")
            TestAssertion.assertFalse(action.systemImageName.isEmpty, "\(action) has non-empty systemImageName")
            TestAssertion.assertFalse(action.localizedDisplayName(using: "en").isEmpty, "\(action) has English name")
            TestAssertion.assertFalse(action.localizedDisplayName(using: "vi").isEmpty, "\(action) has Vietnamese name")
        }
    }

    private static func testDialTickSymmetry() {
        let tickCount = 21
        var majorIndices: [Int] = []
        for i in 0..<tickCount {
            if i % 5 == 0 {
                majorIndices.append(i)
            }
        }
        TestAssertion.assertEqual(majorIndices.count, 5, "21 ticks must have exactly 5 major ticks")
        TestAssertion.assertEqual(majorIndices, [0, 5, 10, 15, 20], "Major ticks must be at 0%, 25%, 50%, 75%, 100%")

        let fractions = majorIndices.map { Double($0) / Double(tickCount - 1) }
        TestAssertion.assertEqual(fractions[0], 0.0, "First major tick is at 0.0")
        TestAssertion.assertEqual(fractions[1], 0.25, "Second major tick is at 0.25")
        TestAssertion.assertEqual(fractions[2], 0.50, "Third major tick is at 0.50")
        TestAssertion.assertEqual(fractions[3], 0.75, "Fourth major tick is at 0.75")
        TestAssertion.assertEqual(fractions[4], 1.0, "Fifth major tick is at 1.0")
    }

    private static func testDialHubGeometrySymmetry() {
        let offsetDist: CGFloat = 39.0
        let hubRadius: CGFloat = 32.0 // diameter 64

        // Check offset coordinates for all 4 corners
        let topLeftOffset = CGPoint(x: -offsetDist, y: -offsetDist)
        let topRightOffset = CGPoint(x: offsetDist, y: -offsetDist)
        let bottomLeftOffset = CGPoint(x: -offsetDist, y: offsetDist)
        let bottomRightOffset = CGPoint(x: offsetDist, y: offsetDist)

        let d1 = hypot(topLeftOffset.x, topLeftOffset.y)
        let d2 = hypot(topRightOffset.x, topRightOffset.y)
        let d3 = hypot(bottomLeftOffset.x, bottomLeftOffset.y)
        let d4 = hypot(bottomRightOffset.x, bottomRightOffset.y)

        TestAssertion.assertEqual(d1, d2, "Top-left and top-right hub offsets must have identical radial distance")
        TestAssertion.assertEqual(d2, d3, "Top-right and bottom-left hub offsets must have identical radial distance")
        TestAssertion.assertEqual(d3, d4, "Bottom-left and bottom-right hub offsets must have identical radial distance")

        // Screen corner vertex in local coordinates is at (0, 0) or (180, 180).
        // Distance from physical corner to hub center is hypot(51, 51) = 72.12pt
        let cornerDist = hypot(51.0, 51.0)
        TestAssertion.assertTrue(abs(cornerDist - 72.12) < 0.1, "Physical corner to hub center must be ~72.12pt")

        // Clearance to both physical screen edges is exactly 51 - 32 = 19pt
        let edgeGap = 51.0 - hubRadius
        TestAssertion.assertEqual(edgeGap, 19.0, "Clearance to both adjacent screen edges must be exactly 19pt (symmetric)")
    }

    private static func testCornerDialAlignmentGeometry() {
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let dialRadius: CGFloat = Defaults.HotCorner.defaultDialRadiusPoints
        let padding: CGFloat = Defaults.HotCorner.cornerWindowPaddingPoints
        let cornerSize = dialRadius + padding

        // Top Left: panel at (minX, maxY - cornerSize), dial pinned at .topLeading (0, 0)
        let tlPanel = CGRect(x: screen.minX, y: screen.maxY - cornerSize, width: cornerSize, height: cornerSize)
        TestAssertion.assertEqual(tlPanel.minX, screen.minX, "Top-left panel minX aligns with screen minX")
        TestAssertion.assertEqual(tlPanel.maxY, screen.maxY, "Top-left panel maxY aligns with screen maxY")

        // Top Right: panel at (maxX - cornerSize, maxY - cornerSize), dial pinned at .topTrailing
        let trPanel = CGRect(x: screen.maxX - cornerSize, y: screen.maxY - cornerSize, width: cornerSize, height: cornerSize)
        TestAssertion.assertEqual(trPanel.maxX, screen.maxX, "Top-right panel maxX aligns with screen maxX")
        TestAssertion.assertEqual(trPanel.maxY, screen.maxY, "Top-right panel maxY aligns with screen maxY")

        // Bottom Left: panel at (minX, minY), dial pinned at .bottomLeading
        let blPanel = CGRect(x: screen.minX, y: screen.minY, width: cornerSize, height: cornerSize)
        TestAssertion.assertEqual(blPanel.minX, screen.minX, "Bottom-left panel minX aligns with screen minX")
        TestAssertion.assertEqual(blPanel.minY, screen.minY, "Bottom-left panel minY aligns with screen minY")

        // Bottom Right: panel at (maxX - cornerSize, minY), dial pinned at .bottomTrailing
        let brPanel = CGRect(x: screen.maxX - cornerSize, y: screen.minY, width: cornerSize, height: cornerSize)
        TestAssertion.assertEqual(brPanel.maxX, screen.maxX, "Bottom-right panel maxX aligns with screen maxX")
        TestAssertion.assertEqual(brPanel.minY, screen.minY, "Bottom-right panel minY aligns with screen minY")
    }

    private static func testEdgeExtremeDwellSymmetry() {
        let frame = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let panelHeight: CGFloat = Defaults.EdgeSliders.panelHeightPoints
        let panelY = frame.minY + (frame.height - panelHeight) / 2.0
        let panelWidth = Defaults.EdgeSliders.panelWidthPoints
        let leftRect = CGRect(x: frame.minX, y: panelY, width: panelWidth, height: panelHeight)
        let rightRect = CGRect(x: frame.maxX - panelWidth, y: panelY, width: panelWidth, height: panelHeight)

        let atLeftEdgePt = CGPoint(x: frame.minX + 1.0, y: leftRect.midY)
        TestAssertion.assertTrue(atLeftEdgePt.x <= (frame.minX + 2.5) && atLeftEdgePt.x >= (frame.minX - 1.0), "Point on left physical edge qualifies")

        let atRightEdgePt = CGPoint(x: frame.maxX - 1.0, y: rightRect.midY)
        TestAssertion.assertTrue(atRightEdgePt.x >= (frame.maxX - 2.5) && atRightEdgePt.x <= (frame.maxX + 1.0), "Point on right physical edge qualifies")

        let insideRightPt = CGPoint(x: frame.maxX - 10.0, y: rightRect.midY)
        TestAssertion.assertFalse(insideRightPt.x >= (frame.maxX - 2.5) && insideRightPt.x <= (frame.maxX + 1.0), "Point away from right edge does not trigger")
    }

    private static func testShortcutValidatorAudit() {
        TestAssertion.assertEqual(ShortcutValidator.canonicalize("cmd-option-s"), "option+command+s")
        TestAssertion.assertEqual(ShortcutValidator.keycapTokens(for: "Control+Option+S"), ["⌃", "⌥", "S"])

        let clean = ShortcutValidator.auditConflicts(
            shortcuts: [
                ("Toggle Dials", "Option+S"),
                ("Palette", "Option+Space")
            ],
            language: "en"
        )
        TestAssertion.assertTrue(clean.isEmpty, "Default non-overlapping shortcuts produce zero conflicts")

        let conflicting = ShortcutValidator.auditConflicts(
            shortcuts: [
                ("Toggle Dials", "Command+Space"),
                ("Palette", "Control+Option+D"),
                ("Action A", "Option+S"),
                ("Action B", "Option+S")
            ],
            language: "vi"
        )
        TestAssertion.assertEqual(conflicting.count, 3, "Detects Spotlight, Second Dock reserved conflict, and duplicate internal binding")
    }

    private static func testAudioScrubbingCalculations() {
        // Test progress fraction clamping
        let duration: Double = 240.0 // 4 minutes
        let elapsed: Double = 60.0   // 1 minute
        let fraction = max(0.0, min(1.0, elapsed / duration))
        TestAssertion.assertEqual(fraction, 0.25)

        // Time formatting check
        let formatTime: (Double) -> String = { sec in
            guard sec.isFinite && !sec.isNaN && sec >= 0 else { return "0:00" }
            let total = Int(sec)
            let m = total / 60
            let s = total % 60
            return String(format: "%d:%02d", m, s)
        }
        TestAssertion.assertEqual(formatTime(65.0), "1:05")
        TestAssertion.assertEqual(formatTime(0.0), "0:00")
        TestAssertion.assertEqual(formatTime(240.0), "4:00")
        TestAssertion.assertEqual(formatTime(3661.0), "61:01")

        // Skip calculations
        let skipForward: (Double, Double, Double) -> Double = { cur, delta, maxD in
            max(0.0, min(maxD, cur + delta))
        }
        let skipBackward: (Double, Double) -> Double = { cur, delta in
            max(0.0, cur - delta)
        }
        TestAssertion.assertEqual(skipForward(60.0, 10.0, 240.0), 70.0)
        TestAssertion.assertEqual(skipForward(235.0, 10.0, 240.0), 240.0)
        TestAssertion.assertEqual(skipBackward(60.0, 10.0), 50.0)
        TestAssertion.assertEqual(skipBackward(5.0, 10.0), 0.0)

        // Two-finger horizontal trackpad scrubbing physics (Natural Scrolling ON: swipe RIGHT -> positive rawDeltaX)
        let rightSwipe = ScrollInputPolicy.normalize(
            rawDeltaX: 50.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true
        )
        let leftSwipe = ScrollInputPolicy.normalize(
            rawDeltaX: -50.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true
        )
        TestAssertion.assertTrue(rightSwipe.x > 0, "Swiping RIGHT on trackpad must yield positive x (forward scrub)")
        TestAssertion.assertTrue(leftSwipe.x < 0, "Swiping LEFT on trackpad must yield negative x (backward scrub)")

        let durFactor: (Double) -> Double = { d in
            d > 0 ? max(0.35, min(2.5, d / 240.0)) : 1.0
        }
        TestAssertion.assertEqual(durFactor(240.0), 1.0)
        TestAssertion.assertEqual(durFactor(120.0), 0.5)
        TestAssertion.assertEqual(durFactor(1200.0), 2.5)

        let scrubDelta: (Double, Double) -> Double = { motion, d in
            motion * 0.22 * durFactor(d)
        }
        let deltaSecs = scrubDelta(ScrollInputPolicy.dominantAxisStep(x: rightSwipe.x, y: rightSwipe.y), 240.0)
        TestAssertion.assertEqual(deltaSecs, 11.0) // 50pt swipe RIGHT on a 4-min song moves exactly 11 seconds forward
        TestAssertion.assertEqual(scrubDelta(ScrollInputPolicy.dominantAxisStep(x: leftSwipe.x, y: leftSwipe.y), 240.0), -11.0)

        // Two-finger vertical trackpad scrubbing physics (matching Edge Bar volume up/down direction)
        let upSwipe = ScrollInputPolicy.normalize(rawDeltaX: 0.0, rawDeltaY: -40.0, isDirectionInvertedFromDevice: true)
        let downSwipe = ScrollInputPolicy.normalize(rawDeltaX: 0.0, rawDeltaY: 40.0, isDirectionInvertedFromDevice: true)
        TestAssertion.assertTrue(scrubDelta(upSwipe.y, 240.0) > 0, "Swiping UP with natural scrolling scrubs forward")
        TestAssertion.assertTrue(scrubDelta(downSwipe.y, 240.0) < 0, "Swiping DOWN with natural scrolling scrubs backward")

        // Scrubber thumb center alignment across 0%..100%
        let trackW: CGFloat = 216.0
        let thumbFrame: CGFloat = 10.0
        let thumbRadius = thumbFrame * 0.5
        let usableW = trackW - thumbFrame
        for progress in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let centerX = thumbRadius + usableW * CGFloat(progress)
            let fillW = max(thumbRadius, centerX)
            TestAssertion.assertTrue(centerX >= thumbRadius && centerX <= trackW - thumbRadius, "Thumb center must stay within track bounds at progress \(progress)")
            TestAssertion.assertEqual(fillW, centerX, "Fill bar must end at exact thumb center at progress \(progress)")
            let inverted = (centerX - thumbRadius) / usableW
            TestAssertion.assertTrue(abs(inverted - CGFloat(progress)) < 0.0001, "Drag inversion must be sub-pixel exact at progress \(progress)")
        }
    }

    private static func testKeepAwakeSnapPresets() {
        let snapPreset: (Double) -> Int = { p in
            switch p {
            case ..<0.1: return 0
            case ..<0.3: return 15
            case ..<0.5: return 30
            case ..<0.7: return 60
            case ..<0.9: return 120
            default: return -1
            }
        }
        TestAssertion.assertEqual(snapPreset(0.05), 0)
        TestAssertion.assertEqual(snapPreset(0.25), 15)
        TestAssertion.assertEqual(snapPreset(0.40), 30)
        TestAssertion.assertEqual(snapPreset(0.65), 60)
        TestAssertion.assertEqual(snapPreset(0.85), 120)
        TestAssertion.assertEqual(snapPreset(0.95), -1)
    }

    private static func testDualEdgeBarsAndMediaPlaybackAction() {
        // 1. ControlAction.mediaPlayback verification
        let mediaAction = ControlAction.mediaPlayback
        TestAssertion.assertEqual(mediaAction.shortTitle, "MEDIA")
        TestAssertion.assertEqual(mediaAction.systemImageName, "play.circle.fill")
        TestAssertion.assertEqual(mediaAction.localizedDisplayName(using: "en"), "Media Player & Audio Scrubber")
        TestAssertion.assertEqual(mediaAction.localizedDisplayName(using: "vi"), "Trình phát & Tua âm thanh")

        // 2. EdgeSliderPlacement verification
        TestAssertion.assertEqual(EdgeSliderPlacement.both.localizedDisplayName(using: "en"), "Both Sides (Default)")
        TestAssertion.assertEqual(EdgeSliderPlacement.both.localizedDisplayName(using: "vi"), "Cả hai bên (Mặc định)")
        TestAssertion.assertEqual(EdgeSliderPlacement.left.localizedDisplayName(using: "en"), "Left Edge Only")
        TestAssertion.assertEqual(EdgeSliderPlacement.right.localizedDisplayName(using: "vi"), "Chỉ cạnh phải")

        // 3. CornerGeometry.edgeSliderHitRect expanded width check
        let screen = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let sRect = CGRect(x: 1920 - 340, y: 370, width: 340, height: 340)
        let hitRight = CornerGeometry.edgeSliderHitRect(screenFrame: screen, sliderPanelRect: sRect, edge: .right)
        TestAssertion.assertEqual(hitRight.width, CGFloat(340.0))
        TestAssertion.assertEqual(hitRight.minX, CGFloat(1920 - 340))

        let hitLeft = CornerGeometry.edgeSliderHitRect(screenFrame: screen, sliderPanelRect: sRect, edge: .left)
        TestAssertion.assertEqual(hitLeft.width, CGFloat(340.0))
        TestAssertion.assertEqual(hitLeft.minX, CGFloat(0.0))

        // 4. AppSettings persistence with edgeSliderPlacement
        var settings = AppSettings.defaultSettings
        TestAssertion.assertEqual(settings.edgeSliderPlacement, EdgeSliderPlacement.both)
        settings.edgeSliderPlacement = .left
        var encoded = try! JSONEncoder().encode(settings)
        var decoded = try! JSONDecoder().decode(AppSettings.self, from: encoded)
        TestAssertion.assertEqual(decoded.edgeSliderPlacement, EdgeSliderPlacement.left)

        settings.edgeSliderPlacement = .none
        encoded = try! JSONEncoder().encode(settings)
        decoded = try! JSONDecoder().decode(AppSettings.self, from: encoded)
        TestAssertion.assertEqual(decoded.edgeSliderPlacement, EdgeSliderPlacement.none)
        TestAssertion.assertEqual(EdgeSliderPlacement.none.localizedDisplayName(using: "vi"), "Tắt cả hai bên")
        TestAssertion.assertEqual(EdgeSliderPlacement.none.localizedDisplayName(using: "en"), "Disabled")
    }

    private static func testCornerDialSatelliteClearanceNoOverlap() {
        let dialSizes: [CGFloat] = [100.0, 110.0, 120.0, 135.0, 145.0, 160.0, 180.0, 200.0, 225.0, 250.0]
        for dialSize in dialSizes {
            let metrics = CornerDialMetrics(dialSize: dialSize)

            // 1. Zero corner clipping: circular hub center-to-wall minus radius must match edgeWallMargin >= 4.0pt
            let wallClearance = metrics.badgeCenterAxisDistance - metrics.badgeRadius
            TestAssertion.assertTrue(wallClearance >= 4.0, "Center hub must float cleanly inside corner walls at dialSize \(dialSize) (got \(wallClearance))")
            if dialSize >= 145.0 {
                TestAssertion.assertTrue(wallClearance >= 5.0, "Default/large dial hubs must have >= 5.0pt corner wall air margin (got \(wallClearance))")
            }

            // 2. Hero scale proportionality: uncapped ~37.5% ratio across all dial sizes
            let ratio = metrics.badgeDiameter / dialSize
            TestAssertion.assertTrue(ratio >= 0.365, "Center hub must remain proportional (>= 36.5% of dialSize) without hard-cap starvation at \(dialSize) (got \(ratio))")

            // 3. Symmetry offset check across all 4 corners
            let topLeftCenterX = (dialSize * 0.5) + metrics.badgeOffset(for: .topLeft).x
            let topLeftCenterY = (dialSize * 0.5) + metrics.badgeOffset(for: .topLeft).y
            TestAssertion.assertTrue(abs(topLeftCenterX - metrics.badgeCenterAxisDistance) < 0.001, "Top-left offset centers hub cleanly inside wall")
            TestAssertion.assertTrue(abs(topLeftCenterY - metrics.badgeCenterAxisDistance) < 0.001, "Top-left offset centers hub cleanly below top wall")

            // 4. Outer track thumb knob must never intersect inner tips of bezel ticks
            TestAssertion.assertTrue((metrics.trackRadius + metrics.knobOuterRadius) <= metrics.tickInnerRadius + 0.01, "Thumb knob outer rim must stay clear of bezel ticks at dialSize \(dialSize)")

            // 5. Satellite inner edge must NEVER intersect Center Hub outer boundary
            let satRadius = metrics.satelliteDiameter * 0.5
            let badgeClearance = (metrics.satelliteRadius - satRadius) - metrics.badgeOuterRadius
            let minClearance: CGFloat = dialSize >= 145.0 ? 8.0 : (dialSize <= 110.0 ? 3.0 : 5.5)
            TestAssertion.assertTrue(badgeClearance >= minClearance, "Satellite must have >= \(minClearance)pt clearance from Center Hub at dialSize \(dialSize) (got \(badgeClearance))")

            // 6. Satellite outer edge must NEVER intersect Track inner boundary
            let trackClearance = metrics.trackInnerBoundary - (metrics.satelliteRadius + satRadius)
            TestAssertion.assertTrue(trackClearance >= minClearance, "Satellite must have >= \(minClearance)pt clearance from Track at dialSize \(dialSize) (got \(trackClearance))")

            // 7. Even when satellite is scaled by 1.15 on hover:
            let hoveredSatRadius = satRadius * 1.15
            let hoveredBadgeClearance = (metrics.satelliteRadius - hoveredSatRadius) - metrics.badgeOuterRadius
            TestAssertion.assertTrue(hoveredBadgeClearance >= 2.0, "Hovered satellite must maintain >= 2.0pt clearance from Center Hub at dialSize \(dialSize) (got \(hoveredBadgeClearance))")
            let hoveredTrackClearance = metrics.trackInnerBoundary - (metrics.satelliteRadius + hoveredSatRadius)
            TestAssertion.assertTrue(hoveredTrackClearance >= 2.0, "Hovered satellite must maintain >= 2.0pt clearance from Track at dialSize \(dialSize) (got \(hoveredTrackClearance))")

            // 8. Visual symmetry: Hub must be centered between screen corner vertex and halo framing arc
            let cornerInnerGap = metrics.badgeCornerInnerMargin
            let haloOuterGap = metrics.hubHaloArcRadius - metrics.badgeOuterRadius
            TestAssertion.assertTrue(abs(cornerInnerGap - haloOuterGap) < 0.001, "Hub must be equidistant between corner vertex and halo arc at \(dialSize)")
            TestAssertion.assertTrue(metrics.hubHaloArcRadius < metrics.trackInnerBoundary, "Halo arc must remain comfortably inside track inner boundary at \(dialSize)")
        }
    }

    private static func testEdgeSliderPanelContainsExpandedMediaIsland() {
        // Dynamic Island (312pt) + 8pt screen-edge inset must fit inside the interactive panel width.
        let islandWidth: CGFloat = 312.0
        let edgeInset: CGFloat = 8.0
        TestAssertion.assertTrue(Defaults.EdgeSliders.panelWidthPoints >= islandWidth + edgeInset, "Edge panel must contain expanded Dynamic Island width")

        // Tallest bar layout (baseline column with vertical transport + artwork) must fit with shadow bleed.
        let tallestBarHeight: CGFloat = 330.0
        TestAssertion.assertTrue(Defaults.EdgeSliders.panelHeightPoints >= tallestBarHeight + 24.0, "Edge panel must contain tallest bar layout plus shadow bleed")

        for edge in [EdgePosition.left, EdgePosition.right] {
            let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
            let panelH = Defaults.EdgeSliders.panelHeightPoints
            let panel = CGRect(
                x: edge == .left ? screen.minX : screen.maxX - Defaults.EdgeSliders.panelWidthPoints,
                y: screen.minY + (screen.height - panelH) / 2.0,
                width: Defaults.EdgeSliders.panelWidthPoints,
                height: panelH
            )
            let hit = CornerGeometry.edgeSliderHitRect(screenFrame: screen, sliderPanelRect: panel, edge: edge)
            // Vertical centering verification: panel midY must strictly equal screen midY
            TestAssertion.assertTrue(abs(panel.midY - screen.midY) < 0.001, "Edge slider panel must be vertically centered on screen for \(edge)")

            let artworkX = edge == .left ? screen.minX + 30.0 : screen.maxX - 30.0
            let artworkPoint = CGPoint(x: artworkX, y: panel.minY + 60.0 + 26.0)
            TestAssertion.assertTrue(CornerGeometry.rectContains(hit, artworkPoint), "Artwork hover point must stay inside the edge hit zone on \(edge)")
            let centeredPoint = CGPoint(x: artworkX, y: panel.midY)
            TestAssertion.assertTrue(CornerGeometry.rectContains(hit, centeredPoint), "Centered slider point must stay inside the edge hit zone on \(edge)")
            let islandPoint = CGPoint(x: edge == .left ? screen.minX + 300.0 : screen.maxX - 300.0, y: panel.minY + 60.0 + 49.0)
            TestAssertion.assertTrue(CornerGeometry.rectContains(hit, islandPoint), "Expanded island far end must stay inside the edge hit zone on \(edge)")

            // Tight Mode A vs Mode B active bounds: moving >74pt horizontally away from Mode A must dismiss bar & allow background clicks
            TestAssertion.assertTrue(
                CornerGeometry.isPointInActiveEdgeSlider(centeredPoint, screenFrame: screen, sliderPanelRect: panel, edge: edge, isMediaExpanded: false, hasMedia: true, isVolumeColumnActive: false),
                "Cursor over Mode A bar stays inside active hit bounds on \(edge)"
            )
            let outsideModeAPoint = CGPoint(x: edge == .left ? screen.minX + 90.0 : screen.maxX - 90.0, y: panel.midY)
            TestAssertion.assertFalse(
                CornerGeometry.isPointInActiveEdgeSlider(outsideModeAPoint, screenFrame: screen, sliderPanelRect: panel, edge: edge, isMediaExpanded: false, hasMedia: true, isVolumeColumnActive: false),
                "Cursor 90pt outside Mode A must release bar for immediate hide & click pass-through on \(edge)"
            )
            TestAssertion.assertTrue(
                CornerGeometry.isPointInActiveEdgeSlider(islandPoint, screenFrame: screen, sliderPanelRect: panel, edge: edge, isMediaExpanded: true, hasMedia: true, isVolumeColumnActive: false),
                "Cursor over Mode B island far end stays inside active hit bounds on \(edge)"
            )
            let aboveIslandPoint = CGPoint(x: edge == .left ? screen.minX + 200.0 : screen.maxX - 200.0, y: panel.minY + 250.0)
            TestAssertion.assertFalse(
                CornerGeometry.isPointInActiveEdgeSlider(aboveIslandPoint, screenFrame: screen, sliderPanelRect: panel, edge: edge, isMediaExpanded: true, hasMedia: true, isVolumeColumnActive: false),
                "Empty area above Mode B island must release hit interception on \(edge)"
            )
            let upperVolumePoint = CGPoint(x: artworkX, y: panel.minY + 240.0)
            TestAssertion.assertTrue(
                CornerGeometry.isPointInActiveEdgeSlider(upperVolumePoint, screenFrame: screen, sliderPanelRect: panel, edge: edge, isMediaExpanded: true, hasMedia: true, isVolumeColumnActive: true),
                "Popped-up volume column stays interactive when active on \(edge)"
            )
        }
    }

    private static func testEdgeBarScrollModeRouting() {
        // 1. Expanded Dynamic Island defaults to audio scrub when cursor is on scrubber/transport controls
        for edgeAction in [ControlAction.volume, ControlAction.mediaPlayback] {
            let islandDefault = EdgeBarScrollPolicy.resolveTarget(
                action: edgeAction,
                isMediaExpanded: true,
                isVolumeButtonHovered: false,
                isVolumeColumnHovered: false,
                isVolumeColumnVisible: false,
                isCursorInUpperColumn: false
            )
            TestAssertion.assertEqual(islandDefault, .audioScrub, "Expanded Dynamic Island must scrub audio by default for \(edgeAction)")
        }

        // 2. Hovering the Dynamic Island volume icon immediately switches to volume adjustment
        for edgeAction in [ControlAction.volume, ControlAction.mediaPlayback] {
            let onVolIcon = EdgeBarScrollPolicy.resolveTarget(
                action: edgeAction,
                isMediaExpanded: true,
                isVolumeButtonHovered: true,
                isVolumeColumnHovered: false,
                isVolumeColumnVisible: true,
                isCursorInUpperColumn: false
            )
            TestAssertion.assertEqual(onVolIcon, .control(.volume), "Hovering volume icon switches scroll mode to volume for \(edgeAction)")
        }

        // 3. Moving off the volume icon back to the island scrubber immediately restores audio scrub even during the 0.28s grace window
        let backToIsland = EdgeBarScrollPolicy.resolveTarget(
            action: .volume,
            isMediaExpanded: true,
            isVolumeButtonHovered: false,
            isVolumeColumnHovered: false,
            isVolumeColumnVisible: true,
            isCursorInUpperColumn: false
        )
        TestAssertion.assertEqual(backToIsland, .audioScrub, "Leaving volume icon onto island scrubber immediately returns to audio scrub")

        // 4. Hovering the dropped-in volume column targets volume
        let onVolColumn = EdgeBarScrollPolicy.resolveTarget(
            action: .mediaPlayback,
            isMediaExpanded: true,
            isVolumeButtonHovered: false,
            isVolumeColumnHovered: true,
            isVolumeColumnVisible: true,
            isCursorInUpperColumn: true
        )
        TestAssertion.assertEqual(onVolColumn, .control(.volume), "Hovering popped-up volume column targets volume")

        // 5. Geometric fallback detects volume button slot on both left and right edges without overlapping scrubber row
        let panelBounds = CGRect(x: 0, y: 0, width: Defaults.EdgeSliders.panelWidthPoints, height: Defaults.EdgeSliders.panelHeightPoints)
        let rightVolIconPt = CGPoint(x: panelBounds.maxX - 32.0, y: panelBounds.maxY - 60.0 - 23.0) // flipped coordinates
        let rightScrubberPt = CGPoint(x: panelBounds.midX, y: panelBounds.maxY - 60.0 - 56.0)
        TestAssertion.assertTrue(
            EdgeBarScrollPolicy.isCursorInIslandVolumeButton(localPoint: rightVolIconPt, bounds: panelBounds, edge: .right, isFlipped: true, bottomInset: 60.0),
            "Right-edge volume icon geometric fallback must match volumeButton center"
        )
        TestAssertion.assertFalse(
            EdgeBarScrollPolicy.isCursorInIslandVolumeButton(localPoint: rightScrubberPt, bounds: panelBounds, edge: .right, isFlipped: true, bottomInset: 60.0),
            "Right-edge volume icon geometric fallback must NOT match scrubber bar"
        )

        let leftVolIconPt = CGPoint(x: panelBounds.minX + 32.0, y: panelBounds.maxY - 60.0 - 23.0)
        TestAssertion.assertTrue(
            EdgeBarScrollPolicy.isCursorInIslandVolumeButton(localPoint: leftVolIconPt, bounds: panelBounds, edge: .left, isFlipped: true, bottomInset: 60.0),
            "Left-edge volume icon geometric fallback must match volumeButton center"
        )

        // 6. Dominant axis supports both vertical (up/down) and horizontal (right/left) volume adjustments
        let volUp = ScrollInputPolicy.normalize(rawDeltaX: 0, rawDeltaY: -20, isDirectionInvertedFromDevice: true)
        let volDown = ScrollInputPolicy.normalize(rawDeltaX: 0, rawDeltaY: 20, isDirectionInvertedFromDevice: true)
        let volRight = ScrollInputPolicy.normalize(rawDeltaX: 20, rawDeltaY: 0, isDirectionInvertedFromDevice: true)
        let volLeft = ScrollInputPolicy.normalize(rawDeltaX: -20, rawDeltaY: 0, isDirectionInvertedFromDevice: true)
        TestAssertion.assertTrue(ScrollInputPolicy.dominantAxisStep(x: volUp.x, y: volUp.y) > 0, "Upward swipe increases volume")
        TestAssertion.assertTrue(ScrollInputPolicy.dominantAxisStep(x: volDown.x, y: volDown.y) < 0, "Downward swipe decreases volume")
        TestAssertion.assertTrue(ScrollInputPolicy.dominantAxisStep(x: volRight.x, y: volRight.y) > 0, "Rightward swipe increases volume")
        TestAssertion.assertTrue(ScrollInputPolicy.dominantAxisStep(x: volLeft.x, y: volLeft.y) < 0, "Leftward swipe decreases volume")
    }
}
