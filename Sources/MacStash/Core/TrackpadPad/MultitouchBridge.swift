import Foundation
import AppKit
import MacStashCore

/// Thread-safe singleton router invoked directly by `MultitouchSupport` C contact callbacks.
/// Avoids capturing Swift object pointers inside `@convention(c)` callbacks.
final class MultitouchCallbackRouter: @unchecked Sendable {
    static let shared = MultitouchCallbackRouter()

    private let lock = NSLock()
    private var isAcceptingFrames = false
    private var consecutiveInvalidFrames = 0
    private var maxConsecutiveInvalidFrames = 10
    private var deviceBuiltInMap: [UInt64: Bool] = [:]
    private var fastPathTouchHandler: ((Bool, Int, Bool) -> Void)?
    private var frameHandler: ((TrackpadFrame) -> Void)?
    private var abiFailureHandler: (() -> Void)?

    private init() {}

    func configure(
        deviceBuiltInMap: [UInt64: Bool],
        fastPathTouchHandler: @escaping (Bool, Int, Bool) -> Void,
        frameHandler: @escaping (TrackpadFrame) -> Void,
        abiFailureHandler: @escaping () -> Void
    ) {
        lock.lock()
        self.deviceBuiltInMap = deviceBuiltInMap
        self.fastPathTouchHandler = fastPathTouchHandler
        self.frameHandler = frameHandler
        self.abiFailureHandler = abiFailureHandler
        self.consecutiveInvalidFrames = 0
        self.isAcceptingFrames = true
        lock.unlock()
    }

    func deactivate() {
        lock.lock()
        isAcceptingFrames = false
        fastPathTouchHandler = nil
        frameHandler = nil
        abiFailureHandler = nil
        deviceBuiltInMap.removeAll()
        lock.unlock()
    }

    func handleRawFrame(
        deviceRef: UnsafeMutableRawPointer?,
        touchesPtr: UnsafeMutableRawPointer?,
        count: Int32,
        timestamp: Double
    ) {
        lock.lock()
        let active = isAcceptingFrames
        let fastHandler = fastPathTouchHandler
        let frameDelivery = frameHandler
        let failureHandler = abiFailureHandler
        let devKey = UInt64(UInt(bitPattern: deviceRef))
        let isBuiltIn = deviceBuiltInMap[devKey] ?? true
        lock.unlock()

        guard active else { return }

        guard count >= 0, count <= 32, timestamp.isFinite else {
            registerInvalidFrame(failureHandler: failureHandler, reason: "invalid touch count (\(count)) or timestamp")
            return
        }

        // Explicit byte offsets for the 96-byte private `MTTouch` layout:
        // frame: Int32 @ 0, timestamp: Double @ 8, identifier: Int32 @ 16, state: Int32 @ 20,
        // normX: Float @ 32, normY: Float @ 36, velX: Float @ 40, velY: Float @ 44, zTotal: Float @ 48.
        let touchStride = 96
        var contacts: [TrackpadContact] = []
        if count > 0, let base = touchesPtr {
            contacts.reserveCapacity(Int(count))
            for idx in 0..<Int(count) {
                let ptr = base.advanced(by: idx * touchStride)
                let identifier = ptr.loadUnaligned(fromByteOffset: 16, as: Int32.self)
                let rawState = ptr.loadUnaligned(fromByteOffset: 20, as: Int32.self)
                let normX = Double(ptr.loadUnaligned(fromByteOffset: 32, as: Float.self))
                let normY = Double(ptr.loadUnaligned(fromByteOffset: 36, as: Float.self))
                let velX = Double(ptr.loadUnaligned(fromByteOffset: 40, as: Float.self))
                let velY = Double(ptr.loadUnaligned(fromByteOffset: 44, as: Float.self))
                let zTotal = Double(ptr.loadUnaligned(fromByteOffset: 48, as: Float.self))

                guard normX.isFinite, normY.isFinite,
                      normX >= -0.5, normX <= 1.5,
                      normY >= -0.5, normY <= 1.5 else {
                    registerInvalidFrame(failureHandler: failureHandler, reason: "coordinate out of sanity range (\(normX), \(normY))")
                    return
                }

                let state = TrackpadTouchState(rawValue: rawState) ?? .notTracking
                let pos = TrackpadPoint(x: normX, y: normY).clamped()
                let vel = TrackpadPoint(x: velX.isFinite ? velX : 0, y: velY.isFinite ? velY : 0)
                contacts.append(
                    TrackpadContact(
                        id: identifier,
                        state: state,
                        position: pos,
                        velocity: vel,
                        size: zTotal.isFinite ? max(0, zTotal) : 0,
                        timestamp: timestamp
                    )
                )
            }
        }

        lock.lock()
        consecutiveInvalidFrames = 0
        lock.unlock()

        let activeCount = contacts.reduce(0) { $0 + ($1.state.isActiveContact ? 1 : 0) }
        let hasMakeTouch = contacts.contains { $0.state == .makeTouch }
        fastHandler?(activeCount > 0, activeCount, hasMakeTouch)

        let frame = TrackpadFrame(
            deviceID: devKey,
            isBuiltIn: isBuiltIn,
            timestamp: timestamp,
            contacts: contacts
        )
        frameDelivery?(frame)
    }

