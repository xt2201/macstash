import Foundation
import AppKit
import SwiftUI
import Combine
import OSLog
import MacStashCore
import SideDockCore
import SideDockEngine

/// Manages system-wide audio media playback detection, track metadata, album artwork,
/// dominant artwork color tint extraction (`artworkTint`), live CoreAudio spectrum + rhythm levels,
/// multi-session selection, and per-PID transport controls across macOS apps and browsers.
@MainActor
public final class NowPlayingManager: ObservableObject {
    public static let shared = NowPlayingManager()

    nonisolated public static let defaultPrimaryTint = Color(red: 1.0, green: 0.40, blue: 0.06)
    nonisolated public static let defaultSecondaryTint = Color(red: 1.0, green: 0.68, blue: 0.16)

    @Published public internal(set) var title: String = ""
    @Published public internal(set) var artist: String = ""
    @Published public internal(set) var album: String = ""
    @Published public internal(set) var appName: String = ""
    @Published public internal(set) var appBundleID: String = ""
    @Published public internal(set) var playingPID: Int32 = 0
    @Published public internal(set) var artworkImage: NSImage? = nil
    @Published public internal(set) var artworkTint: Color = NowPlayingManager.defaultPrimaryTint
    @Published public internal(set) var artworkSecondaryTint: Color = NowPlayingManager.defaultSecondaryTint
    @Published public internal(set) var isPlaying: Bool = false
    @Published public internal(set) var hasMedia: Bool = false
    @Published public internal(set) var duration: Double = 0.0
    @Published public internal(set) var elapsedTime: Double = 0.0
    public var audioLevels: [CGFloat] { AudioSpectrumStore.shared.levels }
    @Published public internal(set) var isSystemAudioPermissionSuspected: Bool = false
    @Published public internal(set) var sessions: [NowPlayingSession] = []
    @Published public var selectedSessionID: String? = nil
    @Published public internal(set) var sessionSwitchDirection: Int = 1
    @Published public var isInteractiveScrubbing: Bool = false
    @Published public var liveScrubTime: Double = 0.0
    @Published public internal(set) var playbackAnchor: PlaybackClockAnchor = PlaybackClockAnchor()
    @Published public internal(set) var activeScrubDeltaSeconds: Double = 0.0

    struct SendableDecodedArtwork: @unchecked Sendable {
        // Freshly decoded immutable NSImage created on decodeQueue and handed off once to @MainActor.
        let image: NSImage
        let primary: Color
        let secondary: Color
    }

    struct DecodedHelperSession: Sendable {
        let sessionID: String
        let pid: Int32
        let title: String
        let artist: String
        let album: String
        let appName: String
        let bundleID: String
        let rawBundleID: String
        let parentBundleID: String
        let isPrimaryClient: Bool
        let duration: Double
        let elapsedTime: Double
        let hasElapsedTime: Bool
        let isPlaying: Bool
        let playbackRate: Double
        let artworkUnchanged: Bool
        let hasArtwork: Bool?
        let decodedArtwork: SendableDecodedArtwork?
    }

    struct DecodedHelperBatch: Sendable {
        let sessions: [DecodedHelperSession]
        let fallbackSingle: DecodedHelperSession?
    }

    var sessionArtworkCache: [String: (image: NSImage?, primary: Color, secondary: Color)] = [:]
    var trackArtworkCache: [String: (image: NSImage, primary: Color, secondary: Color)] = [:]
    var trackArtworkLRUOrder: [String] = []
    private static let maxTrackArtworkCacheCount = 24
    var previousSessionTrackByID: [String: (title: String, artist: String)] = [:]
    var lastKnownPlayingBySessionID: [String: Bool] = [:]
    var manualPinnedSessionID: String?
    var latestJSONGeneration: UInt64 = 0
    var lastArtworkRefreshRequestUptime: TimeInterval = 0
    var pendingScriptableArtworkWorkItem: DispatchWorkItem?
    var lastAttemptedScriptableArtworkKey: String?

