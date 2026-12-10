import Foundation
import MacStashCore

public enum AudioSpectrumEngineTests {
    public static func run() {
        testBandCountAndLogarithmicFrequencyLayout()
        testSilenceDecaysBandsCleanlyTowardZero()
        testSubBassEnergyRaisesLeftBandsMoreThanTreble()
        testTrebleSparkleRaisesRightBandsWithoutStuckFlatness()
        testFallbackEnvelopeRemainsBoundedAndDynamic()
        testInvalidInputReturnsZeroBandsSafely()
    }

    private static func testBandCountAndLogarithmicFrequencyLayout() {
        TestAssertion.assertEqual(AudioSpectrumEngine.bandCount, 7, "Spectrum engine must expose 7 frequency bands")
        TestAssertion.assertEqual(AudioSpectrumEngine.frequencyBands.count, 7, "Frequency ranges count must match 7 bands")
        TestAssertion.assertEqual(AudioSpectrumEngine.zeroBands.count, 7, "Zero bands baseline must have 7 elements")

        for i in 0..<AudioSpectrumEngine.frequencyBands.count {
            let band = AudioSpectrumEngine.frequencyBands[i]
            TestAssertion.assertTrue(band.lowHz < band.highHz, "Band \(i) lowHz must be less than highHz")
            if i > 0 {
                let prev = AudioSpectrumEngine.frequencyBands[i - 1]
                TestAssertion.assertTrue(prev.highHz <= band.lowHz + 0.001, "Log bands must be ordered without inversion")
            }
        }
    }

    private static func testSilenceDecaysBandsCleanlyTowardZero() {
        var state = AudioSpectrumState(smoothedBands: [0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3])
        let silentMagnitudes = [Float](repeating: 0.0, count: 1024)

        for _ in 0..<25 {
            _ = AudioSpectrumEngine.processFFTMagnitudesSquared(
                silentMagnitudes,
                sampleRate: 48_000.0,
                fftLength: 2048,
                state: &state
            )
        }

        for (idx, level) in state.smoothedBands.enumerated() {
            TestAssertion.assertTrue(level < 0.02, "Silent frames must decay band \(idx) down near 0.0, got \(level)")
        }
    }

    private static func testSubBassEnergyRaisesLeftBandsMoreThanTreble() {
        var state = AudioSpectrumState()
        let fftLength = 2048
        let sampleRate = 48_000.0
        let binHz = sampleRate / Double(fftLength)
        var mags = [Float](repeating: 0.0, count: fftLength / 2)

        // Inject strong 60 Hz kick signal (falls strictly inside band 0: 35-90 Hz)
        let kickBin = max(1, Int(round(60.0 / binHz)))
        mags[kickBin] = Float(Double(fftLength * fftLength) * 0.10)

        var output = AudioSpectrumEngine.zeroBands
        for _ in 0..<6 {
            output = AudioSpectrumEngine.processFFTMagnitudesSquared(
                mags,
                sampleRate: sampleRate,
                fftLength: fftLength,
                state: &state
            )
        }

        TestAssertion.assertTrue(output[0] > 0.75, "Sub-bass bin must strongly drive bar 0, got \(output[0])")
        TestAssertion.assertTrue(output[0] > output[6] + 0.5, "Pure sub-bass must leave high treble bar 6 low (bar0=\(output[0]), bar6=\(output[6]))")
    }

    private static func testTrebleSparkleRaisesRightBandsWithoutStuckFlatness() {
        var state = AudioSpectrumState()
        let fftLength = 2048
        let sampleRate = 48_000.0
        let binHz = sampleRate / Double(fftLength)
        var mags = [Float](repeating: 0.0, count: fftLength / 2)

        // Inject moderate 8 kHz hi-hat energy (band 6: 4200-12500 Hz)
        let hatBin = min((fftLength / 2) - 2, Int(round(8000.0 / binHz)))
        mags[hatBin] = Float(Double(fftLength * fftLength) * 0.04)

        var output = AudioSpectrumEngine.zeroBands
        for _ in 0..<6 {
            output = AudioSpectrumEngine.processFFTMagnitudesSquared(
                mags,
                sampleRate: sampleRate,
                fftLength: fftLength,
                state: &state
            )
        }

        TestAssertion.assertTrue(output[6] > 0.5, "8 kHz energy must light up band 6 cleanly, got \(output[6])")
        TestAssertion.assertTrue(output[0] < 0.1, "Pure treble impulse must not falsely trigger bass bar 0, got \(output[0])")
    }

    private static func testFallbackEnvelopeRemainsBoundedAndDynamic() {
        var state = AudioSpectrumState()
        var samples: [[Double]] = []
        for _ in 0..<90 {
            let frame = AudioSpectrumEngine.stepFallbackEnvelope(
                state: &state,
                dt: 1.0 / 60.0,
                trackSeed: 1.0,
                volumeScale: 0.9
            )
            TestAssertion.assertEqual(frame.count, 7, "Fallback frame must emit 7 bars")
            for val in frame {
                TestAssertion.assertTrue(val >= 0.0 && val <= 1.0, "Fallback value must stay bounded in [0, 1], got \(val)")
            }
            samples.append(frame)
        }

        let bar0Min = samples.map { $0[0] }.min() ?? 1.0
        let bar0Max = samples.map { $0[0] }.max() ?? 0.0
        TestAssertion.assertTrue((bar0Max - bar0Min) > 0.35, "Fallback bass bar must bounce dynamically rather than staying static (range \(bar0Min)...\(bar0Max))")
    }

    private static func testInvalidInputReturnsZeroBandsSafely() {
        var state = AudioSpectrumState()
        let out = AudioSpectrumEngine.processFFTMagnitudesSquared(
            [],
            sampleRate: 48_000.0,
            fftLength: 2048,
            state: &state
        )
        TestAssertion.assertEqual(out, AudioSpectrumEngine.zeroBands, "Short magnitude buffer must return zero bands safely")
    }
}
