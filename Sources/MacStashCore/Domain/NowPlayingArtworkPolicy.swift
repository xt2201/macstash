import Foundation

/// Pure state transition outcome for track artwork updates in `NowPlayingManager`.
public enum NowPlayingArtworkTransition: Equatable, Sendable {
    case set(Data)
    case keepExisting
    case requestRefresh
    case clear
}

/// Pure domain policy resolving whether album artwork should be updated, preserved,
/// refreshed after cache desync, or cleared from MediaRemote payloads.
public enum NowPlayingArtworkPolicy {
    /// Resolves the artwork transition for a JSON payload emitted by `MacStashNowPlaying`.
    public static func resolveHelperTransition(
        artworkBase64: String?,
        artworkUnchanged: Bool,
        hasArtwork: Bool?,
        hasCachedArtwork: Bool = true,
        isSameTrack: Bool = false
    ) -> NowPlayingArtworkTransition {
        if let b64 = artworkBase64,
           !b64.isEmpty,
           let decoded = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
           !decoded.isEmpty {
            return .set(decoded)
        }

        if hasArtwork != false && artworkUnchanged {
            return hasCachedArtwork ? .keepExisting : .requestRefresh
        }

        if hasArtwork == false && isSameTrack && hasCachedArtwork {
            return .keepExisting
        }

        return .clear
    }

    /// Resolves the artwork transition for direct in-process MediaRemote fallback queries.
    public static func resolveFallbackTransition(artworkData: Data?) -> NowPlayingArtworkTransition {
        if let data = artworkData, !data.isEmpty {
            return .set(data)
        }
        return .clear
    }

    /// Builds a normalized track-identity cache key so artwork survives browser renderer
    /// PID changes and session pruning. Returns `nil` when title is empty.
    public static func trackCacheKey(bundleID: String, title: String, artist: String) -> String? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanTitle.isEmpty else { return nil }
        let cleanBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(cleanBundle)|\(cleanTitle)|\(cleanArtist)"
    }
}
