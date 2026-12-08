import Foundation
import MacStashCore

public enum MediaSessionPolicyTests {
    public static func run() {
        testDeduplicatesMirroredWebKitGPUSession()
        testKeepsDistinctWebKitGPUSessionsForDifferentTracks()
        testAutoSwitchesFromPausedSelectionWhenAnotherSessionStartsPlaying()
        testPreservesExplicitSelectionWhilePausedIfNoNewPlaybackStarted()
        testPrefersPlayingSessionOnInitialSelection()
        testReconcilePlaybackStatePreventsOptimisticFlicker()
        testReconcilePlaybackStateClearsOnConfirmationOrExpiry()
        testReconcileElapsedTimeConfirmsSeekImmediately()
        testReconcileElapsedTimeReconcilesIfPlayerRejectsSeekAfterExpiry()
        testFiltersOutEmptyIdlePlayerSessions()
        testDefaultToPlayingSelectionWhenPinIsNil()
        testPrefersPrimaryPlayingSessionWhenMultiplePlay()
        testManualPinClearsOnResetAndResumesDefaultToPlaying()
    }

    private static func testDeduplicatesMirroredWebKitGPUSession() {
        let primary = MediaSessionSummary(
            id: "51262:com.pauldavis.crest",
            pid: 51262,
            title: "MASHUP HOT - QUINVY REMIX",
            artist: "giaabao",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.pauldavis.crest",
            duration: 550.73,
            elapsedTime: 141.86,
            isPlaying: true
        )
        let phantomMirror = MediaSessionSummary(
            id: "42686:com.apple.WebKit.GPU",
            pid: 42686,
            title: "MASHUP HOT - QUINVY REMIX",
            artist: "giaabao",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "",
            duration: 550.73,
            elapsedTime: 141.90,
            isPlaying: true
        )
        let crestMain = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Other Song",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            duration: 280.0,
            elapsedTime: 59.0,
            isPlaying: false
        )

