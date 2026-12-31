import AppKit
import Foundation
import CoreAudio
import MacStashCore

extension NowPlayingManager {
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

    func updateRhythmEngineState() {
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

    func startPlaybackProgressTimer() {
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

    func startRhythmEngine() {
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

    func stepRhythmEnvelope() {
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

    static func runningScriptablePlayer(for bundleID: String) -> (bundleID: String, appName: String)? {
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

    func loadFallbackMediaRemoteFramework() {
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

    func refreshNowPlayingFallback() {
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

    func runAppleScriptTransport(appName: String, command: String) {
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

    func applyInteractiveScrubPreview(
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

    func dispatchSeekTransport(to clamped: Double) {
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

    func seekViaAppleScript(targetSeconds: Double) {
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

    func sendSystemMediaKey(key: Int32) {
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
