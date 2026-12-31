import AppKit
import SwiftUI
import MacStashCore

extension NowPlayingManager {
    func scheduleScriptableArtworkFallbackIfNeeded(for session: NowPlayingSession) {
        let player = Self.runningScriptablePlayer(for: session.appBundleID)
            ?? Self.runningScriptablePlayer(for: session.rawBundleID)
        guard let target = player,
              let tKey = NowPlayingArtworkPolicy.trackCacheKey(
                bundleID: session.appBundleID,
                title: session.title,
                artist: session.artist
              ),
              tKey != lastAttemptedScriptableArtworkKey else {
            return
        }

        pendingScriptableArtworkWorkItem?.cancel()
        let sessionID = session.id
        let expectedTitle = session.title
        let expectedArtist = session.artist
        let targetBundle = target.bundleID
        let targetApp = target.appName

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.title == expectedTitle,
                  self.artist == expectedArtist,
                  self.artworkImage == nil else {
                return
            }
            self.lastAttemptedScriptableArtworkKey = tKey

            self.decodeQueue.async { [weak self] in
                Self.fetchScriptableArtwork(bundleID: targetBundle, appName: targetApp) { [weak self] decoded in
                    guard let decoded else { return }
                    Task { @MainActor [weak self] in
                        self?.applyScriptableArtworkFallback(
                            decoded,
                            sessionID: sessionID,
                            trackKey: tKey,
                            expectedTitle: expectedTitle,
                            expectedArtist: expectedArtist
                        )
                    }
                }
            }
        }
        pendingScriptableArtworkWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: workItem)
    }

    nonisolated private static func fetchScriptableArtwork(
        bundleID: String,
        appName: String,
        completion: @escaping @Sendable (SendableDecodedArtwork?) -> Void
    ) {
        if bundleID == "com.apple.music" {
            let script = """
            tell application "\(appName)"
                if player state is not stopped and (count of artworks of current track) > 0 then
                    return raw data of artwork 1 of current track
                end if
            end tell
            """
            guard let appleScript = NSAppleScript(source: script) else {
                completion(nil)
                return
            }
            var error: NSDictionary?
            let result = appleScript.executeAndReturnError(&error)
            guard error == nil else {
                AppLogger.audio.debug("Music AppleScript artwork query returned error")
                completion(nil)
                return
            }
            let artData = result.data
            guard !artData.isEmpty, let image = NSImage(data: artData) else {
                completion(nil)
                return
            }
            let extracted = Self.extractDominantTint(from: image)
            completion(SendableDecodedArtwork(image: image, primary: extracted.primary, secondary: extracted.secondary))
            return
        }

        if bundleID == "com.spotify.client" {
            let script = """
            tell application "\(appName)"
                return artwork url of current track
            end tell
            """
            guard let appleScript = NSAppleScript(source: script) else {
                completion(nil)
                return
            }
            var error: NSDictionary?
            let result = appleScript.executeAndReturnError(&error)
            guard error == nil,
                  let urlString = result.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let url = URL(string: urlString),
                  url.scheme?.hasPrefix("http") == true else {
                completion(nil)
                return
            }
            var request = URLRequest(url: url, timeoutInterval: 4.0)
            request.cachePolicy = .returnCacheDataElseLoad
            URLSession.shared.dataTask(with: request) { data, _, err in
                if let err {
                    AppLogger.audio.debug("Spotify artwork download failed: \(err.localizedDescription, privacy: .public)")
                    completion(nil)
                    return
                }
                guard let data, !data.isEmpty, let image = NSImage(data: data) else {
                    completion(nil)
                    return
                }
                let extracted = Self.extractDominantTint(from: image)
                completion(SendableDecodedArtwork(image: image, primary: extracted.primary, secondary: extracted.secondary))
            }.resume()
            return
        }

        completion(nil)
    }

    func applyScriptableArtworkFallback(
        _ decoded: SendableDecodedArtwork,
        sessionID: String,
        trackKey: String,
        expectedTitle: String,
        expectedArtist: String
    ) {
        let value = (decoded.image, decoded.primary, decoded.secondary)
        cacheTrackArtwork(value, forKey: trackKey)
        sessionArtworkCache[sessionID] = (decoded.image, decoded.primary, decoded.secondary)

        if let idx = sessions.firstIndex(where: { $0.id == sessionID && $0.title == expectedTitle && $0.artist == expectedArtist }) {
            let existing = sessions[idx]
            sessions[idx] = NowPlayingSession(
                id: existing.id,
                pid: existing.pid,
                title: existing.title,
                artist: existing.artist,
                album: existing.album,
                appName: existing.appName,
                appBundleID: existing.appBundleID,
                rawBundleID: existing.rawBundleID,
                parentBundleID: existing.parentBundleID,
                isPrimaryClient: existing.isPrimaryClient,
                duration: existing.duration,
                elapsedTime: existing.elapsedTime,
                hasElapsedTime: existing.hasElapsedTime,
                isPlaying: existing.isPlaying,
                playbackRate: existing.playbackRate,
                artworkImage: decoded.image,
                artworkTint: decoded.primary,
                artworkSecondaryTint: decoded.secondary
            )
        }

        guard self.title == expectedTitle,
              self.artist == expectedArtist,
              self.artworkImage == nil else {
            return
        }
        self.artworkImage = decoded.image
        self.artworkTint = decoded.primary
        self.artworkSecondaryTint = decoded.secondary
        syncSideDockEngineNowPlaying()
    }

    func clearActiveSession() {
        pendingScriptableArtworkWorkItem?.cancel()
        pendingScriptableArtworkWorkItem = nil
        self.title = ""
        self.artist = ""
        self.album = ""
        self.appName = ""
        self.appBundleID = ""
        self.playingPID = 0
        self.duration = 0.0
        self.elapsedTime = 0.0
        self.isPlaying = false
        self.hasMedia = false
        self.activeScrubDeltaSeconds = 0.0
        self.pendingSeekTargetSeconds = nil
        self.pendingSeekOriginSeconds = nil
        self.playbackAnchor = PlaybackClockAnchor()
        clearArtwork()
        updateRhythmEngineState()
        syncSideDockEngineNowPlaying()
    }

    func applyArtworkTransition(_ transition: NowPlayingArtworkTransition) {
        switch transition {
        case .set(let imgData):
            if let image = NSImage(data: imgData) {
                self.artworkImage = image
                let extracted = Self.extractDominantTint(from: image)
                self.artworkTint = extracted.primary
                self.artworkSecondaryTint = extracted.secondary
            } else {
                clearArtwork()
            }
        case .keepExisting, .requestRefresh:
            break
        case .clear:
            clearArtwork()
        }
    }

    func clearArtwork() {
        self.artworkImage = nil
        self.artworkTint = Self.defaultPrimaryTint
        self.artworkSecondaryTint = Self.defaultSecondaryTint
    }

    nonisolated public static func extractDominantTint(from image: NSImage) -> (primary: Color, secondary: Color) {
        ArtworkTintExtractor.extractDominantTint(
            from: image,
            defaultPrimary: defaultPrimaryTint,
            defaultSecondary: defaultSecondaryTint
        )
    }

}