        let deduped = MediaSessionSelectionPolicy.deduplicate([primary, phantomMirror, crestMain])
        TestAssertion.assertEqual(deduped.count, 2, "Phantom WebKit.GPU mirror should collapse to single session")
        TestAssertion.assertEqual(deduped.map(\.id), ["51262:com.pauldavis.crest", "8774:com.pauldavis.crest"], "Should retain attributed Crest WebKit and distinct Crest sessions")
    }

    private static func testKeepsDistinctWebKitGPUSessionsForDifferentTracks() {
        let first = MediaSessionSummary(
            id: "51262:com.pauldavis.crest",
            pid: 51262,
            title: "Track One",
            artist: "Artist A",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.pauldavis.crest",
            duration: 240.0,
            elapsedTime: 40.0,
            isPlaying: true
        )
        let second = MediaSessionSummary(
            id: "42686:com.apple.Safari",
            pid: 42686,
            title: "Track Two",
            artist: "Artist B",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.apple.Safari",
            duration: 180.0,
            elapsedTime: 10.0,
            isPlaying: false
        )

        let deduped = MediaSessionSelectionPolicy.deduplicate([first, second])
        TestAssertion.assertEqual(deduped.count, 2, "Distinct tracks on separate WebKit.GPU sessions must both be preserved")
    }

    private static func testAutoSwitchesFromPausedSelectionWhenAnotherSessionStartsPlaying() {
        let pausedCrest = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Paused Song",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            duration: 280.0,
            elapsedTime: 59.0,
            isPlaying: false
        )
        let newlyPlaying = MediaSessionSummary(
            id: "51262:com.pauldavis.crest",
            pid: 51262,
            title: "Playing Song",
            artist: "Artist 2",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.pauldavis.crest",
            duration: 300.0,
            elapsedTime: 5.0,
            isPlaying: true
        )

        let selected = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [pausedCrest, newlyPlaying],
            currentSelectedID: "8774:com.pauldavis.crest",
            previousPlayingByID: ["8774:com.pauldavis.crest": true]
        )
        TestAssertion.assertEqual(selected, "51262:com.pauldavis.crest", "Should switch from paused session to newly playing session")
    }

    private static func testPreservesExplicitSelectionWhilePausedIfNoNewPlaybackStarted() {
        let pausedManual = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Manual Choice",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            duration: 280.0,
            elapsedTime: 59.0,
            isPlaying: false
        )
        let alreadyPlaying = MediaSessionSummary(
            id: "51262:com.pauldavis.crest",
            pid: 51262,
            title: "Already Playing",
            artist: "Artist 2",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.pauldavis.crest",
            duration: 300.0,
            elapsedTime: 45.0,
            isPlaying: true
        )

        let selected = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [alreadyPlaying, pausedManual],
            currentSelectedID: "8774:com.pauldavis.crest",
            manualPinnedSessionID: "8774:com.pauldavis.crest",
            previousPlayingByID: [
                "8774:com.pauldavis.crest": false,
                "51262:com.pauldavis.crest": true
            ]
        )
        TestAssertion.assertEqual(selected, "8774:com.pauldavis.crest", "Manual swipe selection should remain sticky if other session was already playing")
    }

    private static func testPrefersPlayingSessionOnInitialSelection() {
        let paused = MediaSessionSummary(
            id: "100:a",
            pid: 100,
            title: "Paused",
            artist: "A",
            bundleID: "com.apple.Music",
            duration: 200.0,
            elapsedTime: 0.0,
            isPlaying: false
        )
        let playing = MediaSessionSummary(
            id: "200:b",
            pid: 200,
            title: "Playing",
            artist: "B",
            bundleID: "com.spotify.client",
            duration: 220.0,
            elapsedTime: 30.0,
            isPlaying: true
        )

        let selected = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [paused, playing],
            currentSelectedID: nil,
            previousPlayingByID: [:]
        )
        TestAssertion.assertEqual(selected, "200:b", "Initial selection should prefer actively playing session")
    }

    private static func testReconcilePlaybackStatePreventsOptimisticFlicker() {
        let duringGrace = MediaSessionSelectionPolicy.reconcilePlaybackState(
            reportedIsPlaying: false,
            trackChanged: false,
            pendingExpected: true,
            pendingExpireUptime: 10.65,
            nowUptime: 10.12
        )
        TestAssertion.assertEqual(duringGrace.isPlaying, true, "Stale helper state during 0.65s toggle grace must not flicker Play/Pause icon")
        TestAssertion.assertEqual(duringGrace.nextPendingExpected, true, "Pending expected state should persist while waiting during grace")
    }

    private static func testReconcilePlaybackStateClearsOnConfirmationOrExpiry() {
        let confirmed = MediaSessionSelectionPolicy.reconcilePlaybackState(
            reportedIsPlaying: true,
            trackChanged: false,
            pendingExpected: true,
            pendingExpireUptime: 10.65,
            nowUptime: 10.15
        )
        TestAssertion.assertEqual(confirmed.isPlaying, true, "Confirmed playback state should remain true")
        TestAssertion.assertTrue(confirmed.nextPendingExpected == nil, "Confirmed playback state should clear pending toggle")

        let expired = MediaSessionSelectionPolicy.reconcilePlaybackState(
            reportedIsPlaying: false,
            trackChanged: false,
            pendingExpected: true,
            pendingExpireUptime: 10.65,
            nowUptime: 10.70
        )
        TestAssertion.assertEqual(expired.isPlaying, false, "Expired toggle grace should reconcile to actual player state")
        TestAssertion.assertTrue(expired.nextPendingExpected == nil, "Expired toggle grace should clear pending toggle")
    }

    private static func testReconcileElapsedTimeConfirmsSeekImmediately() {
        let holding = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: 150.0,
            reportedElapsed: 59.0,
            duration: 280.0,
            hasElapsedTime: true,
            reportedIsPlaying: true,
            trackChanged: false,
            isInteractiveScrubbing: false,
            pendingSeekTarget: 150.0,
            pendingSeekExpireUptime: 11.15,
            nowUptime: 10.12
        )
        TestAssertion.assertEqual(holding.elapsedTime, 150.0, "Pre-seek helper snapshot during grace should keep preview position")
        TestAssertion.assertEqual(holding.nextPendingSeekTarget, 150.0, "Pending seek target stays active until confirmed")

        let confirmed = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: 150.0,
            reportedElapsed: 150.4,
            duration: 280.0,
            hasElapsedTime: true,
            reportedIsPlaying: true,
            trackChanged: false,
            isInteractiveScrubbing: false,
            pendingSeekTarget: 150.0,
            pendingSeekExpireUptime: 11.15,
            nowUptime: 10.45
        )
        TestAssertion.assertEqual(confirmed.elapsedTime, 150.4, "Confirmed player seek within tolerance should sync immediately")
        TestAssertion.assertTrue(confirmed.nextPendingSeekTarget == nil, "Confirmed seek should clear pending seek target")
    }

    private static func testReconcileElapsedTimeReconcilesIfPlayerRejectsSeekAfterExpiry() {
        let reconciled = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: 150.0,
            reportedElapsed: 60.2,
            duration: 280.0,
            hasElapsedTime: true,
            reportedIsPlaying: true,
            trackChanged: false,
            isInteractiveScrubbing: false,
            pendingSeekTarget: 150.0,
            pendingSeekExpireUptime: 11.15,
            nowUptime: 11.50
        )
        TestAssertion.assertEqual(reconciled.elapsedTime, 60.2, "After grace expiry, UI should reconcile cleanly to actual player elapsed time")
        TestAssertion.assertTrue(reconciled.nextPendingSeekTarget == nil, "Expired seek grace should clear pending seek target")
    }

    private static func testFiltersOutEmptyIdlePlayerSessions() {
        let idleMusic = MediaSessionSummary(
            id: "53911:com.apple.Music",
            pid: 53911,
            title: "",
            artist: "",
            bundleID: "com.apple.Music",
            duration: 0.0,
            elapsedTime: 0.0,
            isPlaying: true
        )
        let pausedCrest = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Real Song",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            duration: 240.0,
            elapsedTime: 50.0,
            isPlaying: false
        )

        let deduped = MediaSessionSelectionPolicy.deduplicate([idleMusic, pausedCrest])
        TestAssertion.assertEqual(deduped.count, 1, "Empty idle player session should be filtered out")
        TestAssertion.assertEqual(deduped.first?.id, "8774:com.pauldavis.crest", "Real track session should remain")
    }

    private static func testDefaultToPlayingSelectionWhenPinIsNil() {
        let pausedCrest = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Paused Crest",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            isPrimaryClient: false,
            duration: 240.0,
            elapsedTime: 50.0,
            isPlaying: false
        )
        let playingMusic = MediaSessionSummary(
            id: "53911:com.apple.Music",
            pid: 53911,
            title: "Playing Apple Music",
            artist: "Artist M",
            bundleID: "com.apple.Music",
            isPrimaryClient: true,
            duration: 210.0,
            elapsedTime: 30.0,
            isPlaying: true
        )

        let selected = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [pausedCrest, playingMusic],
            currentSelectedID: "8774:com.pauldavis.crest",
            manualPinnedSessionID: nil,
            previousPlayingByID: [
                "8774:com.pauldavis.crest": false,
                "53911:com.apple.Music": true
            ]
        )
        TestAssertion.assertEqual(selected, "53911:com.apple.Music", "When unpinned, paused selection should default back to actively playing session")
    }

    private static func testPrefersPrimaryPlayingSessionWhenMultiplePlay() {
        let secondaryPlaying = MediaSessionSummary(
            id: "51262:com.pauldavis.crest",
            pid: 51262,
            title: "Secondary Playing",
            artist: "B",
            bundleID: "com.apple.WebKit.GPU",
            parentBundleID: "com.pauldavis.crest",
            isPrimaryClient: false,
            duration: 180.0,
            elapsedTime: 10.0,
            isPlaying: true
        )
        let primaryPlaying = MediaSessionSummary(
            id: "53911:com.apple.Music",
            pid: 53911,
            title: "Primary Playing",
            artist: "A",
            bundleID: "com.apple.Music",
            isPrimaryClient: true,
            duration: 240.0,
            elapsedTime: 20.0,
            isPlaying: true
        )

        let selected = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [secondaryPlaying, primaryPlaying],
            currentSelectedID: nil,
            manualPinnedSessionID: nil,
            previousPlayingByID: [:]
        )
        TestAssertion.assertEqual(selected, "53911:com.apple.Music", "When multiple sessions play simultaneously, primary active system client should win initial selection")
    }

    private static func testManualPinClearsOnResetAndResumesDefaultToPlaying() {
        let pausedCrest = MediaSessionSummary(
            id: "8774:com.pauldavis.crest",
            pid: 8774,
            title: "Paused Crest",
            artist: "Artist",
            bundleID: "com.pauldavis.crest",
            isPrimaryClient: false,
            duration: 240.0,
            elapsedTime: 50.0,
            isPlaying: false
        )
        let alreadyPlayingMusic = MediaSessionSummary(
            id: "53911:com.apple.Music",
            pid: 53911,
            title: "Already Playing",
            artist: "Artist M",
            bundleID: "com.apple.Music",
            isPrimaryClient: true,
            duration: 210.0,
            elapsedTime: 30.0,
            isPlaying: true
        )

        let pinnedSelection = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [pausedCrest, alreadyPlayingMusic],
            currentSelectedID: "8774:com.pauldavis.crest",
            manualPinnedSessionID: "8774:com.pauldavis.crest",
            previousPlayingByID: ["53911:com.apple.Music": true]
        )
        TestAssertion.assertEqual(pinnedSelection, "8774:com.pauldavis.crest", "Manual pin keeps paused track selected while popover remains open")

        let unpinnedSelection = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: [pausedCrest, alreadyPlayingMusic],
            currentSelectedID: "8774:com.pauldavis.crest",
            manualPinnedSessionID: nil,
            previousPlayingByID: ["53911:com.apple.Music": true]
        )
        TestAssertion.assertEqual(unpinnedSelection, "53911:com.apple.Music", "Clearing manual pin defaults selection back to active playing session")
    }
}
