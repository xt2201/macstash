import SwiftUI
import Combine
import CoreGraphics
import MacStashCore
import SideDockCore
import SideDockWidgets
import SideDockSystem

@MainActor
public final class AppState: ObservableObject {
    public static let shared = AppState()

    // Domain & Hardware Services
    public let audio = AudioManager.shared
    public let bluetooth = BluetoothManager.shared
    public let nowPlaying = NowPlayingManager.shared
    public let keyboard = KeyboardBrightnessManager.shared
    public let keepAwake = KeepAwakeManager.shared
    public let radialLauncher = RadialLauncherManager.shared
    public let screenshotShelf = ScreenshotShelfManager.shared
    public let updater = AutoUpdateManager.shared
    public let profiles = AppProfileManager.shared
    public let haptics = HapticManager.shared
    public let sound = SoundEffectManager.shared
    public let sideDock = SideDockManager.shared

    public let persistence = SettingsPersistenceService()
    public let brightnessService = CompositeBrightnessService()
    public let pomodoroEngine = PomodoroEngine()
    public let notificationService = SystemNotificationService()

    // MARK: - Persisted Settings

    private var isSyncingSettings: Bool = false

    @Published public var settings: AppSettings {
        didSet {
            scheduleSaveSettings()
            let lang = AppLanguage(rawValue: settings.language) ?? .system
            LocalizationService.shared.setLanguage(lang)
            let newEffective = LocalizationService.shared.effectiveLanguage
            if effectiveLanguage != newEffective {
                effectiveLanguage = newEffective
            }
            applyPomodoroSettings()
            syncMirroredProperties(from: oldValue)
        }
    }