    private func registerInvalidFrame(failureHandler: (() -> Void)?, reason: String) {
        var shouldTrip = false
        lock.lock()
        consecutiveInvalidFrames += 1
        if consecutiveInvalidFrames >= maxConsecutiveInvalidFrames {
            isAcceptingFrames = false
            shouldTrip = true
        }
        lock.unlock()

        if shouldTrip {
            AppLogger.trackpadPad.error("Multitouch ABI sanity check tripped: \(reason, privacy: .public). Disabling bridge cleanly.")
            failureHandler?()
        }
    }
}

private func multitouchFrameCallback(
    device: UnsafeMutableRawPointer?,
    touches: UnsafeMutableRawPointer?,
    numTouches: Int32,
    timestamp: Double,
    frame: Int32
) -> Int32 {
    MultitouchCallbackRouter.shared.handleRawFrame(
        deviceRef: device,
        touchesPtr: touches,
        count: numTouches,
        timestamp: timestamp
    )
    return 0
}

@MainActor
private enum MultitouchSymbols {
    typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFArray>?
    typealias MTContactCallbackFn = @convention(c) (
        UnsafeMutableRawPointer?,
        UnsafeMutableRawPointer?,
        Int32,
        Double,
        Int32
    ) -> Int32
    typealias MTRegisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallbackFn) -> Void
    typealias MTUnregisterContactFrameCallbackFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallbackFn) -> Void
    typealias MTDeviceStartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
    typealias MTDeviceStopFn = @convention(c) (UnsafeMutableRawPointer) -> Void
    typealias MTDeviceIsBuiltInFn = @convention(c) (UnsafeMutableRawPointer) -> Bool
    typealias MTDeviceGetDeviceIDFn = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32

    typealias MTActuatorCreateFromDeviceIDFn = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
    typealias MTActuatorOpenFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    typealias MTActuatorCloseFn = @convention(c) (UnsafeMutableRawPointer) -> Int32
    typealias MTActuatorActuateFn = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport",
        RTLD_LAZY
    )

    private static func sym<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle, let ptr = dlsym(handle, name) else { return nil }
        return unsafeBitCast(ptr, to: type)
    }

    static let createList = sym("MTDeviceCreateList", as: MTDeviceCreateListFn.self)
    static let registerCallback = sym("MTRegisterContactFrameCallback", as: MTRegisterContactFrameCallbackFn.self)
    static let unregisterCallback = sym("MTUnregisterContactFrameCallback", as: MTUnregisterContactFrameCallbackFn.self)
    static let startDevice = sym("MTDeviceStart", as: MTDeviceStartFn.self)
    static let stopDevice = sym("MTDeviceStop", as: MTDeviceStopFn.self)
    static let isBuiltIn = sym("MTDeviceIsBuiltIn", as: MTDeviceIsBuiltInFn.self)
    static let getDeviceID = sym("MTDeviceGetDeviceID", as: MTDeviceGetDeviceIDFn.self)

    static let actuatorCreate = sym("MTActuatorCreateFromDeviceID", as: MTActuatorCreateFromDeviceIDFn.self)
    static let actuatorOpen = sym("MTActuatorOpen", as: MTActuatorOpenFn.self)
    static let actuatorClose = sym("MTActuatorClose", as: MTActuatorCloseFn.self)
    static let actuatorActuate = sym("MTActuatorActuate", as: MTActuatorActuateFn.self)

    static var isCoreAvailable: Bool {
        createList != nil
            && registerCallback != nil
            && unregisterCallback != nil
            && startDevice != nil
            && stopDevice != nil
    }
}

private struct TrackedDevice {
    let address: UInt
    let builtIn: Bool
    let deviceID: UInt64
}

