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

    @Published public private(set) var title: String = ""
    @Published public private(set) var artist: String = ""
    @Published public private(set) var album: String = ""
    @Published public private(set) var appName: String = ""
    @Published public private(set) var appBundleID: String = ""
    @Published public private(set) var playingPID: Int32 = 0
    @Published public private(set) var artworkImage: NSImage? = nil
    @Published public private(set) var artworkTint: Color = NowPlayingManager.defaultPrimaryTint
    @Published public private(set) var artworkSecondaryTint: Color = NowPlayingManager.defaultSecondaryTint
    @Published public private(set) var isPlaying: Bool = false
    @Published public private(set) var hasMedia: Bool = false
    @Published public private(set) var duration: Double = 0.0
    @Published public private(set) var elapsedTime: Double = 0.0
    public var audioLevels: [CGFloat] { AudioSpectrumStore.shared.levels }
    @Published public private(set) var isSystemAudioPermissionSuspected: Bool = false
    @Published public private(set) var sessions: [NowPlayingSession] = []
    @Published public var selectedSessionID: String? = nil
    @Published public private(set) var sessionSwitchDirection: Int = 1
    @Published public var isInteractiveScrubbing: Bool = false
    @Published public var liveScrubTime: Double = 0.0
    @Published public private(set) var playbackAnchor: PlaybackClockAnchor = PlaybackClockAnchor()
    @Published public private(set) var activeScrubDeltaSeconds: Double = 0.0

    private struct SendableDecodedArtwork: @unchecked Sendable {
        // Freshly decoded immutable NSImage created on decodeQueue and handed off once to @MainActor.
        let image: NSImage
        let primary: Color
        let secondary: Color
    }

    private struct DecodedHelperSession: Sendable {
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

    private struct DecodedHelperBatch: Sendable {
        let sessions: [DecodedHelperSession]
        let fallbackSingle: DecodedHelperSession?
    }

    private var sessionArtworkCache: [String: (image: NSImage?, primary: Color, secondary: Color)] = [:]
    private var trackArtworkCache: [String: (image: NSImage, primary: Color, secondary: Color)] = [:]
    private var trackArtworkLRUOrder: [String] = []
    private static let maxTrackArtworkCacheCount = 24
    private var previousSessionTrackByID: [String: (title: String, artist: String)] = [:]
    private var lastKnownPlayingBySessionID: [String: Bool] = [:]
    private var manualPinnedSessionID: String?
    private var latestJSONGeneration: UInt64 = 0
    private var lastArtworkRefreshRequestUptime: TimeInterval = 0
    private var pendingScriptableArtworkWorkItem: DispatchWorkItem?
    private var lastAttemptedScriptableArtworkKey: String?

    private var scrubCommitDebounceWorkItem: DispatchWorkItem?
    private var lastHapticDetentSecond: Int = -1
    private var lastHapticFireUptime: TimeInterval = 0.0
    private var ignoreElapsedUpdatesUntil: TimeInterval = 0
    private var pendingSeekTargetSeconds: Double?
    private var pendingSeekOriginSeconds: Double?
    private var scrubStartElapsedSeconds: Double = 0.0
    private var lastLiveSeekDispatchUptime: TimeInterval = 0.0
    private var lastLiveSeekDispatchedSeconds: Double = -1.0
    private var pendingPlaybackToggleExpected: Bool?
    private var pendingPlaybackToggleExpireUptime: TimeInterval = 0
    private var lastScrubDeltaDirection: Double = 0.0

    private let helperBridge = NowPlayingHelperBridge()
    private let systemAudioTap = SystemAudioTapAnalyzer()

    // Beat / rhythm envelope generator state
    private var rhythmTimer: Timer?
    private var playbackProgressTimer: Timer?
    private var progressTicksCount: Int = 0
    private var lastElapsedUpdateTime: TimeInterval = 0
    private var isVisualizerActive: Bool = false
    private var activeVisualizerConsumers: Set<String> = []
    private var fallbackSpectrumState = AudioSpectrumState()
    private var lastRhythmStepUptime: TimeInterval = 0
    private var trackSeed: Double = 1.0
    private var appDidBecomeActiveObserver: NSObjectProtocol?

    // Fallback in-process MediaRemote symbols (used only if Perl helper is unavailable)
    private typealias MRMediaRemoteGetNowPlayingInfoFunction = @convention(c) (DispatchQueue, @escaping ([String: Any]?) -> Void) -> Void
    private typealias MRMediaRemoteGetIsPlayingFunction = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    private typealias MRMediaRemoteSendCommandFunction = @convention(c) (Int32, AnyObject?) -> Bool
    private typealias MRMediaRemoteSetElapsedTimeFunction = @convention(c) (Double) -> Void

    private var getNowPlayingInfoFunc: MRMediaRemoteGetNowPlayingInfoFunction?
    private var getIsPlayingFunc: MRMediaRemoteGetIsPlayingFunction?
    private var sendCommandFunc: MRMediaRemoteSendCommandFunction?
    private var setElapsedTimeFunc: MRMediaRemoteSetElapsedTimeFunction?
    private let backgroundQueue = DispatchQueue(label: "com.macstash.nowplaying", qos: .userInteractive)
    private let decodeQueue = DispatchQueue(label: "com.macstash.nowplaying.decode", qos: .userInitiated)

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

    private func configureHelperBridge() {
        helperBridge.onJSONLine = { [weak self] lineData in
            self?.parseHelperJSONLine(lineData)
        }
        helperBridge.onFallbackNeeded = { [weak self] in
            self?.refreshNowPlayingFallback()
        }
    }

    private func configureSideDockMediaBridge() {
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

    private func syncSideDockEngineNowPlaying() {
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

    private func parseHelperJSONLine(_ lineData: Data) {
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

    nonisolated private static func decodeHelperSession(from dict: [String: Any]) -> DecodedHelperSession {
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

    private func applyDecodedHelperBatch(_ batch: DecodedHelperBatch, generation: UInt64) {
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

    private func resolveSession(from entry: DecodedHelperSession) -> (session: NowPlayingSession, needsRefresh: Bool) {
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

    private func cacheTrackArtwork(_ value: (image: NSImage, primary: Color, secondary: Color), forKey key: String) {
        trackArtworkCache[key] = value
        trackArtworkLRUOrder.removeAll { $0 == key }
        trackArtworkLRUOrder.append(key)
        while trackArtworkLRUOrder.count > Self.maxTrackArtworkCacheCount {
            let evicted = trackArtworkLRUOrder.removeFirst()
            trackArtworkCache.removeValue(forKey: evicted)
        }
    }

    private func cachedTrackArtwork(forKey key: String) -> (image: NSImage?, primary: Color, secondary: Color)? {
        guard let hit = trackArtworkCache[key] else { return nil }
        trackArtworkLRUOrder.removeAll { $0 == key }
        trackArtworkLRUOrder.append(key)
        return (hit.image, hit.primary, hit.secondary)
    }

    private func requestHelperArtworkRefreshIfNeeded() {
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

    private func applyActiveSession(_ session: NowPlayingSession, forceTrackReset: Bool = false) {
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

    private func scheduleScriptableArtworkFallbackIfNeeded(for session: NowPlayingSession) {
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

    private func applyScriptableArtworkFallback(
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

    private func clearActiveSession() {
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

    private func applyArtworkTransition(_ transition: NowPlayingArtworkTransition) {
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

    private func clearArtwork() {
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

    // MARK: - Real-Time Rhythm & Spectrum Engine

    public func setVisualizerActive(_ active: Bool) {
        setVisualizerConsumer("overlay", active: active)
    }

    public func setVisualizerConsumer(_ id: String, active: Bool) {
        if active {
            activeVisualizerConsumers.insert(id)
        } else {
            activeVisualizerConsumers.remove(id)
        }
        isVisualizerActive = !activeVisualizerConsumers.isEmpty
        updateRhythmEngineState()
    }

    private func updateRhythmEngineState() {
        if isPlaying {
            if playbackProgressTimer == nil {
                startPlaybackProgressTimer()
            }
        } else {
            playbackProgressTimer?.invalidate()
            playbackProgressTimer = nil
        }

        if isPlaying && isVisualizerActive {
            let snap = systemAudioTap.snapshot()
            if snap.signalState == .silentPermissionSuspected {
                systemAudioTap.resetSessionAttempt()
            }
            systemAudioTap.startIfNeeded()
            if rhythmTimer == nil {
                startRhythmEngine()
            }
        } else {
            rhythmTimer?.invalidate()
            rhythmTimer = nil
            lastRhythmStepUptime = 0
            systemAudioTap.stop()
            fallbackSpectrumState = AudioSpectrumState()
            AudioSpectrumStore.shared.reset()
        }
    }

    private func startPlaybackProgressTimer() {
        playbackProgressTimer?.invalidate()
        progressTicksCount = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self, self.isPlaying, self.duration > 0 else { return }
                let now = ProcessInfo.processInfo.systemUptime
                if self.isInteractiveScrubbing || now < self.ignoreElapsedUpdatesUntil {
                    self.lastElapsedUpdateTime = now
                    return
                }
                self.progressTicksCount += 1
                if self.progressTicksCount % 4 == 0 {
                    self.pollLivePlaybackPosition()
                }
                self.elapsedTime = self.playbackAnchor.elapsed(at: now)
                self.lastElapsedUpdateTime = now
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.playbackProgressTimer = timer
    }

    private func startRhythmEngine() {
        rhythmTimer?.invalidate()
        lastRhythmStepUptime = ProcessInfo.processInfo.systemUptime
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepRhythmEnvelope()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.rhythmTimer = timer
    }

    private func stepRhythmEnvelope() {
        guard isPlaying else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let dt = lastRhythmStepUptime > 0 ? min(0.08, max(0.004, now - lastRhythmStepUptime)) : (1.0 / 60.0)
        lastRhythmStepUptime = now

        let tapSnapshot = systemAudioTap.snapshot()
        let isBlocked = (tapSnapshot.signalState == .silentPermissionSuspected)
        if isSystemAudioPermissionSuspected != isBlocked {
            isSystemAudioPermissionSuspected = isBlocked
        }
        if let tapBands = tapSnapshot.bands, tapSnapshot.signalState == .capturingLiveAudio {
            fallbackSpectrumState.smoothedBands = tapBands
            AudioSpectrumStore.shared.update(levels: tapBands, signalState: .capturingLiveAudio)
            return
        }

        let volScale = Double(max(0.75, min(1.0, AudioManager.shared.volume)))
        let bands = AudioSpectrumEngine.stepFallbackEnvelope(
            state: &fallbackSpectrumState,
            dt: dt,
            trackSeed: trackSeed,
            volumeScale: volScale
        )
        AudioSpectrumStore.shared.update(levels: bands, signalState: tapSnapshot.signalState)
    }

    public func openSystemAudioSettings() {
        if let modernURL = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_ScreenCapture"),
           NSWorkspace.shared.open(modernURL) {
            return
        }
        if let legacyURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            _ = NSWorkspace.shared.open(legacyURL)
        }
    }

    // MARK: - State Refresh & AppleScript Sync

    private var lastSyncUptime: TimeInterval = 0

    public func syncNow(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || (now - lastSyncUptime) >= 0.25 else { return }
        lastSyncUptime = now

        pollLivePlaybackPosition()
        if !helperBridge.sendCommand("sync") {
            helperBridge.startIfPossible()
        }
    }

    public func refreshNowPlaying() {
        pollLivePlaybackPosition()
        if !helperBridge.sendCommand("refresh") {
            helperBridge.startIfPossible()
        }
    }

    private static func runningScriptablePlayer(for bundleID: String) -> (bundleID: String, appName: String)? {
        let normalized = bundleID.lowercased()
        let match: (bundleID: String, appName: String)?
        switch normalized {
        case "com.spotify.client":
            match = ("com.spotify.client", "Spotify")
        case "com.apple.music":
            match = ("com.apple.music", "Music")
        default:
            match = nil
        }
        guard let target = match,
              !NSRunningApplication.runningApplications(withBundleIdentifier: target.bundleID).isEmpty else {
            return nil
        }
        return target
    }

    public func pollLivePlaybackPosition() {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        guard isPlaying, !isInteractiveScrubbing, nowUptime >= ignoreElapsedUpdatesUntil else { return }
        guard let target = Self.runningScriptablePlayer(for: appBundleID) else { return }
        let targetApp = target.appName

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let script = "tell application \"\(targetApp)\" to get player position"
            if let appleScript = NSAppleScript(source: script) {
                var error: NSDictionary?
                let result = appleScript.executeAndReturnError(&error)
                if error == nil {
                    let pos = result.doubleValue
                    if pos >= 0 {
                        Task { @MainActor [weak self] in
                            let now = ProcessInfo.processInfo.systemUptime
                            guard let self = self,
                                  self.isPlaying,
                                  !self.isInteractiveScrubbing,
                                  now >= self.ignoreElapsedUpdatesUntil else { return }
                            let clamped = self.duration > 0 ? min(self.duration, pos) : pos
                            self.elapsedTime = clamped
                            self.lastElapsedUpdateTime = now
                            self.playbackAnchor = PlaybackClockAnchor(
                                anchorElapsed: clamped,
                                anchorUptime: now,
                                duration: self.duration,
                                playbackRate: self.playbackAnchor.playbackRate,
                                isPlaying: self.isPlaying
                            )
                        }
                    }
                }
            }
        }
    }

    private func loadFallbackMediaRemoteFramework() {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW) else {
            return
        }
        if let getInfoSym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
            getNowPlayingInfoFunc = unsafeBitCast(getInfoSym, to: MRMediaRemoteGetNowPlayingInfoFunction.self)
        }
        if let isPlayingSym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") {
            getIsPlayingFunc = unsafeBitCast(isPlayingSym, to: MRMediaRemoteGetIsPlayingFunction.self)
        }
        if let sendCmdSym = dlsym(handle, "MRMediaRemoteSendCommand") {
            sendCommandFunc = unsafeBitCast(sendCmdSym, to: MRMediaRemoteSendCommandFunction.self)
        }
        if let setElapsedSym = dlsym(handle, "MRMediaRemoteSetElapsedTime") {
            setElapsedTimeFunc = unsafeBitCast(setElapsedSym, to: MRMediaRemoteSetElapsedTimeFunction.self)
        }
    }

    private func refreshNowPlayingFallback() {
        guard let getInfo = getNowPlayingInfoFunc else { return }
        getInfo(backgroundQueue) { [weak self] infoDict in
            guard let dict = infoDict, !dict.isEmpty else { return }
            let trackTitle = (dict["kMRMediaRemoteNowPlayingInfoTitle"] as? String) ?? ""
            let trackArtist = (dict["kMRMediaRemoteNowPlayingInfoArtist"] as? String) ?? ""
            let trackAlbum = (dict["kMRMediaRemoteNowPlayingInfoAlbum"] as? String) ?? ""
            let artworkData = dict["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.title = trackTitle
                self.artist = trackArtist
                self.album = trackAlbum
                self.applyArtworkTransition(NowPlayingArtworkPolicy.resolveFallbackTransition(artworkData: artworkData))
                self.hasMedia = !trackTitle.isEmpty
            }
        }
    }

    // MARK: - Transport Controls

    public func togglePlayPause() {
        HapticManager.shared.performDetentTick()
        SoundEffectManager.shared.playAccent()

        let nextState = !isPlaying
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let frozenElapsed = liveElapsedTime(at: nowUptime)
        pendingPlaybackToggleExpected = nextState
        pendingPlaybackToggleExpireUptime = nowUptime + 0.65
        isPlaying = nextState
        elapsedTime = frozenElapsed
        lastElapsedUpdateTime = nowUptime
        playbackAnchor = PlaybackClockAnchor(
            anchorElapsed: frozenElapsed,
            anchorUptime: nowUptime,
            duration: duration,
            playbackRate: nextState ? max(1.0, playbackAnchor.playbackRate) : 0.0,
            isPlaying: nextState
        )
        if let id = selectedSessionID, !id.isEmpty {
            manualPinnedSessionID = id
            lastKnownPlayingBySessionID[id] = nextState
        }
        updateRhythmEngineState()
        syncSideDockEngineNowPlaying()

        if let target = Self.runningScriptablePlayer(for: appBundleID) {
            runAppleScriptTransport(appName: target.appName, command: nextState ? "play" : "pause")
            _ = helperBridge.sendCommand("sync")
            return
        }

        let explicitAction = nextState ? "play" : "pause"
        let cmd = playingPID > 0 ? "\(explicitAction) \(playingPID)" : "toggle"
        if helperBridge.sendCommand(cmd) {
            return
        }

        let fallbackCmdID: Int32 = nextState ? 0 : 1
        if let send = sendCommandFunc, (send(fallbackCmdID, nil) || send(2, nil)) {
            return
        }

        sendSystemMediaKey(key: 16)
    }

    public func nextTrack() {
        HapticManager.shared.performDetentTick()
        SoundEffectManager.shared.playAccent()
        if let id = selectedSessionID, !id.isEmpty {
            manualPinnedSessionID = id
        }

        if let target = Self.runningScriptablePlayer(for: appBundleID) {
            runAppleScriptTransport(appName: target.appName, command: "next track")
            _ = helperBridge.sendCommand("sync")
            return
        }

        let cmd = playingPID > 0 ? "next \(playingPID)" : "next"
        if helperBridge.sendCommand(cmd) {
            return
        }
        if let send = sendCommandFunc, send(4, nil) {
            return
        }
        sendSystemMediaKey(key: 17)
    }

    public func previousTrack() {
        HapticManager.shared.performDetentTick()
        SoundEffectManager.shared.playAccent()
        if let id = selectedSessionID, !id.isEmpty {
            manualPinnedSessionID = id
        }

        if let target = Self.runningScriptablePlayer(for: appBundleID) {
            runAppleScriptTransport(appName: target.appName, command: "previous track")
            _ = helperBridge.sendCommand("sync")
            return
        }

        let cmd = playingPID > 0 ? "previous \(playingPID)" : "previous"
        if helperBridge.sendCommand(cmd) {
            return
        }
        if let send = sendCommandFunc, send(5, nil) {
            return
        }
        sendSystemMediaKey(key: 18)
    }

    private func runAppleScriptTransport(appName: String, command: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let script = "tell application \"\(appName)\" to \(command)"
            if let appleScript = NSAppleScript(source: script) {
                var err: NSDictionary?
                appleScript.executeAndReturnError(&err)
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 120_000_000)
                self?.syncNow()
            }
        }
    }

    // MARK: - Playback Scrubbing & Seeking

    public func liveElapsedTime(at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Double {
        if isInteractiveScrubbing {
            return liveScrubTime
        }
        return playbackAnchor.elapsed(at: uptime)
    }

    public func liveProgressFraction(at uptime: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Double {
        guard duration > 0.0 else { return 0.0 }
        return max(0.0, min(1.0, liveElapsedTime(at: uptime) / duration))
    }

    public var progressFraction: Double {
        liveProgressFraction()
    }

    public var formattedElapsedTime: String {
        formatTime(liveElapsedTime())
    }

    public var formattedDuration: String {
        formatTime(duration)
    }

    public var formattedScrubDelta: String? {
        guard isInteractiveScrubbing, abs(activeScrubDeltaSeconds) >= 0.5 else { return nil }
        let sign = activeScrubDeltaSeconds >= 0 ? "+" : "-"
        return "\(sign)\(formatTime(abs(activeScrubDeltaSeconds)))"
    }

    public func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && !seconds.isNaN && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public func updateInteractiveScrub(deltaSeconds: Double, hapticStepSeconds: Double = 5.0) {
        let now = ProcessInfo.processInfo.systemUptime
        if !isInteractiveScrubbing {
            scrubStartElapsedSeconds = liveElapsedTime(at: now)
            lastLiveSeekDispatchedSeconds = scrubStartElapsedSeconds
            lastLiveSeekDispatchUptime = now
        }
        let maxDur = duration > 0.0 ? duration : 3600.0
        let baseTime = isInteractiveScrubbing ? liveScrubTime : scrubStartElapsedSeconds
        let newTime = max(0.0, min(maxDur, baseTime + deltaSeconds))
        lastScrubDeltaDirection += deltaSeconds
        activeScrubDeltaSeconds = newTime - scrubStartElapsedSeconds
        applyInteractiveScrubPreview(toSeconds: newTime, hapticStepSeconds: hapticStepSeconds, commitDelay: 0.16)

        // Throttled live streaming preview seek so players jump in real time during long scrubs
        if (now - lastLiveSeekDispatchUptime) >= 0.16 && abs(newTime - lastLiveSeekDispatchedSeconds) >= 0.75 {
            lastLiveSeekDispatchUptime = now
            lastLiveSeekDispatchedSeconds = newTime
            dispatchSeekTransport(to: newTime)
        }
    }

    public func previewInteractiveScrub(toFraction fraction: Double) {
        guard duration > 0.0 else { return }
        if !isInteractiveScrubbing {
            scrubStartElapsedSeconds = liveElapsedTime()
        }
        let clamped = max(0.0, min(1.0, fraction))
        let target = clamped * duration
        activeScrubDeltaSeconds = target - scrubStartElapsedSeconds
        applyInteractiveScrubPreview(toSeconds: target, hapticStepSeconds: 5.0, commitDelay: nil)
    }

    private func applyInteractiveScrubPreview(
        toSeconds newTime: Double,
        hapticStepSeconds: Double,
        commitDelay: TimeInterval?
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        isInteractiveScrubbing = true
        liveScrubTime = newTime
        self.elapsedTime = newTime
        self.lastElapsedUpdateTime = now

        let safeStep = max(0.5, hapticStepSeconds)
        let currentDetent = Int(floor(newTime / safeStep))
        if currentDetent != lastHapticDetentSecond && (now - lastHapticFireUptime) >= 0.045 {
            lastHapticDetentSecond = currentDetent
            lastHapticFireUptime = now
            HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
        }

        scrubCommitDebounceWorkItem?.cancel()
        scrubCommitDebounceWorkItem = nil

        if let delay = commitDelay {
            let item = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    self?.commitInteractiveScrub()
                }
            }
            scrubCommitDebounceWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    public func commitInteractiveScrub() {
        scrubCommitDebounceWorkItem?.cancel()
        scrubCommitDebounceWorkItem = nil
        guard isInteractiveScrubbing else { return }
        let origin = scrubStartElapsedSeconds
        let target = liveScrubTime
        isInteractiveScrubbing = false
        activeScrubDeltaSeconds = 0.0
        lastScrubDeltaDirection = 0.0
        seek(to: target, originSeconds: origin)
    }

    public func seek(to seconds: Double, originSeconds: Double? = nil) {
        let maxDuration = duration > 0 ? duration : 3600.0
        let clamped = max(0.0, min(maxDuration, seconds))
        let nowUptime = ProcessInfo.processInfo.systemUptime
        if let id = selectedSessionID, !id.isEmpty {
            manualPinnedSessionID = id
        }
        self.pendingSeekOriginSeconds = originSeconds ?? liveElapsedTime(at: nowUptime)
        self.pendingSeekTargetSeconds = clamped
        self.ignoreElapsedUpdatesUntil = nowUptime + 1.25
        self.elapsedTime = clamped
        self.lastElapsedUpdateTime = nowUptime
        self.playbackAnchor = PlaybackClockAnchor(
            anchorElapsed: clamped,
            anchorUptime: nowUptime,
            duration: self.duration,
            playbackRate: self.playbackAnchor.playbackRate,
            isPlaying: self.isPlaying
        )

        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
        SoundEffectManager.shared.playAccent(enabled: AppState.shared.isSoundEnabled)

        dispatchSeekTransport(to: clamped)
        syncSideDockEngineNowPlaying()
    }

    private func dispatchSeekTransport(to clamped: Double) {
        let seekCmd = playingPID > 0
            ? "seek \(playingPID) \(String(format: "%.2f", clamped))"
            : "seek \(String(format: "%.2f", clamped))"
        let sentToHelper = helperBridge.sendCommand(seekCmd)

        let isScriptableDesktopPlayer = Self.runningScriptablePlayer(for: appBundleID) != nil

        if !sentToHelper, let setElapsed = setElapsedTimeFunc {
            setElapsed(clamped)
        }

        if !sentToHelper || isScriptableDesktopPlayer {
            seekViaAppleScript(targetSeconds: clamped)
        }
    }

    public func seekToProgress(fraction: Double) {
        guard duration > 0.0 else { return }
        seek(to: max(0.0, min(1.0, fraction)) * duration)
    }

    public func skipForward(seconds: Double = 10.0) {
        seek(to: elapsedTime + seconds)
    }

    public func skipBackward(seconds: Double = 10.0) {
        seek(to: max(0.0, elapsedTime - seconds))
    }

    private func seekViaAppleScript(targetSeconds: Double) {
        guard let target = Self.runningScriptablePlayer(for: appBundleID) else { return }
        let targetApp = target.appName
        DispatchQueue.global(qos: .userInitiated).async {
            let script = "tell application \"\(targetApp)\" to set player position to \(targetSeconds)"
            if let appleScript = NSAppleScript(source: script) {
                var err: NSDictionary?
                appleScript.executeAndReturnError(&err)
            }
        }
    }

    public func activateCurrentApp() {
        guard !appBundleID.isEmpty else { return }
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID).first {
            app.activate()
        } else if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: appBundleID) {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    private func sendSystemMediaKey(key: Int32) {
        let downEvent = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: 0xa00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: Int((key << 16) | (0xa << 8)),
            data2: -1
        )
        downEvent?.cgEvent?.post(tap: .cghidEventTap)

        let upEvent = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: 0xb00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,
            data1: Int((key << 16) | (0xb << 8)),
            data2: -1
        )
        upEvent?.cgEvent?.post(tap: .cghidEventTap)
    }
}
