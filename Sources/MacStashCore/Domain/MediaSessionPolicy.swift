import Foundation

/// Value-type descriptor used by `MediaSessionSelectionPolicy` to deduplicate and select active audio sessions.
public struct MediaSessionSummary: Sendable, Equatable {
    public let id: String
    public let pid: Int32
    public let title: String
    public let artist: String
    public let bundleID: String
    public let parentBundleID: String
    public let duration: Double
    public let elapsedTime: Double
    public let isPlaying: Bool

    public init(
        id: String,
        pid: Int32,
        title: String,
        artist: String,
        bundleID: String,
        parentBundleID: String = "",
        duration: Double,
        elapsedTime: Double,
        isPlaying: Bool
    ) {
        self.id = id
        self.pid = pid
        self.title = title
        self.artist = artist
        self.bundleID = bundleID
        self.parentBundleID = parentBundleID
        self.duration = duration
        self.elapsedTime = elapsedTime
        self.isPlaying = isPlaying
    }
}

/// Pure domain policy for deduplicating mirrored WebKit GPU sessions, choosing active sessions,
/// and reconciling optimistic play/pause and seek transitions against live helper updates.
public enum MediaSessionSelectionPolicy {
    /// Collapses duplicate sessions caused by helper XPC processes (e.g. `com.apple.WebKit.GPU`)
    /// echoing an already-collected WebKit media session with identical track metadata and position.
    public static func deduplicate(_ sessions: [MediaSessionSummary]) -> [MediaSessionSummary] {
        var result: [MediaSessionSummary] = []
        var seenIDs = Set<String>()

        for session in sessions {
            let normalizedTitle = session.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalizedTitle.isEmpty || session.duration > 0.0 else { continue }
            guard seenIDs.insert(session.id).inserted else { continue }

            let isGenericWebKitGPU = session.bundleID == "com.apple.WebKit.GPU"
                || session.parentBundleID == "com.apple.WebKit.GPU"

            if isGenericWebKitGPU, !normalizedTitle.isEmpty {
                let normalizedArtist = session.artist.trimmingCharacters(in: .whitespacesAndNewlines)
                let roundedDuration = Int(round(session.duration))
                let isDuplicateOfExisting = result.contains { existing in
                    let existingWebKit = existing.bundleID == "com.apple.WebKit.GPU"
                        || existing.parentBundleID == "com.apple.WebKit.GPU"
                    guard existingWebKit else { return false }
                    return existing.title.trimmingCharacters(in: .whitespacesAndNewlines) == normalizedTitle
                        && existing.artist.trimmingCharacters(in: .whitespacesAndNewlines) == normalizedArtist
                        && Int(round(existing.duration)) == roundedDuration
                        && abs(existing.elapsedTime - session.elapsedTime) < 1.25
                }
                if isDuplicateOfExisting {
                    continue
                }
            }

            result.append(session)
        }

        return result
    }

    /// Selects the active session ID across updates:
    /// - Preserves explicit `currentSelectedID` when still present AND either still playing or no other session just started playing.
    /// - Automatically focuses a session that newly transitioned to `isPlaying == true` when the current selection is paused,
    ///   preventing the UI from staying stuck on a paused tab while audio is actively playing elsewhere.
    public static func resolveSelectedSessionID(
        sessions: [MediaSessionSummary],
        currentSelectedID: String?,
        previousPlayingByID: [String: Bool]
    ) -> String? {
        guard !sessions.isEmpty else { return nil }

        let newlyStartedPlaying = sessions.first { session in
            session.isPlaying && previousPlayingByID[session.id] != true
        }

        if let currentID = currentSelectedID,
           let matched = sessions.first(where: { $0.id == currentID }) {
            if !matched.isPlaying, let newlyStartedPlaying, newlyStartedPlaying.id != matched.id {
                return newlyStartedPlaying.id
            }
            return matched.id
        }

        if let playing = sessions.first(where: { $0.isPlaying }) {
            return playing.id
        }

        return sessions.first?.id
    }

    /// Prevents button icon flicker right after an optimistic Play/Pause toggle while waiting
    /// for MediaRemote playback state confirmation, then reconciles cleanly.
    public static func reconcilePlaybackState(
        reportedIsPlaying: Bool,
        trackChanged: Bool,
        pendingExpected: Bool?,
        pendingExpireUptime: TimeInterval,
        nowUptime: TimeInterval
    ) -> (isPlaying: Bool, nextPendingExpected: Bool?) {
        guard !trackChanged, let expected = pendingExpected else {
            return (reportedIsPlaying, nil)
        }
        if reportedIsPlaying == expected {
            return (reportedIsPlaying, nil)
        }
        if nowUptime < pendingExpireUptime {
            return (expected, expected)
        }
        return (reportedIsPlaying, nil)
    }

    /// Reconciles reported elapsed time against interactive scrubbing and pending seek targets:
    /// clears grace immediately when the player confirms near the target, holds preview during grace,
    /// and reconciles to ground-truth player position once grace expires.
    public static func reconcileElapsedTime(
        currentElapsed: Double,
        reportedElapsed: Double,
        duration: Double,
        hasElapsedTime: Bool,
        reportedIsPlaying: Bool,
        trackChanged: Bool,
        isInteractiveScrubbing: Bool,
        pendingSeekTarget: Double?,
        pendingSeekExpireUptime: TimeInterval,
        nowUptime: TimeInterval
    ) -> (elapsedTime: Double, shouldUpdateTimestamp: Bool, nextPendingSeekTarget: Double?) {
        let clampedNew = duration > 0.0
            ? max(0.0, min(duration, reportedElapsed))
            : max(0.0, reportedElapsed)

        if trackChanged {
            return (clampedNew, true, nil)
        }

        if isInteractiveScrubbing {
            return (currentElapsed, false, pendingSeekTarget)
        }

        if let target = pendingSeekTarget {
            if abs(clampedNew - target) <= 3.0 {
                return (clampedNew, true, nil)
            }
            if nowUptime < pendingSeekExpireUptime {
                return (currentElapsed, false, target)
            }
        }

        if clampedNew > 0.01 {
            return (clampedNew, true, nil)
        }
        if !reportedIsPlaying || (hasElapsedTime && currentElapsed < 2.0) {
            return (clampedNew, true, nil)
        }
        return (currentElapsed, false, nil)
    }
}
