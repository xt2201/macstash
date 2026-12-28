import Foundation
import MacStashCore

public enum ScrollDeltaAccumulatorTests {
    public static func run() {
        testKeepAwakeSlowScrollAdvancesAcrossAllBuckets()
        testTimerSlowScrollAdvancesMinuteByMinute()
        testBrightnessScalesWithStepFraction()
        testResetClearsAccumulatedDelta()
    }

    private static func testKeepAwakeSlowScrollAdvancesAcrossAllBuckets() {
        var acc = ScrollDeltaAccumulator()
        var current = 0.0
        var reachedStops: [Double] = [current]

        for _ in 0..<200 {
            if let next = acc.apply(action: .keepAwake, currentValue: current, rawDelta: 1.0) {
                current = next
                if reachedStops.last != next {
                    reachedStops.append(next)
                }
            }
        }

        TestAssertion.assertEqual(
            reachedStops,
            [0.0, 0.2, 0.4, 0.6, 0.8, 1.0],
            "Slow incremental scroll advances Keep Awake reliably across all 6 discrete buckets"
        )
    }

    private static func testTimerSlowScrollAdvancesMinuteByMinute() {
        var acc = ScrollDeltaAccumulator()
        var current = 25.0 / 60.0
        var transitions = 0

        for _ in 0..<20 {
            if let next = acc.apply(action: .timer, currentValue: current, rawDelta: 1.0) {
                current = next
                transitions += 1
            }
        }

        TestAssertion.assertTrue(transitions >= 2, "Slow incremental scroll advances Timer minutes without quantization trap")
        TestAssertion.assertTrue(current > 25.0 / 60.0, "Timer value increased after positive slow scroll ticks")
    }

    private static func testBrightnessScalesWithStepFraction() {
        var accFine = ScrollDeltaAccumulator()
        var accBalanced = ScrollDeltaAccumulator()
        var accCoarse = ScrollDeltaAccumulator()

        let fine = accFine.apply(action: .brightness, currentValue: 0.5, rawDelta: 10.0, brightnessStepFraction: 0.01) ?? 0.5
        let balanced = accBalanced.apply(action: .brightness, currentValue: 0.5, rawDelta: 10.0, brightnessStepFraction: 0.05) ?? 0.5
        let coarse = accCoarse.apply(action: .brightness, currentValue: 0.5, rawDelta: 10.0, brightnessStepFraction: 0.10) ?? 0.5

        TestAssertion.assertTrue(fine > 0.5 && fine < balanced, "Ultra-fine step fraction moves brightness slower than balanced")
        TestAssertion.assertTrue(coarse > balanced, "Coarse step fraction moves brightness faster than balanced")
    }

    private static func testResetClearsAccumulatedDelta() {
        var acc = ScrollDeltaAccumulator()
        let first = acc.apply(action: .keepAwake, currentValue: 0.0, rawDelta: 10.0)
        TestAssertion.assertTrue(first == nil, "Partial Keep Awake scroll below threshold returns nil")
        TestAssertion.assertTrue(acc.accumulatedDelta > 0.0, "Accumulator stores partial Keep Awake scroll delta")
        acc.reset()
        TestAssertion.assertEqual(acc.accumulatedDelta, 0.0, "Reset clears leftover accumulated delta")
        TestAssertion.assertTrue(acc.lastAction == nil, "Reset clears lastAction tracking")
    }
}