    private func syncMirroredProperties(from old: AppSettings) {
        guard !isSyncingSettings else { return }
        isSyncingSettings = true
        defer { isSyncingSettings = false }

        if isEnabled != settings.isEnabled { isEnabled = settings.isEnabled }
        if isCornerDialsEnabled != settings.isCornerDialsEnabled { isCornerDialsEnabled = settings.isCornerDialsEnabled }
        if isEdgeSlidersEnabled != settings.isEdgeSlidersEnabled { isEdgeSlidersEnabled = settings.isEdgeSlidersEnabled }
        if edgeBarShowMediaControls != settings.edgeBarShowMediaControls { edgeBarShowMediaControls = settings.edgeBarShowMediaControls }
        if edgeBarVisualizerEnabled != settings.edgeBarVisualizerEnabled { edgeBarVisualizerEnabled = settings.edgeBarVisualizerEnabled }
        if onlyOuterCorners != settings.onlyOuterCorners { onlyOuterCorners = settings.onlyOuterCorners }
        if cornerDisplayTarget != settings.cornerDisplayTarget { cornerDisplayTarget = settings.cornerDisplayTarget }
        if scrollAdjustmentEnabled != settings.scrollAdjustmentEnabled { scrollAdjustmentEnabled = settings.scrollAdjustmentEnabled }
        if cornerSensitivityRadius != settings.cornerSensitivityPoints { cornerSensitivityRadius = settings.cornerSensitivityPoints }
        if cornerDwellDelay != settings.cornerDwellDelaySeconds { cornerDwellDelay = settings.cornerDwellDelaySeconds }
        if edgeSliderPlacement != settings.edgeSliderPlacement { edgeSliderPlacement = settings.edgeSliderPlacement }
        if edgeSliderPosition != settings.edgeSliderPosition { edgeSliderPosition = settings.edgeSliderPosition }
        if isSoundEnabled != settings.isSoundEnabled { isSoundEnabled = settings.isSoundEnabled }
        if soundVolume != settings.soundVolume { soundVolume = settings.soundVolume }
        if old.keepAwakeDefaultMinutes != settings.keepAwakeDefaultMinutes {
            keepAwake.syncDefaultDuration(fromSettings: settings.keepAwakeDefaultMinutes)
        }
        if radialLauncher.config.isEnabled != settings.isRadialLauncherEnabled {
            radialLauncher.config.isEnabled = settings.isRadialLauncherEnabled
            if !settings.isRadialLauncherEnabled && radialLauncher.isPresented {
                ScreenManager.shared.dismissRadialLauncher()
            }
        }
        if old.isScreenshotShelfEnabled != settings.isScreenshotShelfEnabled || old.screenshotShelfConfig != settings.screenshotShelfConfig || old.isEnabled != settings.isEnabled {
            let effectiveShelfEnabled = settings.isEnabled && settings.isScreenshotShelfEnabled
            screenshotShelf.applySettings(
                isEnabled: effectiveShelfEnabled,
                config: settings.screenshotShelfConfig
            )
            if !effectiveShelfEnabled || !settings.screenshotShelfConfig.isEnabled {
                ScreenshotShelfPanelController.shared.dismissShelf(force: true)
                ScreenshotShelfPanelController.shared.dismissEdgePeek()
            }
        }
        if old.debugLoggingEnabled != settings.debugLoggingEnabled {
            AppLogger.setVerboseDebugEnabled(settings.debugLoggingEnabled)
        }
        if old.isEnabled && !settings.isEnabled {
            ScreenManager.shared.resetAllInstances(reason: .appDeactivated)
            ScreenManager.shared.dismissRadialLauncher()
            ScreenManager.shared.dismissCursorPalette()
            ScreenshotShelfPanelController.shared.dismissShelf(force: true)
            ScreenshotShelfPanelController.shared.dismissEdgePeek()
        }
        if appProfiles != settings.appProfiles {
            appProfiles = settings.appProfiles.isEmpty ? [.defaultProfile] : settings.appProfiles
            evaluateActiveProfile(bundleId: profiles.currentBundleId)
        }
        let parsedHaptic = HapticIntensity(rawValue: settings.hapticIntensity.capitalized) ?? .medium
        if hapticIntensity != parsedHaptic { hapticIntensity = parsedHaptic }

        let overlayLayoutChanged = old.dialRadiusPoints != settings.dialRadiusPoints
            || old.isEdgeSlidersEnabled != settings.isEdgeSlidersEnabled
            || old.onlyOuterCorners != settings.onlyOuterCorners
            || old.edgeSliderPlacement != settings.edgeSliderPlacement
            || old.edgeSliderPosition != settings.edgeSliderPosition

        if overlayLayoutChanged {
            ScreenManager.shared.reconfigureOverlays()
        }

        let hotKeysChanged = old.isEnabled != settings.isEnabled
            || old.isScreenshotShelfEnabled != settings.isScreenshotShelfEnabled
            || old.screenshotShelfConfig.isEnabled != settings.screenshotShelfConfig.isEnabled
            || old.screenshotShelfShortcut != settings.screenshotShelfShortcut
            || old.isRadialLauncherEnabled != settings.isRadialLauncherEnabled
            || old.radialLauncherShortcut != settings.radialLauncherShortcut
            || old.isCursorPaletteEnabled != settings.isCursorPaletteEnabled
            || old.cursorPaletteShortcut != settings.cursorPaletteShortcut
            || old.secondDockShortcut != settings.secondDockShortcut

        if hotKeysChanged {
            ScreenManager.shared.syncGlobalHotKeys()
        }
    }

