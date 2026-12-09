import Foundation
import IOKit.pwr_mgt
import IOKit.ps

/// Controls whether Keep Awake keeps both screen and system awake,
/// or keeps only the Mac system awake while allowing the display to dim/sleep.
public enum KeepAwakeSleepMode: String, Codable, Sendable, CaseIterable {
    case displayAndSystem
    case systemOnly
}

/// Snapshot of macOS power adapter and internal battery state.
public struct PowerSourceStatus: Equatable, Sendable {
    public let isConnectedToAC: Bool
    public let batteryPercent: Int?

    public init(isConnectedToAC: Bool, batteryPercent: Int?) {
        self.isConnectedToAC = isConnectedToAC
        self.batteryPercent = batteryPercent
    }

    /// Queries the current macOS power source synchronously via `IOKit.ps`.
    public static func current() -> PowerSourceStatus {
        guard let snapshotRef = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sourcesRef = IOPSCopyPowerSourcesList(snapshotRef)?.takeRetainedValue() as? [CFTypeRef] else {
            return PowerSourceStatus(isConnectedToAC: true, batteryPercent: nil)
        }

        let providingPowerKey = kIOPSPowerSourceStateKey as String
        let acPowerValue = kIOPSACPowerValue as String
        let capacityKey = kIOPSCurrentCapacityKey as String
        let maxCapacityKey = kIOPSMaxCapacityKey as String
        let typeKey = kIOPSTypeKey as String
        let internalBatteryType = kIOPSInternalBatteryType as String

        var onAC = false
        var batteryPct: Int?

        if let providing = IOPSGetProvidingPowerSourceType(snapshotRef)?.takeRetainedValue() as String? {
            onAC = (providing == acPowerValue)
        }

        for source in sourcesRef {
            guard let desc = IOPSGetPowerSourceDescription(snapshotRef, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let state = desc[providingPowerKey] as? String, state == acPowerValue {
                onAC = true
            }
            if let type = desc[typeKey] as? String, type == internalBatteryType {
                if let current = desc[capacityKey] as? Int,
                   let maxCap = desc[maxCapacityKey] as? Int,
                   maxCap > 0 {
                    batteryPct = max(0, min(100, Int(round(Double(current) * 100.0 / Double(maxCap)))))
                }
            }
        }

        return PowerSourceStatus(isConnectedToAC: onAC, batteryPercent: batteryPct)
    }
}

/// Pure domain policy for Vorssaint-style Keep Awake smart power triggers and battery protection.
public enum PowerSourcePolicy {
    /// Returns true when Keep Awake is active on battery power and battery has dropped to/below cutoff.
    public static func shouldAutoDeactivate(
        isActive: Bool,
        isConnectedToAC: Bool,
        batteryPercent: Int?,
        batteryCutoffPercent: Int
    ) -> Bool {
        guard isActive, !isConnectedToAC, batteryCutoffPercent > 0, let batteryPercent else {
            return false
        }
        return batteryPercent <= batteryCutoffPercent
    }

    /// Returns true when configured automatic triggers (AC power or external display) want Keep Awake active.
    public static func shouldAutoActivate(
        isConnectedToAC: Bool,
        autoOnACPower: Bool,
        hasExternalDisplay: Bool,
        autoOnExternalDisplay: Bool
    ) -> Bool {
        (autoOnACPower && isConnectedToAC) || (autoOnExternalDisplay && hasExternalDisplay)
    }
}

/// Protocol for platform power assertions to prevent macOS display or system sleep.
public protocol PowerAssertionServiceProtocol: AnyObject, Sendable {
    var isActive: Bool { get }
    var remainingSeconds: TimeInterval { get }
    var durationMinutes: Int { get }
    func activate(minutes: Int) -> Bool
    func deactivate()
    func toggle() -> Bool
}

/// Manages macOS I/O Kit power assertions (`kIOPMAssertionTypePreventUserIdleDisplaySleep` and
/// `kIOPMAssertionTypePreventUserIdleSystemSleep`) to keep the Mac awake during builds, downloads,
/// or presentations with Vorssaint-style dual-mode support and clean lifecycle teardown.
public final class PowerAssertionService: @unchecked Sendable, PowerAssertionServiceProtocol {
    public private(set) var isActive: Bool = false
    public private(set) var remainingSeconds: TimeInterval = 0
    public private(set) var durationMinutes: Int = 0 // 0 = off, -1 = indefinite, >0 = minutes
    public private(set) var expirationDate: Date?
    public private(set) var sleepMode: KeepAwakeSleepMode = .displayAndSystem

