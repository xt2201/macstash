import Foundation

/// Value-type descriptor used by `MediaSessionSelectionPolicy` to deduplicate and select active audio sessions.
public struct MediaSessionSummary: Sendable, Equatable {
    public let id: String
    public let pid: Int32
    public let title: String
    public let artist: String
    public let bundleID: String
    public let parentBundleID: String
    public let isPrimaryClient: Bool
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
        isPrimaryClient: Bool = false,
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
        self.isPrimaryClient = isPrimaryClient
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
    /// - When `manualPinnedSessionID` is `nil`: ALWAYS prefers an actively playing session if any exists
    ///   (keeps `currentSelectedID` if it is playing; otherwise picks a playing primary session or the first playing session;
    ///   if none are playing, keeps `currentSelectedID` if still present or falls back to `sessions.first`).
    /// - When `manualPinnedSessionID == currentSelectedID` and still present: keeps the user's explicit swipe/click choice
    ///   pinned unless it is paused while another session newly transitions to `isPlaying == true`.
    public static func resolveSelectedSessionID(
        sessions: [MediaSessionSummary],
        currentSelectedID: String?,
        manualPinnedSessionID: String? = nil,
        previousPlayingByID: [String: Bool]
    ) -> String? {
        guard !sessions.isEmpty else { return nil }

        let newlyStartedPlaying = sessions.first { session in
            session.isPlaying && previousPlayingByID[session.id] != true
        }
        let bestPlaying = sessions.first(where: { $0.isPlaying && $0.isPrimaryClient })
            ?? sessions.first(where: { $0.isPlaying })

        if let pinnedID = manualPinnedSessionID,
           pinnedID == currentSelectedID,
           let matched = sessions.first(where: { $0.id == pinnedID }) {
            if !matched.isPlaying, let newlyStartedPlaying, newlyStartedPlaying.id != matched.id {
                return newlyStartedPlaying.id
            }
            return matched.id
        }

        if let currentID = currentSelectedID,
           let matched = sessions.first(where: { $0.id == currentID }) {
            if matched.isPlaying {
                return matched.id
            }
            if let bestPlaying {
                return bestPlaying.id
            }
            return matched.id
        }

        if let bestPlaying {
            return bestPlaying.id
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
        nowUptime: TimeInterval,
        seekOrigin: Double? = nil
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
            let confirmRadius: Double = seekOrigin.map { min(1.25, max(0.35, abs(target - $0) * 0.40)) } ?? 3.0
            let closerToTarget: Bool = seekOrigin.map { abs(clampedNew - target) < abs(clampedNew - $0) } ?? true
            if abs(clampedNew - target) <= confirmRadius && closerToTarget {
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