    public var resolvedColorScheme: ColorScheme? {
        switch settings.appearanceTheme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    public var effectiveHapticIntensity: HapticIntensity {
        settings.hapticFeedbackEnabled ? hapticIntensity : .off
    }

    private func scheduleSaveSettings() {
        settingsSaveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            self.persistence.saveSettings(self.settings)
        }
        settingsSaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    @Published public var effectiveLanguage: String = "en"

    public nonisolated func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    @Published public var isEnabled: Bool = true {
        didSet { if !isSyncingSettings { settings.isEnabled = isEnabled } }
    }
    @Published public var isCornerDialsEnabled: Bool = true {
        didSet { if !isSyncingSettings { settings.isCornerDialsEnabled = isCornerDialsEnabled } }
    }
    @Published public var isEdgeSlidersEnabled: Bool = true {
        didSet {
            if !isSyncingSettings {
                settings.isEdgeSlidersEnabled = isEdgeSlidersEnabled
                if isEdgeSlidersEnabled && edgeSliderPlacement == .none {
                    edgeSliderPlacement = .both
                }
            }
        }
    }
    @Published public var edgeBarShowMediaControls: Bool = true {
        didSet { if !isSyncingSettings { settings.edgeBarShowMediaControls = edgeBarShowMediaControls } }
    }
    @Published public var edgeBarVisualizerEnabled: Bool = true {
        didSet { if !isSyncingSettings { settings.edgeBarVisualizerEnabled = edgeBarVisualizerEnabled } }
    }
    @Published public var onlyOuterCorners: Bool = false {
        didSet { if !isSyncingSettings { settings.onlyOuterCorners = onlyOuterCorners } }
    }
    @Published public var cornerDisplayTarget: HotCornerDisplayTarget = .builtIn {
        didSet { if !isSyncingSettings { settings.cornerDisplayTarget = cornerDisplayTarget } }
    }
    @Published public var scrollAdjustmentEnabled: Bool = true {
        didSet { if !isSyncingSettings { settings.scrollAdjustmentEnabled = scrollAdjustmentEnabled } }
    }
    @Published public var cornerSensitivityRadius: CGFloat = Defaults.HotCorner.defaultHitZoneSizePoints {
        didSet { if !isSyncingSettings { settings.cornerSensitivityPoints = cornerSensitivityRadius } }
    }
    @Published public var cornerDwellDelay: TimeInterval = Defaults.HotCorner.defaultDwellDelaySeconds {
        didSet { if !isSyncingSettings { settings.cornerDwellDelaySeconds = cornerDwellDelay } }
    }
    @Published public var edgeSliderPlacement: EdgeSliderPlacement = .both {
        didSet {
            if !isSyncingSettings {
                settings.edgeSliderPlacement = edgeSliderPlacement
            }
        }
    }
    @Published public var edgeSliderPosition: EdgePosition = Defaults.EdgeSliders.defaultPosition {
        didSet {
            if !isSyncingSettings {
                settings.edgeSliderPosition = edgeSliderPosition
            }
        }
    }
    @Published public var isSoundEnabled: Bool = true {
        didSet { if !isSyncingSettings { settings.isSoundEnabled = isSoundEnabled } }
    }
    @Published public var soundVolume: Float = Defaults.Audio.defaultSoundVolume {
        didSet { if !isSyncingSettings { settings.soundVolume = soundVolume } }
    }
    @Published public var hapticIntensity: HapticIntensity = .medium {
        didSet { if !isSyncingSettings { settings.hapticIntensity = hapticIntensity.rawValue.lowercased() } }
    }

    @Published public var appProfiles: [AppProfile] {
        didSet {
            if !isSyncingSettings {
                settings.appProfiles = appProfiles.isEmpty ? [.defaultProfile] : appProfiles
            }
        }
    }
    @Published public var activeProfile: AppProfile

    // MARK: - Dynamic UI State

    @Published public var activeCorner: CornerPosition? = nil
    @Published public var activeDisplayID: CGDirectDisplayID = 0
    @Published public var isLeftSliderActive: Bool = false
    @Published public var isRightSliderActive: Bool = false
    @Published public var liveLeftSliderValue: Float? = nil
    @Published public var liveRightSliderValue: Float? = nil
    public var liveEdgeSliderValue: Float? {
        get { liveRightSliderValue ?? liveLeftSliderValue }
        set {
            liveRightSliderValue = newValue
            liveLeftSliderValue = newValue
        }
    }
    @Published public var isAudioDevicePickerPresented: Bool = false
    @Published public var isCursorPalettePresented: Bool = false
    @Published public var activeQuickHub: CornerQuickHubKind? = nil
    @Published public var activeQuickHubCorner: CornerPosition? = nil
    @Published public var activeQuickHubDisplayID: CGDirectDisplayID = 0
    @Published public var blackoutDisplayUUIDs: Set<String> = []
    @Published public var requestedSettingsTab: String? = nil

    private var cachedDisplays: [DisplayInfo] = []
    private var settingsSaveWorkItem: DispatchWorkItem?
    private var preBlackoutBrightnessByUUID: [String: Float] = [:]
    private var preKeyboardOffLevel: Float = 0.5

    // Pomodoro dynamic published properties
    @Published public var pomodoroRemainingSeconds: TimeInterval = TimeInterval(Defaults.Pomodoro.defaultFocusDurationSeconds)
    @Published public var pomodoroProgress: Double = 1.0
    @Published public var isPomodoroRunning: Bool = false
    @Published public var isPomodoroPaused: Bool = false
    @Published public var pomodoroMode: PomodoroMode = .focus
    @Published public var pomodoroCompletedRounds: Int = 0
    @Published public var pomodoroTotalRounds: Int = Defaults.Pomodoro.defaultRoundsBeforeLongBreak

    private var cancellables = Set<AnyCancellable>()
    private var pomodoroTimer: Timer?
    private var hardwareSyncTimer: Timer?
    private var lastValueNotch: Int = -1
    private var pendingBrightnessByUUID: [String: (display: DisplayInfo, level: Float)] = [:]
    private var inFlightBrightnessUUIDs: Set<String> = []
    private var lastBrightnessWriteUptimeByUUID: [String: TimeInterval] = [:]
    private var lastVolumeWriteUptime: TimeInterval = 0

    private init() {
        let loaded = persistence.loadSettings()
        self.settings = loaded

        let lang = AppLanguage(rawValue: loaded.language) ?? .system
        LocalizationService.shared.setLanguage(lang)
        self.effectiveLanguage = LocalizationService.shared.effectiveLanguage

        self.isEnabled = loaded.isEnabled
        self.isCornerDialsEnabled = loaded.isCornerDialsEnabled
        self.isEdgeSlidersEnabled = loaded.isEdgeSlidersEnabled
        self.edgeBarShowMediaControls = loaded.edgeBarShowMediaControls
        self.edgeBarVisualizerEnabled = loaded.edgeBarVisualizerEnabled
        self.onlyOuterCorners = loaded.onlyOuterCorners
        self.cornerDisplayTarget = loaded.cornerDisplayTarget
        self.scrollAdjustmentEnabled = loaded.scrollAdjustmentEnabled
        self.cornerSensitivityRadius = loaded.cornerSensitivityPoints
        self.cornerDwellDelay = loaded.cornerDwellDelaySeconds
        self.isSoundEnabled = loaded.isSoundEnabled
        self.soundVolume = loaded.soundVolume
        self.edgeSliderPlacement = loaded.edgeSliderPlacement
        self.edgeSliderPosition = loaded.edgeSliderPosition
        self.hapticIntensity = HapticIntensity(rawValue: loaded.hapticIntensity.capitalized) ?? .medium

        AppLogger.setVerboseDebugEnabled(loaded.debugLoggingEnabled)

        let resolvedProfiles = loaded.appProfiles.isEmpty ? [AppProfile.defaultProfile] : loaded.appProfiles
        self.appProfiles = resolvedProfiles
        self.activeProfile = resolvedProfiles.first(where: { $0.bundleIdentifier == nil }) ?? resolvedProfiles[0]

        self.keepAwake.syncDefaultDuration(fromSettings: loaded.keepAwakeDefaultMinutes)
        self.keepAwake.onDefaultDurationChanged = { [weak self] minutes in
            guard let self, self.settings.keepAwakeDefaultMinutes != minutes else { return }
            self.settings.keepAwakeDefaultMinutes = minutes
        }

        applyPomodoroSettings()
        restorePomodoroSnapshot()
        syncPomodoroProperties()

        PomodoroSharedBridge.shared.onToggle = { [weak self] in
            self?.togglePomodoro()
        }
        PomodoroSharedBridge.shared.onReset = { [weak self] in
            self?.resetPomodoro()
        }
        PomodoroSharedBridge.shared.onSkip = { [weak self] in
            self?.skipPomodoroMode()
        }
        PomodoroSharedBridge.shared.onSetMode = { [weak self] mode in
            self?.setPomodoroMode(mode)
        }

        for (_, profile) in loaded.displayBrightnessProfiles {
            brightnessService.setProfile(profile)
        }
        self.cachedDisplays = brightnessService.queryConnectedDisplays()

        setupSubscribers()
        updatePomodoroTimerState()
        setupSystemWakeObserver()
        setupHardwareSyncTimer()

        sideDock.onOpenSettings = { [weak self] in
            self?.requestedSettingsTab = "Second Dock"
        }
    }

    private func setupSubscribers() {
        profiles.$currentBundleId
            .sink { [weak self] bundleId in
                self?.evaluateActiveProfile(bundleId: bundleId)
            }
            .store(in: &cancellables)

        keyboard.objectWillChange
            .sink { [weak self] in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        audio.objectWillChange
            .sink { [weak self] in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        sideDock.objectWillChange
            .sink { [weak self] in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        radialLauncher.objectWillChange
            .sink { [weak self] in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    public func recalculateActiveProfile() {
        evaluateActiveProfile(bundleId: profiles.currentBundleId)
    }

    private func evaluateActiveProfile(bundleId: String) {
        let target = bundleId.lowercased()
        if let matching = appProfiles.first(where: { ($0.bundleIdentifier?.lowercased() == target) && $0.isEnabled }) {
            self.activeProfile = matching
        } else if let def = appProfiles.first(where: { $0.bundleIdentifier == nil }) {
            self.activeProfile = def
        }
    }

    private func updatePomodoroTimerState() {
        if pomodoroEngine.state.isRunning {
            guard pomodoroTimer == nil else { return }
            let timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.tickPomodoro()
                }
            }
            RunLoop.main.add(timer, forMode: .common)
            pomodoroTimer = timer
        } else {
            pomodoroTimer?.invalidate()
            pomodoroTimer = nil
        }
    }

    private func setupSystemWakeObserver() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tickPomodoro()
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.cachedDisplays = self.brightnessService.queryConnectedDisplays()
            }
        }
    }

    public func connectedDisplays(forceRefresh: Bool = false) -> [DisplayInfo] {
        if forceRefresh || cachedDisplays.isEmpty {
            cachedDisplays = brightnessService.queryConnectedDisplays()
        }
        return cachedDisplays
    }

    public func applyPomodoroSettings() {
        pomodoroEngine.configure(
            focusDurationSeconds: TimeInterval(settings.pomodoroFocusDurationMinutes * 60),
            shortBreakDurationSeconds: TimeInterval(settings.pomodoroShortBreakMinutes * 60),
            longBreakDurationSeconds: TimeInterval(settings.pomodoroLongBreakMinutes * 60),
            roundsBeforeLongBreak: settings.pomodoroRoundsBeforeLongBreak,
            autoStartBreaks: settings.pomodoroAutoStartBreaks
        )
        self.pomodoroTotalRounds = settings.pomodoroRoundsBeforeLongBreak
        if case .idle = pomodoroEngine.state {
            syncPomodoroProperties()
        }
    }

    public func syncPomodoroProperties() {
        pomodoroRemainingSeconds = pomodoroEngine.remainingSeconds
        pomodoroProgress = pomodoroEngine.progress
        isPomodoroRunning = pomodoroEngine.state.isRunning
        isPomodoroPaused = pomodoroEngine.state.isPaused
        pomodoroMode = pomodoroEngine.mode
        pomodoroCompletedRounds = pomodoroEngine.completedRounds
        pomodoroTotalRounds = pomodoroEngine.roundsBeforeLongBreak
        PomodoroSharedBridge.shared.update(from: pomodoroEngine)
        updatePomodoroTimerState()
    }

    public func savePomodoroSnapshot() {
        let snap = pomodoroEngine.createSnapshot()
        if let encoded = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(encoded, forKey: "stash_pomodoroSnapshot")
        }
    }

