import AppKit
import Foundation
import Combine
import MacStashCore

/// Persisted snapshot allowing Keep Awake sessions to resume cleanly across app relaunches.
private struct KeepAwakeSessionSnapshot: Codable {
    let isIndefinite: Bool
    let expirationTimestamp: TimeInterval?
    let sleepMode: KeepAwakeSleepMode
    let isAutoTriggered: Bool
}

/// Manages macOS Keep Awake power assertions, dual sleep modes (display+system vs system-only),
/// session persistence across relaunches, smart battery protection, and AC/external-display triggers.
@MainActor
public final class KeepAwakeManager: ObservableObject {
    public static let shared = KeepAwakeManager()

    public let service = PowerAssertionService()

    @Published public private(set) var isActive: Bool = false
    @Published public private(set) var remainingSeconds: TimeInterval = 0
    @Published public private(set) var durationMinutes: Int = 0
    @Published public private(set) var formattedRemaining: String = "OFF"
    @Published public private(set) var isAutoTriggered: Bool = false
    @Published public private(set) var lastPowerSource: PowerSourceStatus = .current()
    @Published public private(set) var isClosedLidSleepDisabled: Bool = false
    @Published public private(set) var isClosedLidHelperInstalled: Bool = false
    @Published public private(set) var isClosedLidAuthPending: Bool = false
    @Published public private(set) var closedLidErrorMessage: String?

    /// Invoked when the user picks a new default Keep Awake duration, allowing `AppState.settings`
    /// to remain the single source of truth without creating a static initialization cycle.
    public var onDefaultDurationChanged: ((Int) -> Void)?

    @Published public var keepAwakeWhenLidClosed: Bool {
        didSet {
            guard !isSyncingClosedLid else { return }
            UserDefaults.standard.set(keepAwakeWhenLidClosed, forKey: Keys.keepAwakeWhenLidClosed)
            let desired = keepAwakeWhenLidClosed
            Task { @MainActor [weak self] in
                await self?.applyClosedLidPreference(desired)
            }
        }
    }

    @Published public var sleepMode: KeepAwakeSleepMode {
        didSet {
            UserDefaults.standard.set(sleepMode.rawValue, forKey: Keys.sleepMode)
            if isActive {
                let currentMins = durationMinutes
                if let exp = service.expirationDate {
                    if service.activate(until: exp, sleepMode: sleepMode) {
                        syncState()
                        persistSessionSnapshot()
                    }
                } else {
                    if service.activate(minutes: currentMins == 0 ? -1 : currentMins, sleepMode: sleepMode) {
                        syncState()
                        persistSessionSnapshot()
                    }
                }
            }
        }
    }

    @Published public var defaultDurationMinutes: Int {
        didSet {
            UserDefaults.standard.set(defaultDurationMinutes, forKey: Keys.defaultDurationMinutes)
            guard !isSyncingDefaultDuration else { return }
            onDefaultDurationChanged?(defaultDurationMinutes)
        }
    }

    /// Updates `defaultDurationMinutes` from `AppState.settings` without re-triggering `onDefaultDurationChanged`.
    public func syncDefaultDuration(fromSettings minutes: Int) {
        guard defaultDurationMinutes != minutes else { return }
        isSyncingDefaultDuration = true
        defaultDurationMinutes = minutes
        isSyncingDefaultDuration = false
    }

    @Published public var batteryCutoffPercent: Int {
        didSet {
            UserDefaults.standard.set(batteryCutoffPercent, forKey: Keys.batteryCutoffPercent)
            evaluatePowerTriggers()
        }
    }

    @Published public var autoActivateOnACPower: Bool {
        didSet {
            UserDefaults.standard.set(autoActivateOnACPower, forKey: Keys.autoOnAC)
            evaluatePowerTriggers()
        }
    }

    @Published public var autoActivateOnExternalDisplay: Bool {
        didSet {
            UserDefaults.standard.set(autoActivateOnExternalDisplay, forKey: Keys.autoOnExternalDisplay)
            evaluatePowerTriggers()
        }
    }

