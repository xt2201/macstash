import Foundation
import MacStashCore

public enum TrackpadPadTests {
    public static func run() {
        testZoneLayoutHitTesting()
        testZoneLayoutHysteresisAndNormalization()
        testStateMachineButtonTapAndDragCancel()
        testStateMachineSlidersRelativeAndAbsolute()
        testStateMachineBottomBarSteps()
        testStateMachineStrokeDrawing()
        testStateMachineShortcutPreservationAndDisarm()
        testStateMachineMultiFingerAndReset()
        testUnistrokeRecognizerDefaultsAndInvariance()
        testUnistrokeRecognizerRejectionsAndPerformance()
        testProfileResolutionAndSettingsPersistence()
    }

    private static func makeFrame(
        contacts: [(Int32, TrackpadTouchState, Double, Double)],
        timestamp: Double = 1.0
    ) -> TrackpadFrame {
        let items = contacts.map { id, state, x, y in
            TrackpadContact(
                id: id,
                state: state,
                position: TrackpadPoint(x: x, y: y),
                timestamp: timestamp
            )
        }
        return TrackpadFrame(deviceID: 1, isBuiltIn: true, timestamp: timestamp, contacts: items)
    }

    private static func testZoneLayoutHitTesting() {
        let layout = TrackpadZoneLayout()

        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.15, y: 0.90), buttonCount: 3),
            .topButton(index: 0),
            "Top-left strip maps to button 0"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.50, y: 0.90), buttonCount: 3),
            .topButton(index: 1),
            "Top-center strip maps to button 1"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.85, y: 0.90), buttonCount: 3),
            .topButton(index: 2),
            "Top-right strip maps to button 2"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.08, y: 0.50), buttonCount: 3),
            .leftSlider,
            "Left edge band maps to leftSlider"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.92, y: 0.50), buttonCount: 3),
            .rightSlider,
            "Right edge band maps to rightSlider"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.50, y: 0.08), buttonCount: 3),
            .bottomBar,
            "Bottom strip maps to bottomBar"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.50, y: 0.50), buttonCount: 3),
            .centerCanvas,
            "Center region maps to centerCanvas"
        )
        TestAssertion.assertEqual(
            layout.zone(at: TrackpadPoint(x: 0.005, y: 0.50), buttonCount: 3),
            .deadZone,
            "Outer rim falls in deadZone"
        )
    }

    private static func testZoneLayoutHysteresisAndNormalization() {
        let layout = TrackpadZoneLayout()
        // Slightly right of leftSliderRect.maxX (0.175) should stay locked within hysteresis (0.025)
        let edgePoint = TrackpadPoint(x: layout.leftSliderRect.maxX + 0.015, y: 0.50)
        TestAssertion.assertEqual(
            layout.zone(at: edgePoint, buttonCount: 3, lockedZone: .leftSlider),
            .leftSlider,
            "Hysteresis keeps leftSlider locked just across boundary"
        )
        TestAssertion.assertEqual(
            layout.zone(at: edgePoint, buttonCount: 3, lockedZone: nil),
            .centerCanvas,
            "Without lock, same point resolves to centerCanvas"
        )

        TestAssertion.assertEqual(
            layout.normalizedVerticalValue(forY: layout.leftSliderRect.minY),
            0.0,
            "Bottom of vertical slider normalizes to 0.0"
        )
        TestAssertion.assertEqual(
            layout.normalizedVerticalValue(forY: layout.leftSliderRect.maxY),
            1.0,
            "Top of vertical slider normalizes to 1.0"
        )
        TestAssertion.assertEqual(
            layout.normalizedHorizontalValue(forX: layout.bottomBarRect.minX),
            0.0,
            "Left edge of bottom bar normalizes to 0.0"
        )
        TestAssertion.assertEqual(
            layout.normalizedHorizontalValue(forX: layout.bottomBarRect.maxX),
            1.0,
            "Right edge of bottom bar normalizes to 1.0"
        )
    }

    private static func testStateMachineButtonTapAndDragCancel() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()

        let armEffects = sm.handle(
            .modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 10.0),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        TestAssertion.assertTrue(armEffects.contains(.hudVisibilityChanged(true)), "Holding modifier shows HUD")

        let downEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(1, .makeTouch, 0.50, 0.90)]),
                uptime: 10.05,
                currentLeftValue: 0.5,
                currentRightValue: 0.5,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        TestAssertion.assertTrue(downEffects.contains(.pointerSuppressionChanged(true)), "Touching button suppresses pointer")
        TestAssertion.assertTrue(downEffects.contains(.highlightZone(.topButton(index: 1))), "Button 1 highlighted")

        let upEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: []),
                uptime: 10.20,
                currentLeftValue: 0.5,
                currentRightValue: 0.5,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        TestAssertion.assertTrue(upEffects.contains(.triggerButton(index: 1)), "Quick lift triggers button 1")
        TestAssertion.assertTrue(upEffects.contains(.hapticConfirm), "Button trigger emits hapticConfirm")

        // Dragging away before lifting must cancel the button press
        _ = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(2, .makeTouch, 0.50, 0.90)]),
                uptime: 11.0,
                currentLeftValue: 0.5,
                currentRightValue: 0.5,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        let dragCancelEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(2, .touching, 0.50, 0.65)]),
                uptime: 11.05,
                currentLeftValue: 0.5,
                currentRightValue: 0.5,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        TestAssertion.assertFalse(dragCancelEffects.contains(.triggerButton(index: 1)), "Drag off cancels button tap")
    }

    private static func testStateMachineSlidersRelativeAndAbsolute() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()
        _ = sm.handle(.modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 1.0), layout: layout, buttonCount: 3, sliderMode: .relative)

        // Touch left slider at y=0.50 while brightness is 0.40 -> should not jump!
        let touchEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(1, .makeTouch, 0.08, 0.50)]),
                uptime: 1.02,
                currentLeftValue: 0.40,
                currentRightValue: 0.50,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        let jumped = touchEffects.contains {
            if case .updateLeftSlider = $0 { return true }
            return false
        }
        TestAssertion.assertFalse(jumped, "Relative slider does not jump on initial touchdown")

        let slideEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(1, .touching, 0.08, 0.60)]),
                uptime: 1.05,
                currentLeftValue: 0.40,
                currentRightValue: 0.50,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .relative
        )
        var updatedVal: Double?
        for e in slideEffects {
            if case .updateLeftSlider(let v) = e { updatedVal = v }
        }
        TestAssertion.assertTrue((updatedVal ?? 0) > 0.52 && (updatedVal ?? 0) < 0.56, "Relative upward slide increases value proportionally")

        // Release and test absolute right slider
        _ = sm.handle(
            .touchFrame(frame: makeFrame(contacts: []), uptime: 1.1, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.0),
            layout: layout, buttonCount: 3, sliderMode: .absolute
        )
        let rightAbs = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(3, .makeTouch, 0.92, layout.rightSliderRect.maxY - 0.001)]),
                uptime: 1.2,
                currentLeftValue: 0.5,
                currentRightValue: 0.2,
                currentBottomValue: 0.0
            ),
            layout: layout,
            buttonCount: 3,
            sliderMode: .absolute
        )
        var rightAbsVal: Double?
        for e in rightAbs {
            if case .updateRightSlider(let v) = e { rightAbsVal = v }
        }
        TestAssertion.assertTrue((rightAbsVal ?? 0) > 0.99, "Absolute mode snaps right slider to top (~1.0)")
    }

    private static func testStateMachineBottomBarSteps() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()
        _ = sm.handle(.modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 1.0), layout: layout, buttonCount: 3, sliderMode: .relative)
        _ = sm.handle(
            .touchFrame(frame: makeFrame(contacts: [(1, .makeTouch, 0.30, 0.08)]), uptime: 1.02, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.5),
            layout: layout, buttonCount: 3, sliderMode: .relative
        )
        let moveRight = sm.handle(
            .touchFrame(frame: makeFrame(contacts: [(1, .touching, 0.45, 0.08)]), uptime: 1.06, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.5),
            layout: layout, buttonCount: 3, sliderMode: .relative
        )
        var gotPositiveStep = false
        for e in moveRight {
            if case .updateBottomBar(_, let delta) = e, delta > 0 {
                gotPositiveStep = true
            }
        }
        TestAssertion.assertTrue(gotPositiveStep, "Swiping right on bottom bar emits positive stepDelta")
    }

    private static func testStateMachineStrokeDrawing() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()
        _ = sm.handle(.modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 2.0), layout: layout, buttonCount: 3, sliderMode: .relative)

        for idx in 0..<12 {
            let x = 0.35 + Double(idx) * 0.025
            let y = 0.45 + sin(Double(idx) * 0.4) * 0.12
            _ = sm.handle(
                .touchFrame(frame: makeFrame(contacts: [(5, idx == 0 ? .makeTouch : .touching, x, y)]), uptime: 2.0 + Double(idx) * 0.01, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.0),
                layout: layout, buttonCount: 3, sliderMode: .relative
            )
        }
        let liftEffects = sm.handle(
            .touchFrame(frame: makeFrame(contacts: []), uptime: 2.2, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.0),
            layout: layout, buttonCount: 3, sliderMode: .relative
        )
        let evaluated = liftEffects.contains {
            if case .evaluateStroke(let pts) = $0 { return pts.count >= Defaults.TrackpadPad.minStrokePoints }
            return false
        }
        TestAssertion.assertTrue(evaluated, "Lifting after drawing center stroke emits evaluateStroke")
    }

    private static func testStateMachineShortcutPreservationAndDisarm() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()

        _ = sm.handle(.modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 5.0), layout: layout, buttonCount: 3, sliderMode: .relative)
        // Pressing 'C' while holding Command must suppress pad until release
        let keyEffects = sm.handle(.keyDownWhileModifierHeld(keyCode: 8), layout: layout, buttonCount: 3, sliderMode: .relative)
        TestAssertion.assertEqual(sm.mode, .suppressedUntilRelease, "KeyDown suppresses Trackpad Pad until modifier release")
        TestAssertion.assertTrue(keyEffects.contains(.pointerSuppressionChanged(false)), "KeyDown immediately releases pointer suppression")
        TestAssertion.assertTrue(keyEffects.contains(.hudVisibilityChanged(false)), "KeyDown hides HUD")

        // Touching while suppressed must be ignored
        let ignored = sm.handle(
            .touchFrame(frame: makeFrame(contacts: [(1, .makeTouch, 0.50, 0.90)]), uptime: 5.05, currentLeftValue: 0.5, currentRightValue: 0.5, currentBottomValue: 0.0),
            layout: layout, buttonCount: 3, sliderMode: .relative
        )
        TestAssertion.assertTrue(ignored.isEmpty, "Touches ignored while suppressed after shortcut key")

        // Releasing modifier returns to idle cleanly
        _ = sm.handle(.modifierChanged(isTriggerHeld: false, hasUnexpectedModifiers: false, uptime: 5.2), layout: layout, buttonCount: 3, sliderMode: .relative)
        TestAssertion.assertEqual(sm.mode, .idle, "Modifier release restores idle mode")
    }

    private static func testStateMachineMultiFingerAndReset() {
        let layout = TrackpadZoneLayout()
        var sm = TrackpadPadStateMachine()
        _ = sm.handle(.modifierChanged(isTriggerHeld: true, hasUnexpectedModifiers: false, uptime: 1.0), layout: layout, buttonCount: 3, sliderMode: .relative)
        let multiEffects = sm.handle(
            .touchFrame(
                frame: makeFrame(contacts: [(1, .makeTouch, 0.4, 0.5), (2, .makeTouch, 0.6, 0.5)]),
                uptime: 1.05,
                currentLeftValue: 0.5,
                currentRightValue: 0.5,
                currentBottomValue: 0.0
            ),
            layout: layout, buttonCount: 3, sliderMode: .relative
        )
        TestAssertion.assertTrue(multiEffects.isEmpty, "Multi-finger touch does not start drawing or tap")

        let resetEffects = sm.handle(.forceReset, layout: layout, buttonCount: 3, sliderMode: .relative)
        TestAssertion.assertEqual(sm.mode, .idle, "forceReset returns state machine to idle")
        TestAssertion.assertTrue(resetEffects.contains(.pointerSuppressionChanged(false)), "forceReset releases pointer suppression")
    }

    private static func testUnistrokeRecognizerDefaultsAndInvariance() {
        let templates = UnistrokeRecognizer.defaultTemplates()
        TestAssertion.assertEqual(templates.count, 4, "Built-in library has 4 starter gestures")

        // Crescent scaled down, translated, and slightly rotated
        var scaledCrescent: [TrackpadPoint] = []
        for idx in 0...28 {
            let t = Double(idx) / 28.0
            let angle = (0.35 + t * 1.30) * .pi
            scaledCrescent.append(TrackpadPoint(
                x: 0.25 + 0.11 * cos(angle),
                y: 0.72 + 0.13 * sin(angle)
            ))
        }
        let rotatedCrescent = UnistrokeRecognizer.rotateBy(scaledCrescent, radians: 0.22)
        let match = UnistrokeRecognizer.recognize(stroke: rotatedCrescent, templates: templates, minConfidence: 0.72)
        TestAssertion.assertEqual(match?.template.name, "Crescent", "Recognizes scaled/translated/rotated Crescent gesture")

        // Circle invariance
        var bigCircle: [TrackpadPoint] = []
        for idx in 0...32 {
            let a = (Double(idx) / 32.0) * 2.0 * .pi
            bigCircle.append(TrackpadPoint(x: 0.52 + 0.34 * cos(a), y: 0.48 + 0.34 * sin(a)))
        }
        let circleMatch = UnistrokeRecognizer.recognize(stroke: bigCircle, templates: templates, minConfidence: 0.72)
        TestAssertion.assertEqual(circleMatch?.template.name, "Circle", "Recognizes enlarged Circle gesture")

        let consistency = UnistrokeRecognizer.sampleConsistency(samples: templates[0].samples)
        TestAssertion.assertTrue(consistency > 0.85, "Built-in Crescent samples are highly consistent (\(consistency))")
    }

    private static func testUnistrokeRecognizerRejectionsAndPerformance() {
        let templates = UnistrokeRecognizer.defaultTemplates()

        // Short tap rejection
        let tinyTap = (0..<10).map { TrackpadPoint(x: 0.50 + Double($0) * 0.002, y: 0.50) }
        TestAssertion.assertTrue(
            UnistrokeRecognizer.recognize(stroke: tinyTap, templates: templates) == nil,
            "Rejects tiny tap noise stroke"
        )

        // Too few points rejection
        let shortStroke = [TrackpadPoint(x: 0.2, y: 0.2), TrackpadPoint(x: 0.8, y: 0.8)]
        TestAssertion.assertTrue(
            UnistrokeRecognizer.recognize(stroke: shortStroke, templates: templates) == nil,
            "Rejects stroke with fewer than minStrokePoints"
        )

        // Benchmark 10 templates x 3 samples
        var library: [TrackpadGestureTemplate] = templates
        while library.count < 10 {
            var copy = templates[library.count % templates.count]
            copy.id = UUID()
            copy.name = "Copy \(library.count)"
            library.append(copy)
        }
        let probe = templates[0].samples[0]
        let start = ProcessInfo.processInfo.systemUptime
        let _ = UnistrokeRecognizer.recognize(stroke: probe, templates: library, minConfidence: 0.70)
        let elapsedMs = (ProcessInfo.processInfo.systemUptime - start) * 1000.0
        TestAssertion.assertTrue(elapsedMs < 10.0, "Recognition across 10 templates x 3 samples completes quickly (\(String(format: "%.2f", elapsedMs)) ms)")
    }

    private static func testProfileResolutionAndSettingsPersistence() {
        var config = TrackpadPadConfig()
        let codeProfile = TrackpadPadProfile.preset(.coding, name: "Xcode", bundleIdentifier: "com.apple.dt.Xcode")
        config.profiles.append(codeProfile)

        TestAssertion.assertEqual(
            config.resolvedProfile(forBundleID: "com.apple.dt.xcode").name,
            "Xcode",
            "Per-app profile lookup is case-insensitive"
        )
        TestAssertion.assertEqual(
            config.resolvedProfile(forBundleID: "com.unknown.app").name,
            "General",
            "Unknown bundle ID falls back to General default profile"
        )

        // Backward-compatible decode of minimal AppSettings JSON without trackpadPad fields
        let legacyJSON = Data("{\"schemaVersion\": 1, \"isEnabled\": true}".utf8)
        let decodedLegacy = try? JSONDecoder().decode(AppSettings.self, from: legacyJSON)
        TestAssertion.assertTrue(decodedLegacy != nil, "Legacy settings JSON decodes cleanly with TrackpadPad defaults")
        TestAssertion.assertEqual(decodedLegacy?.isTrackpadPadEnabled, Defaults.TrackpadPad.defaultEnabled, "Default isTrackpadPadEnabled applied on migration")

        // Round-trip persistence
        var settings = AppSettings.defaultSettings
        settings.trackpadPadConfig = config
        settings.trackpadPadConfig.triggerModifier = .option
        if let encoded = try? JSONEncoder().encode(settings),
           let decoded = try? JSONDecoder().decode(AppSettings.self, from: encoded) {
            TestAssertion.assertEqual(decoded.trackpadPadConfig.triggerModifier, .option, "TrackpadPad triggerModifier round-trips cleanly")
            TestAssertion.assertEqual(decoded.trackpadPadConfig.profiles.count, 2, "TrackpadPad profiles round-trip cleanly")
        } else {
            TestAssertion.assertTrue(false, "AppSettings with TrackpadPadConfig must encode and decode cleanly")
        }
    }
}
