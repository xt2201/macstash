import Foundation
import MacStashCore

public enum PrecisionScrubEngineTests {
    public static func run() {
        testMicroPrecisionVsFastSweepCurve()
        testAxisLockPreventsDiagonalJitter()
        testHorizontalOnlyRejectsVerticalSwipe()
        testSubLinearDurationScaling()
        testPlaybackClockAnchorExtrapolation()
        testSeekOriginRejectsStaleFineSeekConfirmation()
    }

    private static func testMicroPrecisionVsFastSweepCurve() {
        var slowEngine = PrecisionScrubEngine()
        var fastEngine = PrecisionScrubEngine()

        // Slow: 0.5pt every 0.03s (~16.7 pt/s -> microPrecision)
        let slowStep = slowEngine.processAudioScroll(
            rawDeltaX: 0.5,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 10.0,
            duration: 180.0
        )
        TestAssertion.assertEqual(slowStep?.zone, .microPrecision, "Slow swipe enters microPrecision zone")
        TestAssertion.assertEqual(slowStep?.recommendedHapticStepSeconds, 1.0, "Micro-precision recommends 1.0s haptic detents")
        TestAssertion.assertTrue((slowStep?.deltaSeconds ?? 1.0) < 0.06, "Slow swipe yields surgical sub-second step")

        // Fast: seed timestamp then 12pt in 0.016s (~750 pt/s -> fastSweep)
        _ = fastEngine.processAudioScroll(
            rawDeltaX: 12.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 10.0,
            duration: 180.0
        )
        let fastStep = fastEngine.processAudioScroll(
            rawDeltaX: 12.0,
            rawDeltaY: 0.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 10.016,
            duration: 180.0
        )
        TestAssertion.assertEqual(fastStep?.zone, .fastSweep, "Fast flick enters fastSweep zone")
        TestAssertion.assertEqual(fastStep?.recommendedHapticStepSeconds, 15.0, "Fast sweep recommends 15.0s haptic detents")

        let slowPerPt = abs(slowStep?.deltaSeconds ?? 0.0) / 0.5
        let fastPerPt = abs(fastStep?.deltaSeconds ?? 0.0) / 12.0
        TestAssertion.assertTrue(fastPerPt > slowPerPt * 6.0, "Fast sweep covers >6x more seconds per point than micro-precision")
    }

    private static func testAxisLockPreventsDiagonalJitter() {
        var engine = PrecisionScrubEngine()
        // Lock onto horizontal rightward swipe
        _ = engine.processAudioScroll(
            rawDeltaX: 6.0,
            rawDeltaY: 0.5,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 1.0,
            duration: 180.0
        )
        // Diagonal vertical tremor in opposite direction must NOT flip scrub negative
        let next = engine.processAudioScroll(
            rawDeltaX: 2.0,
            rawDeltaY: 10.0, // inverted natural Y becomes -10.0 physical
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 1.016,
            duration: 180.0
        )
        TestAssertion.assertTrue((next?.deltaSeconds ?? -1.0) > 0.0, "Axis lock prevents perpendicular jitter from reversing scrub direction")
    }

    private static func testHorizontalOnlyRejectsVerticalSwipe() {
        var engine = PrecisionScrubEngine()
        let verticalResult = engine.processAudioScroll(
            rawDeltaX: 1.0,
            rawDeltaY: 12.0,
            isDirectionInvertedFromDevice: true,
            hasPreciseDeltas: true,
            uptime: 1.0,
            duration: 180.0,
            axisPreference: .horizontalOnly
        )
        TestAssertion.assertTrue(verticalResult == nil, "horizontalOnly rejects vertical-dominant gesture so session switcher can handle it")
    }

    private static func testSubLinearDurationScaling() {
        let shortScale = PrecisionScrubEngine.durationScale(for: 30.0)
        let songScale = PrecisionScrubEngine.durationScale(for: 180.0)
        let podcastScale = PrecisionScrubEngine.durationScale(for: 7200.0)
        TestAssertion.assertTrue(shortScale < songScale, "Short track scales finer than 3-minute song")
        TestAssertion.assertTrue(podcastScale > songScale && podcastScale <= 2.2, "Long podcast scales faster while bounded at 2.2x")
    }

    private static func testPlaybackClockAnchorExtrapolation() {
        let playing = PlaybackClockAnchor(anchorElapsed: 10.0, anchorUptime: 100.0, duration: 120.0, playbackRate: 1.0, isPlaying: true)
        TestAssertion.assertTrue(abs(playing.elapsed(at: 105.5) - 15.5) < 0.0001, "Anchor extrapolates accurately at 1.0x")
        TestAssertion.assertEqual(playing.elapsed(at: 500.0), 120.0, "Anchor clamps cleanly at duration")

        let doubleSpeed = PlaybackClockAnchor(anchorElapsed: 10.0, anchorUptime: 100.0, duration: 120.0, playbackRate: 2.0, isPlaying: true)
        TestAssertion.assertTrue(abs(doubleSpeed.elapsed(at: 105.0) - 20.0) < 0.0001, "Anchor respects 2.0x playbackRate")

        let paused = PlaybackClockAnchor(anchorElapsed: 42.0, anchorUptime: 100.0, duration: 120.0, playbackRate: 1.0, isPlaying: false)
        TestAssertion.assertEqual(paused.elapsed(at: 150.0), 42.0, "Paused anchor holds exact elapsed position")
    }

    private static func testSeekOriginRejectsStaleFineSeekConfirmation() {
        // User performed a fine +2.0s seek from 60.0s -> 62.0s. Stale player report at 60.0s arrives during grace!
        let stale = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: 62.0,
            reportedElapsed: 60.0,
            duration: 180.0,
            hasElapsedTime: true,
            reportedIsPlaying: true,
            trackChanged: false,
            isInteractiveScrubbing: false,
            pendingSeekTarget: 62.0,
            pendingSeekExpireUptime: 101.25,
            nowUptime: 100.2,
            seekOrigin: 60.0
        )
        TestAssertion.assertEqual(stale.elapsedTime, 62.0, "Stale pre-seek report at 60.0s must NOT snap back a fine +2.0s seek to 62.0s")
        TestAssertion.assertFalse(stale.shouldUpdateTimestamp, "Stale report does not overwrite anchor timestamp")
        TestAssertion.assertEqual(stale.nextPendingSeekTarget, 62.0, "Pending seek target remains armed during grace")

        // True confirmation arrives at 62.1s -> accepted immediately!
        let confirmed = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: 62.0,
            reportedElapsed: 62.1,
            duration: 180.0,
            hasElapsedTime: true,
            reportedIsPlaying: true,
            trackChanged: false,
            isInteractiveScrubbing: false,
            pendingSeekTarget: 62.0,
            pendingSeekExpireUptime: 101.25,
            nowUptime: 100.3,
            seekOrigin: 60.0
        )
        TestAssertion.assertTrue(abs(confirmed.elapsedTime - 62.1) < 0.001, "True confirmation near 62.0s accepted immediately")
        TestAssertion.assertTrue(confirmed.shouldUpdateTimestamp, "Confirmed seek updates anchor timestamp")
        TestAssertion.assertTrue(confirmed.nextPendingSeekTarget == nil, "Pending seek cleared after confirmation")
    }
}