    var scrubCommitDebounceWorkItem: DispatchWorkItem?
    var lastHapticDetentSecond: Int = -1
    var lastHapticFireUptime: TimeInterval = 0.0
    var ignoreElapsedUpdatesUntil: TimeInterval = 0
    var pendingSeekTargetSeconds: Double?
    var pendingSeekOriginSeconds: Double?
    var scrubStartElapsedSeconds: Double = 0.0
    var lastLiveSeekDispatchUptime: TimeInterval = 0.0
    var lastLiveSeekDispatchedSeconds: Double = -1.0
    var pendingPlaybackToggleExpected: Bool?
    var pendingPlaybackToggleExpireUptime: TimeInterval = 0
    var lastScrubDeltaDirection: Double = 0.0

    let helperBridge = NowPlayingHelperBridge()
    let systemAudioTap = SystemAudioTapAnalyzer()

    // Beat / rhythm envelope generator state
    var rhythmTimer: Timer?
    var playbackProgressTimer: Timer?
    var progressTicksCount: Int = 0
    var lastElapsedUpdateTime: TimeInterval = 0
    var isVisualizerActive: Bool = false
    var activeVisualizerConsumers: Set<String> = []
    var fallbackSpectrumState = AudioSpectrumState()
    var lastRhythmStepUptime: TimeInterval = 0
    var trackSeed: Double = 1.0
    var appDidBecomeActiveObserver: NSObjectProtocol?

    // Fallback in-process MediaRemote symbols (used only if Perl helper is unavailable)
    typealias MRMediaRemoteGetNowPlayingInfoFunction = @convention(c) (DispatchQueue, @escaping ([String: Any]?) -> Void) -> Void
    typealias MRMediaRemoteGetIsPlayingFunction = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    typealias MRMediaRemoteSendCommandFunction = @convention(c) (Int32, AnyObject?) -> Bool
    typealias MRMediaRemoteSetElapsedTimeFunction = @convention(c) (Double) -> Void

    var getNowPlayingInfoFunc: MRMediaRemoteGetNowPlayingInfoFunction?
    var getIsPlayingFunc: MRMediaRemoteGetIsPlayingFunction?
    var sendCommandFunc: MRMediaRemoteSendCommandFunction?
    var setElapsedTimeFunc: MRMediaRemoteSetElapsedTimeFunction?
    var lastSyncUptime: TimeInterval = 0
    let backgroundQueue = DispatchQueue(label: "com.macstash.nowplaying", qos: .userInteractive)
    let decodeQueue = DispatchQueue(label: "com.macstash.nowplaying.decode", qos: .userInitiated)

