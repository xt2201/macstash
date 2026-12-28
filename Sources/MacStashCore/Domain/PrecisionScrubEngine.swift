import Foundation

/// Axis routing preference for two-finger trackpad scrubbing.
public enum ScrubAxisPreference: Sendable {
    case auto
    case horizontalOnly
    case verticalOrHorizontal
}

/// Velocity curve zone describing active scrubbing precision.
public enum ScrubPrecisionZone: Equatable, Sendable {
    case microPrecision
    case cruise
    case fastSweep
}

/// Output delta produced by `PrecisionScrubEngine` for a single trackpad/wheel event.
public struct ScrubStepResult: Equatable, Sendable {
    public let deltaSeconds: Double
    public let zone: ScrubPrecisionZone
    public let recommendedHapticStepSeconds: Double
    public let velocityPtPerSec: Double

    public init(
        deltaSeconds: Double,
        zone: ScrubPrecisionZone,
        recommendedHapticStepSeconds: Double,
        velocityPtPerSec: Double
    ) {
        self.deltaSeconds = deltaSeconds
        self.zone = zone
        self.recommendedHapticStepSeconds = recommendedHapticStepSeconds
        self.velocityPtPerSec = velocityPtPerSec
    }
}

/// Velocity-adaptive, axis-locked two-finger trackpad scrubbing engine.
/// Provides sub-second surgical precision during slow drags and rapid traversal during fast flicks.
public struct PrecisionScrubEngine: Sendable {
    private enum LockedAxis: Sendable {
        case horizontal
        case vertical
    }

    private var lockedAxis: LockedAxis?
    private var cumulativeX: Double = 0.0
    private var cumulativeY: Double = 0.0
    private var lastEventUptime: TimeInterval = 0.0
    private var smoothedVelocity: Double = 0.0

    public init() {}

    /// Resets per-gesture axis lock and velocity tracking (call on `.began`, `.ended`, `.cancelled`).
    public mutating func reset() {
        lockedAxis = nil
        cumulativeX = 0.0
        cumulativeY = 0.0
        lastEventUptime = 0.0
        smoothedVelocity = 0.0
    }

    /// Processes a scroll-wheel event for audio/video timeline scrubbing.
    public mutating func processAudioScroll(
        rawDeltaX: Double,
        rawDeltaY: Double,
        isDirectionInvertedFromDevice: Bool,
        hasPreciseDeltas: Bool,
        uptime: TimeInterval,
        duration: Double,
        axisPreference: ScrubAxisPreference = .auto
    ) -> ScrubStepResult? {
        let effectiveX = hasPreciseDeltas ? rawDeltaX : (rawDeltaX * 10.0)
        let effectiveY = hasPreciseDeltas ? rawDeltaY : (rawDeltaY * 10.0)
        let vector = ScrollInputPolicy.normalize(
            rawDeltaX: effectiveX,
            rawDeltaY: effectiveY,
            isDirectionInvertedFromDevice: isDirectionInvertedFromDevice
        )

        guard let primaryDelta = resolveLockedPrimaryDelta(
            vector: vector,
            axisPreference: axisPreference
        ) else {
            return nil
        }

        let speed = updateSmoothedVelocity(primaryDelta: primaryDelta, uptime: uptime, hasPreciseDeltas: hasPreciseDeltas)
        let zone = Self.precisionZone(forVelocity: speed)
        let secPerPt = Self.secondsPerPoint(forVelocity: speed)
        let durScale = Self.durationScale(for: duration)
        let deltaSeconds = primaryDelta * secPerPt * durScale

        let hapticStep: Double
        switch zone {
        case .microPrecision: hapticStep = 1.0
        case .cruise: hapticStep = 5.0
        case .fastSweep: hapticStep = 15.0
        }

        return ScrubStepResult(
            deltaSeconds: deltaSeconds,
            zone: zone,
            recommendedHapticStepSeconds: hapticStep,
            velocityPtPerSec: speed
        )
    }

