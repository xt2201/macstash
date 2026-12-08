import Foundation
import MacStashCore

public enum MediaSessionPolicyTests {
    public static func run() {
        testDeduplicatesMirroredWebKitGPUSession()
        testKeepsDistinctWebKitGPUSessionsForDifferentTracks()
        testAutoSwitchesFromPausedSelectionWhenAnotherSessionStartsPlaying()
        testPreservesExplicitSelectionWhilePausedIfNoNewPlaybackStarted()
        testPrefersPlayingSessionOnInitialSelection()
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
}