    private init() {
        configureSideDockMediaBridge()
        configureHelperBridge()
        loadFallbackMediaRemoteFramework()
        helperBridge.startIfPossible()
        appDidBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isPlaying, self.isVisualizerActive else { return }
                let snap = self.systemAudioTap.snapshot()
                if snap.signalState == .silentPermissionSuspected || snap.signalState == .unavailable {
                    self.systemAudioTap.resetSessionAttempt()
                    self.systemAudioTap.startIfNeeded()
                }
            }
        }
    }

    func configureHelperBridge() {
        helperBridge.onJSONLine = { [weak self] lineData in
            self?.parseHelperJSONLine(lineData)
        }
        helperBridge.onFallbackNeeded = { [weak self] in
            self?.refreshNowPlayingFallback()
        }
    }

    func configureSideDockMediaBridge() {
        SideDockEngineCoordinator.shared.onSendMediaCommand = { [weak self] command in
            guard let self else { return }
            switch command {
            case .togglePlayPause:
                self.togglePlayPause()
            case .play:
                if !self.isPlaying { self.togglePlayPause() }
            case .pause:
                if self.isPlaying { self.togglePlayPause() }
            case .nextTrack:
                self.nextTrack()
            case .previousTrack:
                self.previousTrack()
            }
        }
        SideDockEngineCoordinator.shared.onSeekMediaTime = { [weak self] seconds in
            self?.seek(to: seconds)
        }
    }

    func syncSideDockEngineNowPlaying() {
        SideDockEngineCoordinator.shared.updateNowPlaying(
            title: title,
            artist: artist,
            album: album,
            appBundleID: appBundleID,
            appName: appName,
            isPlaying: isPlaying,
            duration: duration,
            elapsedTime: elapsedTime,
            artworkImage: artworkImage
        )
    }

    public func shutdown() {
        if let observer = appDidBecomeActiveObserver {
            NotificationCenter.default.removeObserver(observer)
            appDidBecomeActiveObserver = nil
        }
        pendingScriptableArtworkWorkItem?.cancel()
        pendingScriptableArtworkWorkItem = nil
        rhythmTimer?.invalidate()
        rhythmTimer = nil
        playbackProgressTimer?.invalidate()
        playbackProgressTimer = nil
        systemAudioTap.stop()
        AudioSpectrumStore.shared.reset()
        helperBridge.shutdown()
    }

    // MARK: - Helper Snapshot Parsing & Multi-Session Selection

    func parseHelperJSONLine(_ lineData: Data) {
        latestJSONGeneration &+= 1
        let generation = latestJSONGeneration

        decodeQueue.async { [weak self] in
            let dict: [String: Any]
            do {
                guard let parsed = try JSONSerialization.jsonObject(with: lineData, options: []) as? [String: Any] else {
                    return
                }
                dict = parsed
            } catch {
                AppLogger.audio.debug("Failed to parse NowPlaying helper JSON line: \(error.localizedDescription, privacy: .public)")
                return
            }

            let rawSessions = (dict["sessions"] as? [[String: Any]]) ?? []
            let decodedList = rawSessions.map { Self.decodeHelperSession(from: $0) }
            let fallbackSingle = rawSessions.isEmpty ? Self.decodeHelperSession(from: dict) : nil
            let batch = DecodedHelperBatch(sessions: decodedList, fallbackSingle: fallbackSingle)

            Task { @MainActor [weak self] in
                self?.applyDecodedHelperBatch(batch, generation: generation)
            }
        }
    }

    nonisolated static func decodeHelperSession(from dict: [String: Any]) -> DecodedHelperSession {
        let newTitle = (dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
        let newArtist = (dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
        let newAlbum = (dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""
        let newAppName = (dict["appName"] as? String) ?? ""
        let newBundleID = (dict["displayID"] as? String) ?? (dict["bundleID"] as? String) ?? ""
        let rawBundle = (dict["bundleID"] as? String) ?? newBundleID
        let parentBundle = (dict["parentBundleID"] as? String) ?? ""
        let isPrimary = (dict["isActiveSystemClient"] as? Bool) ?? false
        let newPID = (dict["pid"] as? NSNumber)?.int32Value ?? 0
        let newDuration = (dict["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0.0
        let newElapsed = (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0.0
        let hasElapsedField = (dict["hasElapsedTime"] as? Bool) ?? (dict["kMRMediaRemoteNowPlayingInfoElapsedTime"] != nil)
        let newPlaying = (dict["isPlaying"] as? Bool) ?? ((dict["isPlaying"] as? NSNumber)?.boolValue ?? false)
        let newRate = (dict["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? (newPlaying ? 1.0 : 0.0)
        let artworkUnchanged = (dict["artworkUnchanged"] as? Bool) ?? false
        let hasArtwork = dict["hasArtwork"] as? Bool
        let sessionID = (dict["sessionID"] as? String) ?? "\(newPID):\(newBundleID)"

        var decodedArtwork: SendableDecodedArtwork? = nil
        if let artworkBase64 = dict["artworkBase64"] as? String,
           !artworkBase64.isEmpty,
           let imgData = Data(base64Encoded: artworkBase64, options: .ignoreUnknownCharacters),
           !imgData.isEmpty,
           let image = NSImage(data: imgData) {
            let extracted = Self.extractDominantTint(from: image)
            decodedArtwork = SendableDecodedArtwork(
                image: image,
                primary: extracted.primary,
                secondary: extracted.secondary
            )
        }

        return DecodedHelperSession(
            sessionID: sessionID,
            pid: newPID,
            title: newTitle,
            artist: newArtist,
            album: newAlbum,
            appName: newAppName,
            bundleID: newBundleID,
            rawBundleID: rawBundle,
            parentBundleID: parentBundle,
            isPrimaryClient: isPrimary,
            duration: newDuration,
            elapsedTime: newElapsed,
            hasElapsedTime: hasElapsedField,
            isPlaying: newPlaying,
            playbackRate: newRate,
            artworkUnchanged: artworkUnchanged,
            hasArtwork: hasArtwork,
            decodedArtwork: decodedArtwork
        )
    }

    func applyDecodedHelperBatch(_ batch: DecodedHelperBatch, generation: UInt64) {
        helperBridge.resetFailureCounter()

        if generation != latestJSONGeneration {
            // Retain any freshly decoded artwork in cache so an interleaved elapsed-time tick never loses a cover.
            let items = batch.sessions.isEmpty ? (batch.fallbackSingle.map { [$0] } ?? []) : batch.sessions
            for entry in items {
                guard let decoded = entry.decodedArtwork else { continue }
                let resolved = (decoded.image, decoded.primary, decoded.secondary)
                if let tKey = NowPlayingArtworkPolicy.trackCacheKey(bundleID: entry.bundleID, title: entry.title, artist: entry.artist) {
                    cacheTrackArtwork(resolved, forKey: tKey)
                }
                if previousSessionTrackByID[entry.sessionID]?.title == entry.title,
                   previousSessionTrackByID[entry.sessionID]?.artist == entry.artist {
                    sessionArtworkCache[entry.sessionID] = resolved
                }
            }
            return
        }

        var rawEntries = batch.sessions
        if rawEntries.isEmpty, let single = batch.fallbackSingle {
            let hasUsefulSingle = !single.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || (single.isPlaying && single.duration > 0)
            if hasUsefulSingle {
                rawEntries = [single]
            }
        }

        var needsHelperRefresh = false
        var parsedSessions: [NowPlayingSession] = []
        parsedSessions.reserveCapacity(rawEntries.count)
        for entry in rawEntries {
            let resolution = resolveSession(from: entry)
            if resolution.needsRefresh {
                needsHelperRefresh = true
            }
            parsedSessions.append(resolution.session)
        }

        let summaries = parsedSessions.map {
            MediaSessionSummary(
                id: $0.id,
                pid: $0.pid,
                title: $0.title,
                artist: $0.artist,
                bundleID: $0.rawBundleID.isEmpty ? $0.appBundleID : $0.rawBundleID,
                parentBundleID: $0.parentBundleID,
                isPrimaryClient: $0.isPrimaryClient,
                duration: $0.duration,
                elapsedTime: $0.elapsedTime,
                isPlaying: $0.isPlaying
            )
        }
        let dedupedSummaries = MediaSessionSelectionPolicy.deduplicate(summaries)
        let dedupedIDs = Set(dedupedSummaries.map(\.id))
        parsedSessions = parsedSessions.filter { dedupedIDs.contains($0.id) }

        sessionArtworkCache = sessionArtworkCache.filter { dedupedIDs.contains($0.key) }
        previousSessionTrackByID = previousSessionTrackByID.filter { dedupedIDs.contains($0.key) }
        self.sessions = parsedSessions

        let resolvedID = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: dedupedSummaries,
            currentSelectedID: selectedSessionID,
            manualPinnedSessionID: manualPinnedSessionID,
            previousPlayingByID: lastKnownPlayingBySessionID
        )
        if resolvedID != manualPinnedSessionID {
            manualPinnedSessionID = nil
        }

        var nextPlayingMap: [String: Bool] = [:]
        for session in parsedSessions {
            nextPlayingMap[session.id] = session.isPlaying
        }
        lastKnownPlayingBySessionID = nextPlayingMap

        selectedSessionID = resolvedID
        let chosen = resolvedID.flatMap { id in parsedSessions.first(where: { $0.id == id }) } ?? parsedSessions.first

        if let session = chosen {
            applyActiveSession(session)
        } else {
            clearActiveSession()
        }

        if needsHelperRefresh {
            requestHelperArtworkRefreshIfNeeded()
        }
    }

    func resolveSession(from entry: DecodedHelperSession) -> (session: NowPlayingSession, needsRefresh: Bool) {
        let prevTrack = previousSessionTrackByID[entry.sessionID]
        let isSameTrack = !entry.title.isEmpty
            && prevTrack?.title == entry.title
            && prevTrack?.artist == entry.artist
        previousSessionTrackByID[entry.sessionID] = (entry.title, entry.artist)

        let tKey = NowPlayingArtworkPolicy.trackCacheKey(
            bundleID: entry.bundleID,
            title: entry.title,
            artist: entry.artist
        )

        var existingArtwork: (image: NSImage?, primary: Color, secondary: Color)? = nil
        if isSameTrack, let cachedSession = sessionArtworkCache[entry.sessionID], cachedSession.image != nil {
            existingArtwork = cachedSession
        } else if let tKey, let cachedTrack = cachedTrackArtwork(forKey: tKey) {
            existingArtwork = cachedTrack
        }

        let resolvedArtwork: (image: NSImage?, primary: Color, secondary: Color)
        var needsRefresh = false

        if let decoded = entry.decodedArtwork {
            let value = (decoded.image, decoded.primary, decoded.secondary)
            resolvedArtwork = (decoded.image, decoded.primary, decoded.secondary)
            if let tKey {
                cacheTrackArtwork(value, forKey: tKey)
            }
        } else {
            let hasCached = (existingArtwork?.image != nil)
            let transition = NowPlayingArtworkPolicy.resolveHelperTransition(
                artworkBase64: nil,
                artworkUnchanged: entry.artworkUnchanged,
                hasArtwork: entry.hasArtwork,
                hasCachedArtwork: hasCached,
                isSameTrack: isSameTrack
            )
            switch transition {
            case .set:
                resolvedArtwork = (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
            case .keepExisting:
                resolvedArtwork = existingArtwork ?? (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
            case .requestRefresh:
                needsRefresh = true
                resolvedArtwork = existingArtwork ?? (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
            case .clear:
                resolvedArtwork = (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
            }
        }

        sessionArtworkCache[entry.sessionID] = resolvedArtwork

        let session = NowPlayingSession(
            id: entry.sessionID,
            pid: entry.pid,
            title: entry.title,
            artist: entry.artist,
            album: entry.album,
            appName: entry.appName,
            appBundleID: entry.bundleID,
            rawBundleID: entry.rawBundleID,
            parentBundleID: entry.parentBundleID,
            isPrimaryClient: entry.isPrimaryClient,
            duration: entry.duration,
            elapsedTime: entry.elapsedTime,
            hasElapsedTime: entry.hasElapsedTime,
            isPlaying: entry.isPlaying,
            playbackRate: entry.playbackRate,
            artworkImage: resolvedArtwork.image,
            artworkTint: resolvedArtwork.primary,
            artworkSecondaryTint: resolvedArtwork.secondary
        )
        return (session, needsRefresh)
    }

    func cacheTrackArtwork(_ value: (image: NSImage, primary: Color, secondary: Color), forKey key: String) {
        trackArtworkCache[key] = value
        trackArtworkLRUOrder.removeAll { $0 == key }
        trackArtworkLRUOrder.append(key)
        while trackArtworkLRUOrder.count > Self.maxTrackArtworkCacheCount {
            let evicted = trackArtworkLRUOrder.removeFirst()
            trackArtworkCache.removeValue(forKey: evicted)
        }
    }

    func cachedTrackArtwork(forKey key: String) -> (image: NSImage?, primary: Color, secondary: Color)? {
        guard let hit = trackArtworkCache[key] else { return nil }
        trackArtworkLRUOrder.removeAll { $0 == key }
        trackArtworkLRUOrder.append(key)
        return (hit.image, hit.primary, hit.secondary)
    }

    func requestHelperArtworkRefreshIfNeeded() {
        let now = ProcessInfo.processInfo.systemUptime
        guard (now - lastArtworkRefreshRequestUptime) >= 1.0 else { return }
        lastArtworkRefreshRequestUptime = now
        if !helperBridge.sendCommand("refresh") {
            helperBridge.startIfPossible()
        }
    }

    public func switchToNextSession() {
        guard sessions.count > 1 else { return }
        let currentIndex = sessions.firstIndex(where: { $0.id == selectedSessionID }) ?? 0
        let nextIndex = (currentIndex + 1) % sessions.count
        selectSession(id: sessions[nextIndex].id, direction: 1)
    }

    public func switchToPreviousSession() {
        guard sessions.count > 1 else { return }
        let currentIndex = sessions.firstIndex(where: { $0.id == selectedSessionID }) ?? 0
        let prevIndex = (currentIndex - 1 + sessions.count) % sessions.count
        selectSession(id: sessions[prevIndex].id, direction: -1)
    }

    public func selectSession(id: String, direction: Int = 1) {
        guard let target = sessions.first(where: { $0.id == id }), id != selectedSessionID else { return }
        sessionSwitchDirection = direction
        selectedSessionID = id
        manualPinnedSessionID = id
        pendingSeekTargetSeconds = nil
        pendingPlaybackToggleExpected = nil
        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
        SoundEffectManager.shared.playTick(enabled: AppState.shared.isSoundEnabled)
        applyActiveSession(target, forceTrackReset: true)
    }

    /// Clears the explicit manual pin when a surface closes so opening again defaults to the playing source.
    public func clearManualSessionPin() {
        manualPinnedSessionID = nil
        guard !sessions.isEmpty else { return }
        let summaries = sessions.map {
            MediaSessionSummary(
                id: $0.id,
                pid: $0.pid,
                title: $0.title,
                artist: $0.artist,
                bundleID: $0.rawBundleID.isEmpty ? $0.appBundleID : $0.rawBundleID,
                parentBundleID: $0.parentBundleID,
                isPrimaryClient: $0.isPrimaryClient,
                duration: $0.duration,
                elapsedTime: $0.elapsedTime,
                isPlaying: $0.isPlaying
            )
        }
        if let bestID = MediaSessionSelectionPolicy.resolveSelectedSessionID(
            sessions: summaries,
            currentSelectedID: selectedSessionID,
            manualPinnedSessionID: nil,
            previousPlayingByID: lastKnownPlayingBySessionID
        ), bestID != selectedSessionID,
           let nextSession = sessions.first(where: { $0.id == bestID }) {
            selectedSessionID = bestID
            applyActiveSession(nextSession, forceTrackReset: true)
        }
    }

    func applyActiveSession(_ session: NowPlayingSession, forceTrackReset: Bool = false) {
        let trackChanged = forceTrackReset
            || session.title != self.title
            || session.artist != self.artist
            || session.appBundleID != self.appBundleID
            || session.pid != self.playingPID

        if trackChanged {
            var hasher = Hasher()
            hasher.combine(session.title)
            hasher.combine(session.artist)
            let hashVal = abs(hasher.finalize())
            self.trackSeed = 0.85 + Double(hashVal % 35) / 100.0
            self.ignoreElapsedUpdatesUntil = 0
            self.pendingSeekTargetSeconds = nil
            self.pendingSeekOriginSeconds = nil
            self.pendingPlaybackToggleExpected = nil
            self.activeScrubDeltaSeconds = 0.0
            self.systemAudioTap.resetSessionAttempt()
            if self.isInteractiveScrubbing {
                self.scrubCommitDebounceWorkItem?.cancel()
                self.scrubCommitDebounceWorkItem = nil
                self.isInteractiveScrubbing = false
            }
        }

        self.title = session.title
        self.artist = session.artist
        self.album = session.album
        self.appName = session.appName
        self.appBundleID = session.appBundleID
        self.playingPID = session.pid
        if session.duration > 0.0 {
            self.duration = session.duration
        } else if trackChanged {
            self.duration = 0.0
        }

        let nowUptime = ProcessInfo.processInfo.systemUptime
        let playResolution = MediaSessionSelectionPolicy.reconcilePlaybackState(
            reportedIsPlaying: session.isPlaying,
            trackChanged: trackChanged,
            pendingExpected: pendingPlaybackToggleExpected,
            pendingExpireUptime: pendingPlaybackToggleExpireUptime,
            nowUptime: nowUptime
        )
        self.pendingPlaybackToggleExpected = playResolution.nextPendingExpected
        self.isPlaying = playResolution.isPlaying

        let elapsedResolution = MediaSessionSelectionPolicy.reconcileElapsedTime(
            currentElapsed: self.elapsedTime,
            reportedElapsed: session.elapsedTime,
            duration: self.duration,
            hasElapsedTime: session.hasElapsedTime,
            reportedIsPlaying: playResolution.isPlaying,
            trackChanged: trackChanged,
            isInteractiveScrubbing: self.isInteractiveScrubbing,
            pendingSeekTarget: self.pendingSeekTargetSeconds,
            pendingSeekExpireUptime: self.ignoreElapsedUpdatesUntil,
            nowUptime: nowUptime,
            seekOrigin: self.pendingSeekOriginSeconds
        )
        self.pendingSeekTargetSeconds = elapsedResolution.nextPendingSeekTarget
        if elapsedResolution.nextPendingSeekTarget == nil && !self.isInteractiveScrubbing {
            self.ignoreElapsedUpdatesUntil = 0
            self.pendingSeekOriginSeconds = nil
        }
        if elapsedResolution.shouldUpdateTimestamp {
            self.elapsedTime = elapsedResolution.elapsedTime
            self.lastElapsedUpdateTime = nowUptime
        }
        if !self.isInteractiveScrubbing && (
            elapsedResolution.shouldUpdateTimestamp
                || trackChanged
                || self.playbackAnchor.isPlaying != playResolution.isPlaying
                || abs(self.playbackAnchor.duration - self.duration) > 0.05
                || abs(self.playbackAnchor.playbackRate - session.playbackRate) > 0.001
        ) {
            self.playbackAnchor = PlaybackClockAnchor(
                anchorElapsed: self.elapsedTime,
                anchorUptime: nowUptime,
                duration: self.duration,
                playbackRate: session.playbackRate,
                isPlaying: playResolution.isPlaying
            )
        }

        self.hasMedia = !session.title.isEmpty || playResolution.isPlaying
        self.artworkImage = session.artworkImage
        self.artworkTint = session.artworkTint
        self.artworkSecondaryTint = session.artworkSecondaryTint
        if session.artworkImage != nil || session.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pendingScriptableArtworkWorkItem?.cancel()
            pendingScriptableArtworkWorkItem = nil
        } else {
            scheduleScriptableArtworkFallbackIfNeeded(for: session)
        }
        updateRhythmEngineState()
        syncSideDockEngineNowPlaying()
    }

}
