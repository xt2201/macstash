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

/// Pure domain policy for deduplicating mirrored WebKit GPU sessions and choosing
/// the active session when playback transitions across multiple players.
public enum MediaSessionSelectionPolicy {
    /// Collapses duplicate sessions caused by helper XPC processes (e.g. `com.apple.WebKit.GPU`)
    /// echoing an already-collected WebKit media session with identical track metadata and position.
    public static func deduplicate(_ sessions: [MediaSessionSummary]) -> [MediaSessionSummary] {
        var result: [MediaSessionSummary] = []
        var seenIDs = Set<String>()

        for session in sessions {
            guard seenIDs.insert(session.id).inserted else { continue }

            let isGenericWebKitGPU = session.bundleID == "com.apple.WebKit.GPU"
                || session.parentBundleID == "com.apple.WebKit.GPU"
            let normalizedTitle = session.title.trimmingCharacters(in: .whitespacesAndNewlines)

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
}
