import Foundation

/// Accumulates fine-grained trackpad/mouse scroll deltas so discrete controls
/// (Keep Awake stops, Pomodoro minutes) advance reliably even on slow swipes.
public struct ScrollDeltaAccumulator: Sendable {
    public private(set) var accumulatedDelta: Double = 0.0
    public private(set) var lastAction: ControlAction?

    private static let baseSensitivity: Double = 0.005
    private static let keepAwakeStops: [Double] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
    private static let keepAwakeThreshold: Double = 0.12
    private static let timerMinuteStep: Double = 1.0 / 60.0

    public init() {}

    /// Applies a normalized scroll delta for the given action and returns the new
    /// clamped value in `0.0...1.0`, or `nil` if the accumulated delta has not yet
    /// crossed the next discrete step threshold.
    public mutating func apply(
        action: ControlAction,
        currentValue: Double,
        rawDelta: Double,
        brightnessStepFraction: Float = Defaults.Brightness.stepFraction
    ) -> Double? {
        guard abs(rawDelta) > 0.0001 else { return nil }

        if lastAction != action {
            accumulatedDelta = 0.0
            lastAction = action
        }

        let clampedCurrent = max(0.0, min(1.0, currentValue))

        switch action {
        case .keepAwake:
            accumulatedDelta += rawDelta * Self.baseSensitivity
            guard abs(accumulatedDelta) >= Self.keepAwakeThreshold else {
                return nil
            }
            let currentIdx = nearestKeepAwakeIndex(for: clampedCurrent)
            let direction = accumulatedDelta > 0 ? 1 : -1
            let nextIdx = max(0, min(Self.keepAwakeStops.count - 1, currentIdx + direction))
            accumulatedDelta = 0.0
            return Self.keepAwakeStops[nextIdx]

        case .timer:
            accumulatedDelta += rawDelta * Self.baseSensitivity
            let rawMinuteDelta = accumulatedDelta / Self.timerMinuteStep
            let wholeMinutes = Int(rawMinuteDelta.rounded(.towardZero))
            guard wholeMinutes != 0 else {
                return nil
            }
            accumulatedDelta -= Double(wholeMinutes) * Self.timerMinuteStep
            let currentMinutes = max(1, min(60, Int(round(clampedCurrent * 60.0))))
            let nextMinutes = max(1, min(60, currentMinutes + wholeMinutes))
            return Double(nextMinutes) / 60.0

        case .brightness:
            let sensitivity = BrightnessPolicy.scrollSensitivity(forStepFraction: brightnessStepFraction)
            accumulatedDelta = 0.0
            return max(0.0, min(1.0, clampedCurrent + rawDelta * sensitivity))

        case .volume, .keyboardBrightness:
            accumulatedDelta = 0.0
            return max(0.0, min(1.0, clampedCurrent + rawDelta * Self.baseSensitivity))

        case .mediaPlayback, .none:
            accumulatedDelta = 0.0
            return nil
        }
    }

    public mutating func reset() {
        accumulatedDelta = 0.0
        lastAction = nil
    }

    private func nearestKeepAwakeIndex(for value: Double) -> Int {
        var bestIndex = 0
        var bestDistance = Double.greatestFiniteMagnitude
        for (idx, stop) in Self.keepAwakeStops.enumerated() {
            let d = abs(value - stop)
            if d < bestDistance {
                bestDistance = d
                bestIndex = idx
            }
        }
        return bestIndex
    }
}