    private enum Keys {
        static let sleepMode = "keepAwake_sleepMode"
        static let defaultDurationMinutes = "keepAwake_defaultDurationMinutes"
        static let batteryCutoffPercent = "keepAwake_batteryCutoffPercent"
        static let autoOnAC = "keepAwake_autoOnACPower"
        static let autoOnExternalDisplay = "keepAwake_autoOnExternalDisplay"
        static let keepAwakeWhenLidClosed = "keepAwake_whenLidClosed"
        static let sessionSnapshot = "keepAwake_activeSessionSnapshot"
    }

    private var countdownTimer: Timer?
    private var monitorTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    private var isSyncingClosedLid: Bool = false
    private var isSyncingDefaultDuration: Bool = false

    private init() {
        let defaults = UserDefaults.standard
        if let rawMode = defaults.string(forKey: Keys.sleepMode),
           let parsedMode = KeepAwakeSleepMode(rawValue: rawMode) {
            self.sleepMode = parsedMode
        } else {
            self.sleepMode = .displayAndSystem
        }

        if defaults.object(forKey: Keys.defaultDurationMinutes) != nil {
            self.defaultDurationMinutes = defaults.integer(forKey: Keys.defaultDurationMinutes)
        } else {
            self.defaultDurationMinutes = -1
        }

        if defaults.object(forKey: Keys.batteryCutoffPercent) != nil {
            self.batteryCutoffPercent = defaults.integer(forKey: Keys.batteryCutoffPercent)
        } else {
            self.batteryCutoffPercent = 20
        }

        self.autoActivateOnACPower = defaults.bool(forKey: Keys.autoOnAC)
        self.autoActivateOnExternalDisplay = defaults.bool(forKey: Keys.autoOnExternalDisplay)
        self.keepAwakeWhenLidClosed = defaults.bool(forKey: Keys.keepAwakeWhenLidClosed)

        restoreSessionIfNeeded()
        setupTriggerObservers()
        evaluatePowerTriggers()
        Task { @MainActor [weak self] in
            await self?.reconcileClosedLidOnLaunch()
        }
    }

    public func activate(minutes: Int, rememberAsDefault: Bool = true, applyClosedLid: Bool = true) {
        isAutoTriggered = false
        if rememberAsDefault && minutes != 0 {
            defaultDurationMinutes = minutes
        }
        if service.activate(minutes: minutes, sleepMode: sleepMode) {
            startTimer()
            syncState()
            persistSessionSnapshot()
            AppLogger.lifecycle.info("KeepAwake activated for \(minutes) minutes (mode=\(self.sleepMode.rawValue))")
            // Only auto-apply closed-lid on normal activation when the passwordless sudoers helper
            // is installed; otherwise never ambush the user with an admin password dialog.
            if applyClosedLid && keepAwakeWhenLidClosed && !isClosedLidSleepDisabled && isClosedLidHelperInstalled {
                Task { @MainActor [weak self] in
                    await self?.applyClosedLidHardware(disabled: true, allowInteractivePrompt: false)
                }
            }
        }
    }

