import Foundation
import AppKit
import SwiftUI
import Combine
import OSLog
import MacStashCore
import SideDockEngine

/// Manages system-wide audio media playback detection, track metadata, album artwork,
/// dominant artwork color tint extraction (`artworkTint`), live CoreAudio spectrum + rhythm levels,
/// multi-session selection, and per-PID transport controls across macOS apps and browsers.
@MainActor
public final class NowPlayingManager: ObservableObject {
    public static let shared = NowPlayingManager()

    public static let defaultPrimaryTint = Color(red: 1.0, green: 0.40, blue: 0.06)
    public static let defaultSecondaryTint = Color(red: 1.0, green: 0.68, blue: 0.16)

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
    @Published public private(set) var audioLevels: [CGFloat] = [0.18, 0.18, 0.18, 0.18, 0.18]
    @Published public private(set) var sessions: [NowPlayingSession] = []
    @Published public var selectedSessionID: String? = nil
    @Published public private(set) var sessionSwitchDirection: Int = 1
    @Published public var isInteractiveScrubbing: Bool = false
    @Published public var liveScrubTime: Double = 0.0

    private var sessionArtworkCache: [String: (image: NSImage?, primary: Color, secondary: Color)] = [:]
    private var lastKnownPlayingBySessionID: [String: Bool] = [:]
    private var manualPinnedSessionID: String?

    private var scrubCommitDebounceWorkItem: DispatchWorkItem?
    private var lastHapticDetentSecond: Int = -1
    private var ignoreElapsedUpdatesUntil: TimeInterval = 0
    private var pendingSeekTargetSeconds: Double?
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
    private var smoothedBands: [Double] = [0.18, 0.18, 0.18, 0.18, 0.18]
    private var beatPhase: Double = 0.0
    private var trackSeed: Double = 1.0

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

    private init() {
        configureSideDockMediaBridge()
        configureHelperBridge()
        loadFallbackMediaRemoteFramework()
        helperBridge.startIfPossible()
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
            case "toggle":
                self.togglePlayPause()
            case "play":
                if !self.isPlaying { self.togglePlayPause() }
            case "pause":
                if self.isPlaying { self.togglePlayPause() }
            case "next":
                self.nextTrack()
            case "previous":
                self.previousTrack()
            default:
                break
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
        rhythmTimer?.invalidate()
        rhythmTimer = nil
        playbackProgressTimer?.invalidate()
        playbackProgressTimer = nil
        systemAudioTap.stop()
        helperBridge.shutdown()
    }

    // MARK: - Helper Snapshot Parsing & Multi-Session Selection