/// Manages lifecycle of global multitouch contact streams across built-in MacBook and external Magic Trackpads.
/// Enforces an asynchronous drain delay before `MTDeviceStop()` to prevent framework `CFRelease(NULL)` race crashes.
@MainActor
public final class MultitouchBridge {
    public private(set) var isAvailable: Bool = MultitouchSymbols.isCoreAvailable
    public private(set) var isRunning: Bool = false
    public private(set) var isHealthy: Bool = true
    public private(set) var connectedDeviceCount: Int = 0
    public private(set) var hasExternalTrackpad: Bool = false

    public var onFastPathTouchStateChanged: (@Sendable (Bool, Int, Bool) -> Void)?
    public var onFrame: (@MainActor (TrackpadFrame) -> Void)?
    public var onStatusChanged: (@MainActor () -> Void)?

    private var activeDevices: [TrackedDevice] = []
    private var actuatorAddress: UInt?
    private let lifecycleQueue = DispatchQueue(label: "com.macstash.trackpadpad.mtlifecycle")
    private var isDrainPending = false
    private var pendingStartAfterDrain = false
    private var lifecycleGeneration: UInt64 = 0

    public init() {}

    public func start() {
        guard isAvailable else {
            AppLogger.trackpadPad.warning("MultitouchSupport.framework symbols unavailable; Trackpad Pad hardware input disabled.")
            onStatusChanged?()
            return
        }
        if isDrainPending {
            pendingStartAfterDrain = true
            return
        }
        guard !isRunning else { return }
        pendingStartAfterDrain = false
        lifecycleGeneration &+= 1

        guard let createList = MultitouchSymbols.createList,
              let registerCallback = MultitouchSymbols.registerCallback,
              let startDevice = MultitouchSymbols.startDevice else {
            isAvailable = false
            onStatusChanged?()
            return
        }

        guard let retainedList = createList() else {
            connectedDeviceCount = 0
            hasExternalTrackpad = false
            AppLogger.trackpadPad.info("MTDeviceCreateList returned nil (no trackpad devices detected).")
            onStatusChanged?()
            return
        }

        let cfArray = retainedList.takeRetainedValue()
        let count = CFArrayGetCount(cfArray)
        var discovered: [TrackedDevice] = []
        var builtInMap: [UInt64: Bool] = [:]

        for idx in 0..<count {
            guard let rawPtr = CFArrayGetValueAtIndex(cfArray, idx) else { continue }
            let mutablePtr = UnsafeMutableRawPointer(mutating: rawPtr)
            // Retain device explicitly so deferred MTDeviceStop always sees a live object.
            _ = Unmanaged<AnyObject>.fromOpaque(mutablePtr).retain()

            let builtIn = MultitouchSymbols.isBuiltIn?(mutablePtr) ?? true
            var devID: UInt64 = 0
            if let getID = MultitouchSymbols.getDeviceID {
                _ = getID(mutablePtr, &devID)
            }
            let addr = UInt(bitPattern: mutablePtr)
            builtInMap[UInt64(addr)] = builtIn
            discovered.append(TrackedDevice(address: addr, builtIn: builtIn, deviceID: devID))
        }

        guard !discovered.isEmpty else {
            connectedDeviceCount = 0
            hasExternalTrackpad = false
            onStatusChanged?()
            return
        }

        let fastPath = onFastPathTouchStateChanged ?? { _, _, _ in }
        MultitouchCallbackRouter.shared.configure(
            deviceBuiltInMap: builtInMap,
            fastPathTouchHandler: fastPath,
            frameHandler: { [weak self] frame in
                Task { @MainActor [weak self] in
                    self?.onFrame?(frame)
                }
            },
            abiFailureHandler: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.handleABIFailure()
                }
            }
        )

        var startedDevices: [TrackedDevice] = []
        for dev in discovered {
            guard let ptr = UnsafeMutableRawPointer(bitPattern: dev.address) else { continue }
            registerCallback(ptr, multitouchFrameCallback)
            let status = startDevice(ptr, 0)
            if status == 0 {
                startedDevices.append(dev)
            } else {
                MultitouchSymbols.unregisterCallback?(ptr, multitouchFrameCallback)
                Unmanaged<AnyObject>.fromOpaque(ptr).release()
                AppLogger.trackpadPad.warning("MTDeviceStart failed for device id=\(dev.deviceID) status=\(status)")
            }
        }

        activeDevices = startedDevices
        connectedDeviceCount = startedDevices.count
        hasExternalTrackpad = startedDevices.contains(where: { !$0.builtIn })
        isRunning = !startedDevices.isEmpty
        isHealthy = isRunning
        openOptionalActuator(from: startedDevices)
        AppLogger.trackpadPad.info("MultitouchBridge started with \(self.connectedDeviceCount) device(s) (external=\(self.hasExternalTrackpad)).")
        onStatusChanged?()
    }

    public func stop() {
        pendingStartAfterDrain = false
        lifecycleGeneration &+= 1
        let drainGeneration = lifecycleGeneration

        closeOptionalActuator()
        MultitouchCallbackRouter.shared.deactivate()

        let devicesToStop = activeDevices
        activeDevices.removeAll()
        isRunning = false
        connectedDeviceCount = 0
        hasExternalTrackpad = false

        guard !devicesToStop.isEmpty else {
            onStatusChanged?()
            return
        }

        if let unregister = MultitouchSymbols.unregisterCallback {
            for dev in devicesToStop {
                if let ptr = UnsafeMutableRawPointer(bitPattern: dev.address) {
                    unregister(ptr, multitouchFrameCallback)
                }
            }
        }

        // Drain delay prevents CFRelease(NULL) race inside MultitouchSupport's internal thread.
        let addresses = devicesToStop.map(\.address)
        let stopFn = MultitouchSymbols.stopDevice
        let drainDelay = Defaults.TrackpadPad.multitouchStopDrainSeconds
        isDrainPending = true
        lifecycleQueue.asyncAfter(deadline: .now() + drainDelay) { [weak self] in
            if let stopFn {
                for addr in addresses {
                    if let ptr = UnsafeMutableRawPointer(bitPattern: addr) {
                        stopFn(ptr)
                        Unmanaged<AnyObject>.fromOpaque(ptr).release()
                    }
                }
            } else {
                for addr in addresses {
                    if let ptr = UnsafeMutableRawPointer(bitPattern: addr) {
                        Unmanaged<AnyObject>.fromOpaque(ptr).release()
                    }
                }
            }
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isDrainPending = false
                if self.pendingStartAfterDrain && drainGeneration == self.lifecycleGeneration {
                    self.pendingStartAfterDrain = false
                    self.start()
                }
            }
        }
        onStatusChanged?()
    }

    /// Safe non-blocking shutdown invoked during `applicationWillTerminate`.
    public func shutdownForTermination() {
        closeOptionalActuator()
        MultitouchCallbackRouter.shared.deactivate()
        if let unregister = MultitouchSymbols.unregisterCallback {
            for dev in activeDevices {
                if let ptr = UnsafeMutableRawPointer(bitPattern: dev.address) {
                    unregister(ptr, multitouchFrameCallback)
                }
            }
        }
        activeDevices.removeAll()
        isRunning = false
    }

    public func reconnectDevices() {
        stop()
        if isDrainPending {
            pendingStartAfterDrain = true
        } else {
            start()
        }
    }

    /// Fires a subtle Force Touch actuator tap via `MTActuator` when available; returns `false` to fall back to `HapticManager`.
    public func triggerActuatorTap(strong: Bool) -> Bool {
        guard let addr = actuatorAddress,
              let ptr = UnsafeMutableRawPointer(bitPattern: addr),
              let actuate = MultitouchSymbols.actuatorActuate else {
            return false
        }
        // Force Touch firmware stable actuation IDs: 3 (medium crisp tick), 6 (strong click).
        let actuationID: Int32 = strong ? 6 : 3
        let status = actuate(ptr, actuationID, 0, strong ? 1.0 : 0.6, 0.0)
        return status == 0
    }

    private func handleABIFailure() {
        isHealthy = false
        stop()
    }

    private func openOptionalActuator(from devices: [TrackedDevice]) {
        guard let createActuator = MultitouchSymbols.actuatorCreate,
              let openActuator = MultitouchSymbols.actuatorOpen,
              let preferred = devices.first(where: { $0.builtIn }) ?? devices.first,
              preferred.deviceID != 0,
              let actuator = createActuator(preferred.deviceID) else {
            return
        }
        if openActuator(actuator) == 0 {
            actuatorAddress = UInt(bitPattern: actuator)
        } else {
            Unmanaged<AnyObject>.fromOpaque(actuator).release()
        }
    }

    private func closeOptionalActuator() {
        guard let addr = actuatorAddress,
              let ptr = UnsafeMutableRawPointer(bitPattern: addr) else {
            actuatorAddress = nil
            return
        }
        _ = MultitouchSymbols.actuatorClose?(ptr)
        Unmanaged<AnyObject>.fromOpaque(ptr).release()
        actuatorAddress = nil
    }
}