    public func deactivate() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        isAutoTriggered = false
        service.deactivate()
        clearSessionSnapshot()
        syncState()
        AppLogger.lifecycle.info("KeepAwake deactivated")
        if isClosedLidSleepDisabled || ClosedLidSleepService.shared.isManagedDisabledFlagSet() {
            Task { @MainActor [weak self] in
                await self?.applyClosedLidHardware(disabled: false, allowInteractivePrompt: false)
            }
        }
    }

    /// Releases hardware power assertions on app quit/update while keeping the session snapshot
    /// so an active Keep Awake timer resumes automatically when MacStash relaunches.
    public func releaseForTermination() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        monitorTimer?.invalidate()
        monitorTimer = nil
        service.deactivate()
        ClosedLidSleepService.shared.restoreSleepSynchronouslyIfAuthorized()
    }

    public func toggle() {
        if isActive {
            deactivate()
        } else {
            activate(minutes: defaultDurationMinutes == 0 ? -1 : defaultDurationMinutes, rememberAsDefault: false)
        }
    }

    public func toggle(defaultMinutes: Int) {
        if isActive {
            deactivate()
        } else {
            activate(minutes: defaultMinutes)
        }
    }

    /// Maps dial progress to presets: <0.1 off, 15m, 30m, 60m, 120m, >=0.9 indefinite.
    public func setFromDialProgress(_ progress: Double) {
        let p = max(0.0, min(1.0, progress))
        let target: Int
        switch p {
        case ..<0.1: target = 0
        case ..<0.3: target = 15
        case ..<0.5: target = 30
        case ..<0.7: target = 60
        case ..<0.9: target = 120
        default: target = -1
        }
        if target == 0 {
            if isActive { deactivate() }
        } else if !isActive || durationMinutes != target {
            activate(minutes: target)
        }
    }

    public var dialProgress: Double {
        guard isActive else { return 0.0 }
        if durationMinutes < 0 { return 1.0 }
        switch durationMinutes {
        case 1...15: return 0.2
        case 16...30: return 0.4
        case 31...60: return 0.6
        case 61...120: return 0.8
        default: return 1.0
        }
    }

    public func evaluatePowerTriggers() {
        let power = PowerSourceStatus.current()
        lastPowerSource = power

        if PowerSourcePolicy.shouldAutoDeactivate(
            isActive: isActive,
            isConnectedToAC: power.isConnectedToAC,
            batteryPercent: power.batteryPercent,
            batteryCutoffPercent: batteryCutoffPercent
        ) {
            AppLogger.lifecycle.info("KeepAwake auto-deactivated: battery \(power.batteryPercent ?? 0)% <= \(self.batteryCutoffPercent)%")
            deactivate()
            return
        }

        let hasExternalDisplay = NSScreen.screens.count > 1
        let triggerWantsActive = PowerSourcePolicy.shouldAutoActivate(
            isConnectedToAC: power.isConnectedToAC,
            autoOnACPower: autoActivateOnACPower,
            hasExternalDisplay: hasExternalDisplay,
            autoOnExternalDisplay: autoActivateOnExternalDisplay
        )

        if triggerWantsActive && !isActive {
            // Do not override battery cutoff protection
            if !PowerSourcePolicy.shouldAutoDeactivate(
                isActive: true,
                isConnectedToAC: power.isConnectedToAC,
                batteryPercent: power.batteryPercent,
                batteryCutoffPercent: batteryCutoffPercent
            ) {
                if service.activate(minutes: -1, sleepMode: sleepMode) {
                    isAutoTriggered = true
                    startTimer()
                    syncState()
                    AppLogger.lifecycle.info("KeepAwake auto-activated via smart power/display trigger")
                }
            }
        } else if !triggerWantsActive && isActive && isAutoTriggered {
            deactivate()
        }
    }

    private func setupTriggerObservers() {
        let t = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluatePowerTriggers()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        monitorTimer = t

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.evaluatePowerTriggers()
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.evaluatePowerTriggers()
            }
            .store(in: &cancellables)
    }

    private func restoreSessionIfNeeded() {
        guard let data = UserDefaults.standard.data(forKey: Keys.sessionSnapshot) else {
            return
        }
        let snap: KeepAwakeSessionSnapshot
        do {
            snap = try JSONDecoder().decode(KeepAwakeSessionSnapshot.self, from: data)
        } catch {
            AppLogger.lifecycle.debug("Ignoring corrupted KeepAwake snapshot: \(error.localizedDescription)")
            clearSessionSnapshot()
            return
        }
        guard !snap.isAutoTriggered else { return }

        if sleepMode != snap.sleepMode {
            sleepMode = snap.sleepMode
        }

        let activated: Bool
        if snap.isIndefinite {
            activated = service.activate(minutes: -1, sleepMode: snap.sleepMode)
        } else if let ts = snap.expirationTimestamp {
            let deadline = Date(timeIntervalSince1970: ts)
            activated = service.activate(until: deadline, sleepMode: snap.sleepMode)
        } else {
            activated = false
        }

        if activated {
            startTimer()
            syncState()
            AppLogger.lifecycle.info("KeepAwake restored previous session cleanly")
        } else {
            clearSessionSnapshot()
        }
    }

    private func persistSessionSnapshot() {
        guard isActive, !isAutoTriggered else {
            clearSessionSnapshot()
            return
        }
        let snap = KeepAwakeSessionSnapshot(
            isIndefinite: service.durationMinutes < 0 || service.expirationDate == nil,
            expirationTimestamp: service.expirationDate?.timeIntervalSince1970,
            sleepMode: sleepMode,
            isAutoTriggered: false
        )
        do {
            let data = try JSONEncoder().encode(snap)
            UserDefaults.standard.set(data, forKey: Keys.sessionSnapshot)
        } catch {
            AppLogger.lifecycle.debug("Failed to encode KeepAwake session snapshot: \(error.localizedDescription)")
        }
    }

    private func clearSessionSnapshot() {
        UserDefaults.standard.removeObject(forKey: Keys.sessionSnapshot)
    }

    private func startTimer() {
        countdownTimer?.invalidate()
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.handleTick() }
        }
        RunLoop.main.add(t, forMode: .common)
        countdownTimer = t
    }

    private func handleTick() {
        if !service.tick() {
            countdownTimer?.invalidate()
            countdownTimer = nil
            isAutoTriggered = false
            clearSessionSnapshot()
            if isClosedLidSleepDisabled || ClosedLidSleepService.shared.isManagedDisabledFlagSet() {
                Task { @MainActor [weak self] in
                    await self?.applyClosedLidHardware(disabled: false, allowInteractivePrompt: false)
                }
            }
        }
        syncState()
    }

    // MARK: - Closed-Lid Hardware Sleep Management

    public func refreshClosedLidHardwareState() async {
        async let disabledQuery = ClosedLidSleepService.shared.queryIsSleepDisabled()
        async let helperQuery = ClosedLidSleepService.shared.hasPasswordlessPrivilege()
        let (disabled, helperInstalled) = await (disabledQuery, helperQuery)
        self.isClosedLidSleepDisabled = disabled
        self.isClosedLidHelperInstalled = helperInstalled
        if disabled && isActive && !keepAwakeWhenLidClosed {
            isSyncingClosedLid = true
            keepAwakeWhenLidClosed = true
            UserDefaults.standard.set(true, forKey: Keys.keepAwakeWhenLidClosed)
            isSyncingClosedLid = false
        }
        if !disabled && closedLidErrorMessage == LocalizationService.shared.localized("keepAwake.closedLidStillActive") {
            closedLidErrorMessage = nil
        }
    }

    public func restoreSystemSleepNow() {
        Task { @MainActor [weak self] in
            let ok = await self?.applyClosedLidHardware(disabled: false, allowInteractivePrompt: true) ?? false
            if ok {
                self?.closedLidErrorMessage = nil
            }
        }
    }

    public func installClosedLidHelper() {
        guard !isClosedLidAuthPending else { return }
        closedLidErrorMessage = nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isClosedLidAuthPending = true
            defer { self.isClosedLidAuthPending = false }

            let ok = await ClosedLidSleepService.shared.installPasswordlessHelper()
            let verified = await ClosedLidSleepService.shared.hasPasswordlessPrivilege()
            self.isClosedLidHelperInstalled = verified
            if !ok || !verified {
                self.closedLidErrorMessage = LocalizationService.shared.localized("keepAwake.passwordlessFailed")
            } else if self.isActive && self.keepAwakeWhenLidClosed && !self.isClosedLidSleepDisabled {
                let applied = await ClosedLidSleepService.shared.setSleepDisabled(true, allowInteractivePrompt: false)
                if applied {
                    self.isClosedLidSleepDisabled = await ClosedLidSleepService.shared.queryIsSleepDisabled()
                }
            }
        }
    }

    public func removeClosedLidHelper() {
        guard !isClosedLidAuthPending else { return }
        closedLidErrorMessage = nil
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isClosedLidAuthPending = true
            defer { self.isClosedLidAuthPending = false }

            // Restore sleep cleanly before revoking passwordless privilege.
            if self.isClosedLidSleepDisabled || ClosedLidSleepService.shared.isManagedDisabledFlagSet() {
                _ = await ClosedLidSleepService.shared.setSleepDisabled(false, allowInteractivePrompt: false)
            }
            _ = await ClosedLidSleepService.shared.removePasswordlessHelper()
            self.isClosedLidHelperInstalled = await ClosedLidSleepService.shared.hasPasswordlessPrivilege()
            self.isClosedLidSleepDisabled = await ClosedLidSleepService.shared.queryIsSleepDisabled()
        }
    }

    private func reconcileClosedLidOnLaunch() async {
        async let disabledQuery = ClosedLidSleepService.shared.queryIsSleepDisabled()
        async let helperQuery = ClosedLidSleepService.shared.hasPasswordlessPrivilege()
        let (actualDisabled, helperInstalled) = await (disabledQuery, helperQuery)
        self.isClosedLidSleepDisabled = actualDisabled
        self.isClosedLidHelperInstalled = helperInstalled

        if actualDisabled && !isActive && ClosedLidSleepService.shared.isManagedDisabledFlagSet() {
            // Only restore silently on launch; never ambush the user with an admin password dialog.
            await applyClosedLidHardware(disabled: false, allowInteractivePrompt: false)
        } else if isActive && keepAwakeWhenLidClosed && !actualDisabled && helperInstalled {
            await applyClosedLidHardware(disabled: true, allowInteractivePrompt: false)
        } else if isActive && actualDisabled && !keepAwakeWhenLidClosed {
            isSyncingClosedLid = true
            keepAwakeWhenLidClosed = true
            UserDefaults.standard.set(true, forKey: Keys.keepAwakeWhenLidClosed)
            isSyncingClosedLid = false
        }
    }

    private func applyClosedLidPreference(_ enabled: Bool) async {
        closedLidErrorMessage = nil
        if enabled {
            if !isActive {
                // Pass applyClosedLid: false so we do not trigger a duplicate applyClosedLidHardware call
                // that would immediately fail the isClosedLidAuthPending guard and revert the toggle.
                activate(
                    minutes: defaultDurationMinutes == 0 ? -1 : defaultDurationMinutes,
                    rememberAsDefault: false,
                    applyClosedLid: false
                )
            }
            let ok = await applyClosedLidHardware(disabled: true, allowInteractivePrompt: true)
            if !ok {
                isSyncingClosedLid = true
                keepAwakeWhenLidClosed = false
                UserDefaults.standard.set(false, forKey: Keys.keepAwakeWhenLidClosed)
                isSyncingClosedLid = false
                closedLidErrorMessage = LocalizationService.shared.localized("keepAwake.closedLidAuthFailed")
            }
        } else {
            let ok = await applyClosedLidHardware(disabled: false, allowInteractivePrompt: true)
            if !ok && isClosedLidSleepDisabled {
                closedLidErrorMessage = LocalizationService.shared.localized("keepAwake.closedLidStillActive")
            }
        }
    }

    @discardableResult
    private func applyClosedLidHardware(disabled: Bool, allowInteractivePrompt: Bool) async -> Bool {
        guard !isClosedLidAuthPending else { return false }
        isClosedLidAuthPending = true
        defer { isClosedLidAuthPending = false }

        let ok = await ClosedLidSleepService.shared.setSleepDisabled(
            disabled,
            allowInteractivePrompt: allowInteractivePrompt
        )
        let actualDisabled = await ClosedLidSleepService.shared.queryIsSleepDisabled()
        self.isClosedLidSleepDisabled = actualDisabled
        if !disabled && actualDisabled && !allowInteractivePrompt {
            self.closedLidErrorMessage = LocalizationService.shared.localized("keepAwake.closedLidStillActive")
        } else if !actualDisabled && self.closedLidErrorMessage == LocalizationService.shared.localized("keepAwake.closedLidStillActive") {
            self.closedLidErrorMessage = nil
        }
        return ok
    }

    private func syncState() {
        isActive = service.isActive
        durationMinutes = service.durationMinutes
        remainingSeconds = service.remainingSeconds

        if !service.isActive {
            formattedRemaining = "OFF"
        } else if service.durationMinutes < 0 {
            formattedRemaining = "∞"
        } else {
            let total = Int(max(0, service.remainingSeconds))
            let h = total / 3600, m = (total % 3600) / 60, s = total % 60
            if h > 0 {
                formattedRemaining = String(format: "%dh %02dm", h, m)
            } else if m > 0 {
                formattedRemaining = String(format: "%dm %02ds", m, s)
            } else {
                formattedRemaining = String(format: "%02ds", s)
            }
        }
    }
}