    private var displayAssertionID: IOPMAssertionID = 0
    private var systemAssertionID: IOPMAssertionID = 0
    private let lock = NSLock()

    public init() {}

    deinit {
        deactivate()
    }

    /// Activates sleep prevention for the specified duration in minutes using default `.displayAndSystem` mode.
    @discardableResult
    public func activate(minutes: Int) -> Bool {
        activate(minutes: minutes, sleepMode: .displayAndSystem)
    }

    /// Activates sleep prevention for the specified duration and sleep mode.
    /// - Parameters:
    ///   - minutes: Number of minutes (e.g., 15, 30, 60, 120, 300), or -1 for indefinite.
    ///   - sleepMode: `.displayAndSystem` keeps screen + Mac awake; `.systemOnly` allows display sleep.
    @discardableResult
    public func activate(minutes: Int, sleepMode: KeepAwakeSleepMode) -> Bool {
        let targetDate: Date? = minutes > 0 ? Date().addingTimeInterval(TimeInterval(minutes * 60)) : nil
        return activate(minutes: minutes, expirationDate: targetDate, sleepMode: sleepMode)
    }

    /// Restores or activates a timed Keep Awake session targeting an explicit wall-clock deadline.
    @discardableResult
    public func activate(until deadline: Date, sleepMode: KeepAwakeSleepMode = .displayAndSystem) -> Bool {
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 1 else {
            deactivate()
            return false
        }
        let roundedMinutes = max(1, Int(ceil(remaining / 60.0)))
        return activate(minutes: roundedMinutes, expirationDate: deadline, sleepMode: sleepMode)
    }

    @discardableResult
    private func activate(minutes: Int, expirationDate targetDate: Date?, sleepMode: KeepAwakeSleepMode) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        releaseAssertionIfNeeded()

        let reason = "MacStash Keep Awake Active" as CFString
        var newDisplayID: IOPMAssertionID = 0
        var newSystemID: IOPMAssertionID = 0

        let systemRet = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &newSystemID
        )

        var displayRet: IOReturn = kIOReturnSuccess
        if sleepMode == .displayAndSystem {
            displayRet = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &newDisplayID
            )
        }

        let succeeded: Bool
        switch sleepMode {
        case .displayAndSystem:
            succeeded = (displayRet == kIOReturnSuccess || systemRet == kIOReturnSuccess)
        case .systemOnly:
            succeeded = (systemRet == kIOReturnSuccess)
        }

        guard succeeded else {
            if newDisplayID != 0 { IOPMAssertionRelease(newDisplayID) }
            if newSystemID != 0 { IOPMAssertionRelease(newSystemID) }
            clearLockedState()
            return false
        }

        self.displayAssertionID = newDisplayID
        self.systemAssertionID = newSystemID
        self.sleepMode = sleepMode
        self.isActive = true
        self.durationMinutes = minutes
        self.expirationDate = targetDate

        if let targetDate {
            self.remainingSeconds = max(0, targetDate.timeIntervalSinceNow)
        } else {
            self.remainingSeconds = -1
        }

        return true
    }

    /// Releases any active power assertions and restores macOS default power management.
    public func deactivate() {
        lock.lock()
        defer { lock.unlock() }

        releaseAssertionIfNeeded()
        clearLockedState()
    }

    /// Toggles between active (indefinite) and inactive state.
    @discardableResult
    public func toggle() -> Bool {
        if isActive {
            deactivate()
            return false
        } else {
            return activate(minutes: -1)
        }
    }

    /// Updates internal timer remaining time, automatically deactivating when expired.
    /// Returns true if still active, false if expired or inactive.
    public func tick() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard isActive else { return false }
        guard let exp = expirationDate else {
            return true
        }

        let left = exp.timeIntervalSinceNow
        if left <= 0 {
            releaseAssertionIfNeeded()
            clearLockedState()
            return false
        } else {
            remainingSeconds = left
            return true
        }
    }

    private func clearLockedState() {
        isActive = false
        durationMinutes = 0
        remainingSeconds = 0
        expirationDate = nil
    }

    private func releaseAssertionIfNeeded() {
        if displayAssertionID != 0 {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
        }
        if systemAssertionID != 0 {
            IOPMAssertionRelease(systemAssertionID)
            systemAssertionID = 0
        }
    }
}