    private func parseHelperJSONLine(_ lineData: Data) {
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
        helperBridge.resetFailureCounter()

        let rawSessions = (dict["sessions"] as? [[String: Any]]) ?? []
        var parsedSessions: [NowPlayingSession] = []
        if !rawSessions.isEmpty {
            parsedSessions = rawSessions.compactMap { parseSession(from: $0) }
        } else if let single = parseSession(from: dict), !single.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (single.isPlaying && single.duration > 0) {
            parsedSessions = [single]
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
    }

    private func parseSession(from dict: [String: Any]) -> NowPlayingSession? {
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
        let artworkUnchanged = (dict["artworkUnchanged"] as? Bool) ?? false
        let hasArtwork = dict["hasArtwork"] as? Bool
        let sessionID = (dict["sessionID"] as? String) ?? "\(newPID):\(newBundleID)"

        let transition = NowPlayingArtworkPolicy.resolveHelperTransition(
            artworkBase64: dict["artworkBase64"] as? String,
            artworkUnchanged: artworkUnchanged,
            hasArtwork: hasArtwork
        )
        let resolvedArtwork: (image: NSImage?, primary: Color, secondary: Color)
        switch transition {
        case .set(let imgData):
            if let image = NSImage(data: imgData) {
                let extracted = Self.extractDominantTint(from: image)
                resolvedArtwork = (image, extracted.primary, extracted.secondary)
            } else {
                resolvedArtwork = (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
            }
        case .keepExisting:
            resolvedArtwork = sessionArtworkCache[sessionID]
                ?? (sessionID == selectedSessionID
                    ? (self.artworkImage, self.artworkTint, self.artworkSecondaryTint)
                    : (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint))
        case .clear:
            resolvedArtwork = (nil, Self.defaultPrimaryTint, Self.defaultSecondaryTint)
        }
        sessionArtworkCache[sessionID] = resolvedArtwork

        return NowPlayingSession(
            id: sessionID,
            pid: newPID,
            title: newTitle,
            artist: newArtist,
            album: newAlbum,
            appName: newAppName,
            appBundleID: newBundleID,
            rawBundleID: rawBundle,
            parentBundleID: parentBundle,
            isPrimaryClient: isPrimary,
            duration: newDuration,
            elapsedTime: newElapsed,
            hasElapsedTime: hasElapsedField,
            isPlaying: newPlaying,
            artworkImage: resolvedArtwork.image,
            artworkTint: resolvedArtwork.primary,
            artworkSecondaryTint: resolvedArtwork.secondary
        )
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
            self.pendingPlaybackToggleExpected = nil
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
            nowUptime: nowUptime
        )
        self.pendingSeekTargetSeconds = elapsedResolution.nextPendingSeekTarget
        if elapsedResolution.nextPendingSeekTarget == nil && !self.isInteractiveScrubbing {
            self.ignoreElapsedUpdatesUntil = 0
        }
        if elapsedResolution.shouldUpdateTimestamp {
            self.elapsedTime = elapsedResolution.elapsedTime
            self.lastElapsedUpdateTime = nowUptime
        }

        self.hasMedia = !session.title.isEmpty || playResolution.isPlaying
        self.artworkImage = session.artworkImage
        self.artworkTint = session.artworkTint
        self.artworkSecondaryTint = session.artworkSecondaryTint
        updateRhythmEngineState()
        syncSideDockEngineNowPlaying()
    }

    private func clearActiveSession() {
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
        case .keepExisting:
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

    public static func extractDominantTint(from image: NSImage) -> (primary: Color, secondary: Color) {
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
            systemAudioTap.startIfNeeded()
            if rhythmTimer == nil {
                startRhythmEngine()
            }
        } else {
            rhythmTimer?.invalidate()
            rhythmTimer = nil
            systemAudioTap.stop()
            smoothedBands = [0.18, 0.18, 0.18, 0.18, 0.18]
            audioLevels = [0.18, 0.18, 0.18, 0.18, 0.18]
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
                if self.lastElapsedUpdateTime > 0 {
                    let dt = now - self.lastElapsedUpdateTime
                    if dt > 0 && dt < 2.5 {
                        self.elapsedTime = min(self.duration, self.elapsedTime + dt)
                    }
                }
                self.lastElapsedUpdateTime = now
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.playbackProgressTimer = timer
    }

    private func startRhythmEngine() {
        rhythmTimer?.invalidate()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.stepRhythmEnvelope()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.rhythmTimer = timer
    }

    private func stepRhythmEnvelope() {
        guard isPlaying else { return }

        if let tapBands = systemAudioTap.readBands() {
            smoothedBands = tapBands
            audioLevels = tapBands.map { CGFloat($0) }
            return
        }

        let dt = 1.0 / 30.0
        beatPhase += dt * (2.15 * trackSeed)

        let kickPulse = pow(max(0.0, sin(beatPhase * .pi)), 2.6)
        let offBeat = pow(max(0.0, sin((beatPhase * 2.0 + 0.35) * .pi)), 3.2)
        let groove = (sin(beatPhase * 0.75) + 1.0) * 0.5

        let bandFreqs: [Double] = [3.4, 4.9, 6.3, 5.5, 7.8]
        let bandPhases: [Double] = [0.0, 1.1, 2.3, 3.6, 4.7]
        let bandWeights: [Double] = [
            0.78 * kickPulse + 0.22 * groove,
            0.55 * kickPulse + 0.45 * offBeat,
            0.40 * kickPulse + 0.60 * offBeat,
            0.30 * kickPulse + 0.70 * groove,
            0.25 * groove + 0.75 * offBeat
        ]

        let volScale = Double(max(0.78, min(1.0, AudioManager.shared.volume)))

        for i in 0..<5 {
            let osc1 = (sin(beatPhase * bandFreqs[i] + bandPhases[i]) + 1.0) * 0.5
            let osc2 = (cos(beatPhase * (bandFreqs[i] * 0.67) - bandPhases[i] * 1.3) + 1.0) * 0.5
            let rawEnergy = (osc1 * 0.45 + osc2 * 0.20 + bandWeights[i] * 0.35) * volScale
            let shaped = pow(max(0.0, min(1.0, rawEnergy)), 0.82)
            let target = max(0.18, min(1.0, 0.14 + shaped * 0.96))

            let alpha = target > smoothedBands[i] ? 0.64 : 0.28
            smoothedBands[i] += (target - smoothedBands[i]) * alpha
        }

        audioLevels = smoothedBands.map { CGFloat($0) }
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
                            guard let self = self,
                                  self.isPlaying,
                                  !self.isInteractiveScrubbing,
                                  ProcessInfo.processInfo.systemUptime >= self.ignoreElapsedUpdatesUntil else { return }
                            self.elapsedTime = self.duration > 0 ? min(self.duration, pos) : pos
                            self.lastElapsedUpdateTime = ProcessInfo.processInfo.systemUptime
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
        pendingPlaybackToggleExpected = nextState
        pendingPlaybackToggleExpireUptime = nowUptime + 0.65
        isPlaying = nextState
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

    public var progressFraction: Double {
        guard duration > 0.0 else { return 0.0 }
        return max(0.0, min(1.0, elapsedTime / duration))
    }

    public var formattedElapsedTime: String {
        formatTime(elapsedTime)
    }

    public var formattedDuration: String {
        formatTime(duration)
    }

    private func formatTime(_ seconds: Double) -> String {
        guard seconds.isFinite && !seconds.isNaN && seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public func updateInteractiveScrub(deltaSeconds: Double) {
        let maxDur = duration > 0.0 ? duration : 3600.0
        let baseTime = isInteractiveScrubbing ? liveScrubTime : elapsedTime
        let newTime = max(0.0, min(maxDur, baseTime + deltaSeconds))
        lastScrubDeltaDirection += deltaSeconds
        applyInteractiveScrubPreview(toSeconds: newTime, commitDelay: 0.22)
    }

    public func previewInteractiveScrub(toFraction fraction: Double) {
        guard duration > 0.0 else { return }
        let clamped = max(0.0, min(1.0, fraction))
        applyInteractiveScrubPreview(toSeconds: clamped * duration, commitDelay: nil)
    }

    private func applyInteractiveScrubPreview(toSeconds newTime: Double, commitDelay: TimeInterval?) {
        isInteractiveScrubbing = true
        liveScrubTime = newTime
        self.elapsedTime = newTime
        self.lastElapsedUpdateTime = ProcessInfo.processInfo.systemUptime

        let currentDetent = Int(newTime / 5.0)
        if currentDetent != lastHapticDetentSecond {
            lastHapticDetentSecond = currentDetent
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
        let target = liveScrubTime
        isInteractiveScrubbing = false
        lastScrubDeltaDirection = 0.0
        seek(to: target)
    }

    public func seek(to seconds: Double) {
        let maxDuration = duration > 0 ? duration : 3600.0
        let clamped = max(0.0, min(maxDuration, seconds))
        let nowUptime = ProcessInfo.processInfo.systemUptime
        if let id = selectedSessionID, !id.isEmpty {
            manualPinnedSessionID = id
        }
        self.pendingSeekTargetSeconds = clamped
        self.ignoreElapsedUpdatesUntil = nowUptime + 1.15
        self.elapsedTime = clamped
        self.lastElapsedUpdateTime = nowUptime

        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
        SoundEffectManager.shared.playAccent(enabled: AppState.shared.isSoundEnabled)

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