    /// Processes a scroll-wheel event for continuous hardware controls (Volume, Brightness, Backlight).
    /// Applies axis locking and a gentle velocity curve so slow swipes are ultra-fine and fast flicks cover range smoothly.
    public mutating func processContinuousControlScroll(
        rawDeltaX: Double,
        rawDeltaY: Double,
        isDirectionInvertedFromDevice: Bool,
        hasPreciseDeltas: Bool,
        uptime: TimeInterval,
        baseSensitivity: Double
    ) -> Double? {
        let effectiveX = hasPreciseDeltas ? rawDeltaX : (rawDeltaX * 10.0)
        let effectiveY = hasPreciseDeltas ? rawDeltaY : (rawDeltaY * 10.0)
        let vector = ScrollInputPolicy.normalize(
            rawDeltaX: effectiveX,
            rawDeltaY: effectiveY,
            isDirectionInvertedFromDevice: isDirectionInvertedFromDevice
        )

        guard let primaryDelta = resolveLockedPrimaryDelta(
            vector: vector,
            axisPreference: .verticalOrHorizontal
        ) else {
            return nil
        }

        let speed = updateSmoothedVelocity(primaryDelta: primaryDelta, uptime: uptime, hasPreciseDeltas: hasPreciseDeltas)
        let multiplier = Self.controlVelocityMultiplier(forVelocity: speed)
        return primaryDelta * baseSensitivity * multiplier
    }

    // MARK: - Pure Curves

    public static func precisionZone(forVelocity speed: Double) -> ScrubPrecisionZone {
        if speed <= 35.0 { return .microPrecision }
        if speed <= 260.0 { return .cruise }
        return .fastSweep
    }

    public static func secondsPerPoint(forVelocity speed: Double) -> Double {
        let v = max(0.0, speed)
        if v <= 35.0 {
            return 0.045 + (v / 35.0) * 0.045
        } else if v <= 260.0 {
            let t = (v - 35.0) / 225.0
            return 0.090 + t * t * 0.36
        } else {
            return min(2.2, 0.45 * (1.0 + 0.0045 * pow(v - 260.0, 1.12)))
        }
    }

    public static func durationScale(for duration: Double) -> Double {
        guard duration > 0.0 else { return 1.0 }
        return max(0.45, min(2.2, sqrt(max(30.0, duration) / 180.0)))
    }

    public static func controlVelocityMultiplier(forVelocity speed: Double) -> Double {
        let v = max(0.0, speed)
        if v < 35.0 {
            return 0.72 + (v / 35.0) * 0.28
        } else if v <= 240.0 {
            return 1.0 + ((v - 35.0) / 205.0) * 0.45
        } else {
            return min(1.85, 1.45 + ((v - 240.0) / 360.0) * 0.40)
        }
    }

    // MARK: - Internal Helpers

    private mutating func resolveLockedPrimaryDelta(
        vector: ScrollVector,
        axisPreference: ScrubAxisPreference
    ) -> Double? {
        guard vector.totalMotion > 0.001 else { return nil }

        switch axisPreference {
        case .horizontalOnly:
            if lockedAxis == nil {
                guard abs(vector.x) >= abs(vector.y) * 1.15, abs(vector.x) > 0.01 else {
                    return nil
                }
                lockedAxis = .horizontal
            }
            guard lockedAxis == .horizontal, abs(vector.x) > 0.001 else { return nil }
            return vector.x

        case .auto, .verticalOrHorizontal:
            if lockedAxis == nil {
                cumulativeX += abs(vector.x)
                cumulativeY += abs(vector.y)
                if hypot(cumulativeX, cumulativeY) >= 2.5 {
                    lockedAxis = cumulativeX >= cumulativeY ? .horizontal : .vertical
                } else {
                    return abs(vector.y) >= abs(vector.x) ? vector.y : vector.x
                }
            }
            switch lockedAxis {
            case .horizontal:
                return abs(vector.x) > 0.001 ? vector.x : nil
            case .vertical:
                return abs(vector.y) > 0.001 ? vector.y : nil
            case .none:
                return nil
            }
        }
    }

    private mutating func updateSmoothedVelocity(
        primaryDelta: Double,
        uptime: TimeInterval,
        hasPreciseDeltas: Bool
    ) -> Double {
        let dt: TimeInterval
        if lastEventUptime > 0, uptime >= lastEventUptime {
            dt = min(0.10, max(0.004, uptime - lastEventUptime))
        } else {
            dt = hasPreciseDeltas ? (1.0 / 60.0) : (1.0 / 20.0)
        }
        lastEventUptime = uptime
        let instSpeed = abs(primaryDelta) / dt
        if smoothedVelocity == 0.0 {
            smoothedVelocity = instSpeed
        } else {
            smoothedVelocity = smoothedVelocity * 0.65 + instSpeed * 0.35
        }
        return smoothedVelocity
    }
}
