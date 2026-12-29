import Foundation
import CoreGraphics

public final class SoftwareDimmingService: BrightnessControlProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var dimmedDisplays = Set<CGDirectDisplayID>()
    private var levels: [CGDirectDisplayID: Float] = [:]

    public init() {}

    deinit {
        restoreAllDisplays()
    }

    public func getBrightness(for display: DisplayInfo) async -> Float {
        lock.withLock {
            levels[display.id] ?? Defaults.Brightness.defaultLevel
        }
    }

    public func setBrightness(_ level: Float, for display: DisplayInfo) async -> Bool {
        return applyGammaBrightness(level, minFloor: 0.05, for: display)
    }

    /// Forces full software blackout (0.0 gamma) for an explicit user blackout toggle.
    /// Restored immediately via `restore(display:)`, `setBrightness(_:for:)`, or app exit.
    public func setBlackout(_ enabled: Bool, for display: DisplayInfo) async -> Bool {
        if enabled {
            return applyGammaBrightness(0.0, minFloor: 0.0, for: display)
        }
        restore(display: display)
        let saved = lock.withLock { levels[display.id] ?? Defaults.Brightness.defaultLevel }
        if saved < 0.99 {
            return applyGammaBrightness(max(0.05, saved), minFloor: 0.05, for: display)
        }
        return true
    }

    private func applyGammaBrightness(_ level: Float, minFloor: Float, for display: DisplayInfo) -> Bool {
        let clamped = BrightnessPolicy.clamp(level)
        if minFloor > 0 {
            lock.withLock {
                levels[display.id] = clamped
            }
        }

        let tableSize: UInt32 = 256
        var redTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var greenTable = [CGGammaValue](repeating: 0, count: Int(tableSize))
        var blueTable = [CGGammaValue](repeating: 0, count: Int(tableSize))

        let effectiveLevel = max(minFloor, clamped)

        for i in 0..<Int(tableSize) {
            let val = (CGGammaValue(i) / CGGammaValue(tableSize - 1)) * CGGammaValue(effectiveLevel)
            redTable[i] = val
            greenTable[i] = val
            blueTable[i] = val
        }

        let result = CGSetDisplayTransferByTable(
            display.id,
            tableSize,
            &redTable,
            &greenTable,
            &blueTable
        )

        if result == .success {
            lock.withLock {
                _ = dimmedDisplays.insert(display.id)
            }
            return true
        }

        AppLogger.brightness.warning("Failed to set gamma table for display \(display.id)")
        return false
    }

    public func restore(display: DisplayInfo) {
        lock.lock()
        let wasDimmed = dimmedDisplays.remove(display.id) != nil
        lock.unlock()
        guard wasDimmed else { return }
        CGDisplayRestoreColorSyncSettings()
    }

    public func restoreAllDisplays() {
        lock.lock()
        let hasDimmed = !dimmedDisplays.isEmpty
        dimmedDisplays.removeAll()
        lock.unlock()
        guard hasDimmed else { return }
        CGDisplayRestoreColorSyncSettings()
        AppLogger.brightness.info("Restored all displays color sync and gamma settings")
    }
}
