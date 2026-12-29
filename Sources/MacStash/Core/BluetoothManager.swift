import Foundation
import IOBluetooth
import AppKit
import Darwin
import MacStashCore

public struct BluetoothAudioDeviceInfo: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isConnected: Bool
    public let isAudioDevice: Bool
}

private typealias BTGetPowerStateFn = @convention(c) () -> Int32
private typealias BTSetPowerStateFn = @convention(c) (Int32) -> Void

/// Manages local Bluetooth power state and paired audio device discovery using the system
/// IOBluetooth framework with safe dynamic symbol resolution and System Settings fallback.
/// Never triggers unsolicited TCC Bluetooth prompts on launch.
@MainActor
public final class BluetoothManager: ObservableObject {
    public static let shared = BluetoothManager()

    @Published public private(set) var isPoweredOn: Bool = true
    @Published public private(set) var isControlAvailable: Bool = false
    @Published public private(set) var isToggling: Bool = false
    @Published public private(set) var connectedAudioDevices: [BluetoothAudioDeviceInfo] = []
    @Published public private(set) var pairedAudioDevices: [BluetoothAudioDeviceInfo] = []
    @Published public private(set) var busyDeviceAddress: String? = nil
    @Published public private(set) var statusNote: String? = nil

    private var getPowerStateFn: BTGetPowerStateFn?
    private var setPowerStateFn: BTSetPowerStateFn?
    private let workQueue = DispatchQueue(label: "com.macstash.bluetooth", qos: .userInitiated)

    private init() {
        loadSymbols()
        refreshPowerStateOnly()
    }

    private func loadSymbols() {
        let path = "/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth"
        guard let handle = dlopen(path, RTLD_LAZY) else {
            AppLogger.audio.warning("IOBluetooth.framework dlopen failed")
            return
        }
        if let getSym = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState") {
            getPowerStateFn = unsafeBitCast(getSym, to: BTGetPowerStateFn.self)
        }
        if let setSym = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
            setPowerStateFn = unsafeBitCast(setSym, to: BTSetPowerStateFn.self)
        }
        isControlAvailable = (getPowerStateFn != nil && setPowerStateFn != nil)
    }

    private var hasBluetoothUsageDescription: Bool {
        if let desc = Bundle.main.infoDictionary?["NSBluetoothAlwaysUsageDescription"] as? String {
            return !desc.isEmpty
        }
        return false
    }

    /// Reads only the Bluetooth radio power preference without opening a `bluetoothd` TCC session.
    public func refreshPowerStateOnly() {
        let getFn = getPowerStateFn
        workQueue.async { [weak self] in
            let powered: Bool
            if let getFn = getFn {
                powered = getFn() == 1
            } else {
                powered = false
            }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isPoweredOn = powered
                if powered {
                    self.statusNote = nil
                }
            }
        }
    }

    /// Queries Bluetooth controller power state and connected paired audio devices off the main actor.
    /// Paired-device enumeration is gated on `NSBluetoothAlwaysUsageDescription` to avoid macOS TCC aborts.
    public func refreshState(includePairedDevices: Bool = false) {
        let getFn = getPowerStateFn
        let allowPairedQuery = includePairedDevices && hasBluetoothUsageDescription
        workQueue.async { [weak self] in
            let powered: Bool
            if let getFn = getFn {
                powered = getFn() == 1
            } else if allowPairedQuery, let controller = IOBluetoothHostController.default() {
                powered = controller.powerState == kBluetoothHCIPowerStateON
            } else {
                powered = false
            }

            var connectedList: [BluetoothAudioDeviceInfo] = []
            var allAudioList: [BluetoothAudioDeviceInfo] = []
            if powered && allowPairedQuery, let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
                for dev in paired {
                    let isAudio = (dev.deviceClassMajor == 0x04) // Audio/Video Major Device Class
                    guard isAudio else { continue }
                    let connected = dev.isConnected()
                    let name = dev.name ?? dev.addressString ?? "Bluetooth Audio"
                    let id = dev.addressString ?? name
                    let item = BluetoothAudioDeviceInfo(
                        id: id,
                        name: name,
                        isConnected: connected,
                        isAudioDevice: true
                    )
                    allAudioList.append(item)
                    if connected {
                        connectedList.append(item)
                    }
                }
                allAudioList.sort { lhs, rhs in
                    if lhs.isConnected != rhs.isConnected { return lhs.isConnected }
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
            }

            let finalConnected = connectedList
            let finalPaired = allAudioList
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isPoweredOn = powered
                if allowPairedQuery || !powered {
                    self.connectedAudioDevices = finalConnected
                    self.pairedAudioDevices = finalPaired
                }
                if powered {
                    self.statusNote = nil
                }
            }
        }
    }

    public func togglePower() {
        setPower(!isPoweredOn)
    }

    public func setPower(_ enabled: Bool) {
        guard !isToggling else { return }
        guard let setFn = setPowerStateFn, let getFn = getPowerStateFn else {
            openSystemSettings()
            return
        }

        isToggling = true
        statusNote = nil
        let target: Int32 = enabled ? 1 : 0
        // Optimistic update for crisp immediate feedback
        isPoweredOn = enabled

        workQueue.async { [weak self] in
            setFn(target)

            // Wait briefly for bluetoothd to apply controller state and verify
            var verifiedState: Bool = (getFn() == 1)
            for _ in 0..<6 {
                if verifiedState == enabled { break }
                Thread.sleep(forTimeInterval: 0.12)
                verifiedState = (getFn() == 1)
            }

            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.isToggling = false
                self.isPoweredOn = verifiedState
                if verifiedState != enabled {
                    AppLogger.audio.warning("Bluetooth power toggle did not stick (requested \(enabled), got \(verifiedState))")
                    self.statusNote = LocalizationService.shared.localized("hub.audio.bluetoothFallbackHint")
                } else {
                    self.statusNote = nil
                    // Allow CoreAudio to publish/unpublish Bluetooth devices
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                        AudioManager.shared.refreshOutputDevices()
                        AudioManager.shared.refreshDefaultDevice()
                        self.refreshState()
                    }
                }
            }
        }
    }

    public func toggleDeviceConnection(address: String) {
        guard busyDeviceAddress == nil, hasBluetoothUsageDescription else { return }
        busyDeviceAddress = address
        workQueue.async { [weak self] in
            if let device = IOBluetoothDevice(addressString: address) {
                if device.isConnected() {
                    device.closeConnection()
                } else {
                    device.openConnection()
                }
            }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.busyDeviceAddress = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                    AudioManager.shared.refreshOutputDevices()
                    AudioManager.shared.refreshDefaultDevice()
                    self.refreshState(includePairedDevices: true)
                }
            }
        }
    }

    public func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }
}