    public func restorePomodoroSnapshot() {
        if let data = UserDefaults.standard.data(forKey: "stash_pomodoroSnapshot"),
           let snapshot = try? JSONDecoder().decode(PomodoroSnapshot.self, from: data) {
            _ = pomodoroEngine.restore(from: snapshot)
        }
    }

    public func togglePomodoro() {
        if pomodoroEngine.state.isRunning {
            pomodoroEngine.pause()
        } else {
            pomodoroEngine.resume()
        }
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func resetPomodoro(toDurationSeconds duration: TimeInterval? = nil) {
        pomodoroEngine.reset(toDurationSeconds: duration)
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func resetPomodoroRounds() {
        pomodoroEngine.resetRounds()
        syncPomodoroProperties()
        savePomodoroSnapshot()
    }

    public func skipPomodoroMode() {
        pomodoroEngine.skipToNextMode()
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func setPomodoroMode(_ mode: PomodoroMode) {
        pomodoroEngine.setMode(mode)
        syncPomodoroProperties()
        savePomodoroSnapshot()
    }

    public func updateDisplayProfile(_ profile: DisplayBrightnessProfile) {
        brightnessService.setProfile(profile)
        settings.displayBrightnessProfiles[profile.displayUUID] = profile
    }

    private func tickPomodoro() {
        guard pomodoroEngine.state.isRunning else {
            isPomodoroRunning = false
            updatePomodoroTimerState()
            return
        }
        let tickResult = pomodoroEngine.tick()
        syncPomodoroProperties()

        if tickResult.didJustComplete {
            if settings.pomodoroSoundEnabled {
                sound.playChime(enabled: isSoundEnabled)
                haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            }
            NSApp.requestUserAttention(.criticalRequest)
            savePomodoroSnapshot()

            let completedMode = tickResult.completedMode ?? .focus
            let titleKey: String
            let bodyKey: String
            switch completedMode {
            case .focus:
                titleKey = "pomodoro.notifyBreakTitle"
                bodyKey = "pomodoro.notifyBreakBody"
            case .shortBreak, .longBreak:
                titleKey = "pomodoro.notifyFocusTitle"
                bodyKey = "pomodoro.notifyFocusBody"
            }

            let title = localized(titleKey)
            let body = localized(bodyKey)

            Task {
                await notificationService.deliverNotification(
                    title: title,
                    body: body,
                    sound: settings.pomodoroSoundEnabled
                )
            }
        }
    }

    public var isMenuBarPopoverShown: Bool = false
    private var idleHardwareTickCounter: Int = 0

    private func setupHardwareSyncTimer() {
        hardwareSyncTimer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let hasActiveSurface = self.isMenuBarPopoverShown
                    || self.activeCorner != nil
                    || self.isLeftSliderActive
                    || self.isRightSliderActive
                    || self.isCursorPalettePresented
                if !hasActiveSurface {
                    self.idleHardwareTickCounter += 1
                    guard self.idleHardwareTickCounter % 4 == 0 else { return }
                } else {
                    self.idleHardwareTickCounter = 0
                }
                self.syncHardwareState(force: false)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        self.hardwareSyncTimer = t
    }

    public func syncHardwareState(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if force || (now - lastVolumeWriteUptime) >= 0.40 {
            audio.updateVolumeFromHardwareAsync(force: force)
        }
        keyboard.updateBrightnessFromHardware()
        let displays = connectedDisplays()
        for d in displays {
            if !force, let lastWrite = lastBrightnessWriteUptimeByUUID[d.uuid], (now - lastWrite) < 0.40 {
                continue
            }
            let old = brightnessService.profile(for: d.uuid)?.brightnessLevel
            let live = brightnessService.syncHardwareBrightness(for: d)
            if blackoutDisplayUUIDs.contains(d.uuid) && live > 0.03 {
                blackoutDisplayUUIDs.remove(d.uuid)
            }
            if let old = old, abs(old - live) > 0.005 {
                objectWillChange.send()
            }
        }
    }

    /// Triggers a non-blocking hardware and display refresh after UI presentation
    /// so opening the Menu Bar popover never waits on hardware IPC.
    public func refreshHardwareAsync() {
        audio.updateVolumeFromHardwareAsync(force: true)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.keyboard.updateBrightnessFromHardware()
            _ = self.connectedDisplays(forceRefresh: true)
            for d in self.cachedDisplays {
                _ = self.brightnessService.syncHardwareBrightness(for: d)
            }
            NowPlayingManager.shared.syncNow()
        }
    }

    // MARK: - Action Mapping

    public func action(for corner: CornerPosition) -> ControlAction {
        if let isEnabled = settings.cornerEnabled[corner], !isEnabled {
            return .none
        }
        if let profileAction = activeProfile.cornerActions[corner] {
            return profileAction
        }
        return settings.cornerActions[corner] ?? .none
    }

    public func getValue(for action: ControlAction, displayID: CGDirectDisplayID = 0) -> Double {
        switch action {
        case .volume:
            return Double(audio.volume)
        case .brightness:
            let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
            let displays = connectedDisplays()
            if let display = displays.first(where: { $0.id == targetID }) {
                if blackoutDisplayUUIDs.contains(display.uuid) {
                    return 0.0
                }
                if let lastWrite = lastBrightnessWriteUptimeByUUID[display.uuid],
                   (ProcessInfo.processInfo.systemUptime - lastWrite) < 0.30,
                   let pending = brightnessService.profile(for: display.uuid)?.brightnessLevel {
                    return Double(pending)
                }
                return Double(brightnessService.readBrightnessLevel(for: display))
            }
            return Double(Defaults.Brightness.defaultLevel)
        case .keyboardBrightness:
            return Double(keyboard.currentHardwareBrightness() ?? keyboard.brightness)
        case .timer:
            if pomodoroEngine.state.isRunning || isPomodoroPaused {
                return pomodoroProgress
            } else {
                let mins: Double
                switch pomodoroEngine.mode {
                case .focus:
                    mins = Double(settings.pomodoroFocusDurationMinutes)
                case .shortBreak:
                    mins = Double(settings.pomodoroShortBreakMinutes)
                case .longBreak:
                    mins = Double(settings.pomodoroLongBreakMinutes)
                }
                return max(0.02, min(1.0, mins / 60.0))
            }
        case .keepAwake:
            return keepAwake.dialProgress
        case .mediaPlayback:
            return Double(nowPlaying.progressFraction)
        case .none:
            return 0.0
        }
    }

    public func setValue(for action: ControlAction, value: Double, displayID: CGDirectDisplayID = 0) {
        let clamped = Float(max(0.0, min(1.0, value)))
        switch action {
        case .volume:
            lastVolumeWriteUptime = ProcessInfo.processInfo.systemUptime
            audio.setVolume(clamped)
        case .brightness:
            let bounded = BrightnessPolicy.clamp(clamped, min: settings.minBrightnessClamp, max: settings.maxBrightnessClamp)
            let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
            let displays = connectedDisplays()
            if let display = displays.first(where: { $0.id == targetID }) {
                blackoutDisplayUUIDs.remove(display.uuid)
                lastBrightnessWriteUptimeByUUID[display.uuid] = ProcessInfo.processInfo.systemUptime
                var profile = brightnessService.profile(for: display.uuid) ?? DisplayBrightnessProfile(
                    displayUUID: display.uuid,
                    displayName: display.name,
                    brightnessLevel: bounded,
                    isBuiltIn: display.isBuiltIn
                )
                profile.brightnessLevel = bounded
                brightnessService.setProfile(profile)
                pendingBrightnessByUUID[display.uuid] = (display, bounded)
                drainPendingBrightness(for: display.uuid)
            }
        case .keyboardBrightness:
            keyboard.setBrightness(clamped)
        case .timer:
            // When timer is not running, dial adjusts session duration (1 to 60 mins)
            if !pomodoroEngine.state.isRunning {
                let mins = max(1, min(60, Int(round(Double(clamped) * 60.0))))
                let dur = TimeInterval(mins * 60)
                switch pomodoroEngine.mode {
                case .focus:
                    settings.pomodoroFocusDurationMinutes = mins
                case .shortBreak:
                    settings.pomodoroShortBreakMinutes = mins
                case .longBreak:
                    settings.pomodoroLongBreakMinutes = mins
                }
                pomodoroEngine.reset(toDurationSeconds: dur)
                syncPomodoroProperties()
                savePomodoroSnapshot()
            }
        case .keepAwake:
            keepAwake.setFromDialProgress(Double(clamped))
        case .mediaPlayback:
            nowPlaying.seekToProgress(fraction: Double(clamped))
        case .none:
            break
        }

        let notch = Int(clamped * 33.3)
        if notch != lastValueNotch {
            lastValueNotch = notch
            haptics.performDetentTick(intensity: effectiveHapticIntensity)
            sound.playTick(enabled: isSoundEnabled, volume: soundVolume)
        }
    }

    private func drainPendingBrightness(for uuid: String) {
        guard !inFlightBrightnessUUIDs.contains(uuid) else { return }
        inFlightBrightnessUUIDs.insert(uuid)
        Task { @MainActor [weak self] in
            defer { self?.inFlightBrightnessUUIDs.remove(uuid) }
            while let self = self, let next = self.pendingBrightnessByUUID.removeValue(forKey: uuid) {
                _ = await self.brightnessService.setBrightness(next.level, for: next.display)
            }
            if let self = self, let finalProfile = self.brightnessService.profile(for: uuid) {
                self.settings.displayBrightnessProfiles[uuid] = finalProfile
            }
        }
    }

    public func toggleAction(_ action: ControlAction, displayID: CGDirectDisplayID = 0) {
        switch action {
        case .volume:
            audio.toggleMute()
            haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            sound.playAccent(enabled: isSoundEnabled)
        case .timer:
            togglePomodoro()
        case .brightness:
            toggleBlackout(for: displayID)
        case .keyboardBrightness:
            let current = Float(getValue(for: .keyboardBrightness))
            if current > 0.02 {
                preKeyboardOffLevel = current
                setValue(for: .keyboardBrightness, value: 0.0)
            } else {
                setValue(for: .keyboardBrightness, value: Double(max(0.25, preKeyboardOffLevel)))
            }
            haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            sound.playAccent(enabled: isSoundEnabled)
        case .keepAwake:
            keepAwake.toggle(defaultMinutes: settings.keepAwakeDefaultMinutes)
            haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            sound.playAccent(enabled: isSoundEnabled)
        case .mediaPlayback:
            nowPlaying.togglePlayPause()
            haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            sound.playAccent(enabled: isSoundEnabled)
        case .none:
            break
        }
    }

    public func isBlackoutActive(displayID: CGDirectDisplayID = 0) -> Bool {
        let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
        guard let display = connectedDisplays().first(where: { $0.id == targetID }) else {
            return false
        }
        return blackoutDisplayUUIDs.contains(display.uuid)
    }

    public func toggleBlackout(for displayID: CGDirectDisplayID = 0) {
        let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
        guard let display = connectedDisplays().first(where: { $0.id == targetID }) else { return }
        let enable = !blackoutDisplayUUIDs.contains(display.uuid)
        setBlackout(enable, for: display)
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func setBlackout(_ enabled: Bool, for display: DisplayInfo) {
        let uuid = display.uuid
        let restoreLevel: Float
        if enabled {
            let current = brightnessService.readBrightnessLevel(for: display)
            if current > 0.05 {
                preBlackoutBrightnessByUUID[uuid] = current
            } else if preBlackoutBrightnessByUUID[uuid] == nil {
                preBlackoutBrightnessByUUID[uuid] = Defaults.Brightness.defaultLevel
            }
            blackoutDisplayUUIDs.insert(uuid)
            restoreLevel = 0.0
        } else {
            blackoutDisplayUUIDs.remove(uuid)
            restoreLevel = preBlackoutBrightnessByUUID[uuid] ?? Defaults.Brightness.defaultLevel
        }

        lastBrightnessWriteUptimeByUUID[uuid] = ProcessInfo.processInfo.systemUptime
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            let ok = await self.brightnessService.setBlackout(enabled, for: display, restoreLevel: restoreLevel)
            if !ok && enabled {
                self.blackoutDisplayUUIDs.remove(uuid)
            }
        }
    }

    /// Puts connected displays to sleep cleanly via macOS `pmset displaysleepnow`.
    public func sleepDisplays() {
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            process.arguments = ["displaysleepnow"]
            do {
                try process.run()
            } catch {
                AppLogger.brightness.warning("Failed to trigger pmset displaysleepnow: \(error.localizedDescription)")
            }
        }
    }

    public var formattedTimerTime: String {
        let total = max(0, Int(round(pomodoroRemainingSeconds)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public func saveSettings() {
        settings.appProfiles = appProfiles.isEmpty ? [.defaultProfile] : appProfiles
        persistence.saveSettings(settings)
    }

    public func resetToDefaults() {
        let fresh = persistence.resetToDefaults()
        let defaultProf = AppProfile.defaultProfile
        self.appProfiles = [defaultProf]
        self.activeProfile = defaultProf
        UserDefaults.standard.removeObject(forKey: "stash_appProfiles")
        self.settings = fresh
        ScreenManager.shared.reconfigureOverlays()
    }
}
