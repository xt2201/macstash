import Foundation

/// Live status of the macOS CoreAudio Process Tap audio capture stream.
public enum AudioTapSignalState: String, Sendable, Equatable {
    case idle
    case awaitingSignal
    case capturingLiveAudio
    case silentPermissionSuspected
    case unavailable
}

/// Mutable DSP state carried between frames for smooth 7-band audio visualization.
public struct AudioSpectrumState: Sendable, Equatable {
    public var smoothedBands: [Double]
    public var adaptivePeakDb: Double
    public var previousSubBassEnergy: Double
    public var fallbackPhase: Double

    public init(
        smoothedBands: [Double] = AudioSpectrumEngine.zeroBands,
        adaptivePeakDb: Double = -46.0,
        previousSubBassEnergy: Double = 0.0,
        fallbackPhase: Double = 0.0
    ) {
        if smoothedBands.count == AudioSpectrumEngine.bandCount {
            self.smoothedBands = smoothedBands
        } else {
            self.smoothedBands = AudioSpectrumEngine.zeroBands
        }
        self.adaptivePeakDb = adaptivePeakDb
        self.previousSubBassEnergy = previousSubBassEnergy
        self.fallbackPhase = fallbackPhase
    }
}

/// Pure DSP domain engine mapping FFT power spectra and beat-transient fallback envelopes
/// into 7 perceptually balanced, normalized frequency bands (`0.0...1.0`).
public enum AudioSpectrumEngine {
    public static let bandCount: Int = 7
    public static let zeroBands: [Double] = [Double](repeating: 0.0, count: bandCount)

    /// 7 logarithmic frequency bands calibrated from sub-bass kick (`35Hz`) to air (`12.5kHz`).
    public static let frequencyBands: [(lowHz: Double, highHz: Double)] = [
        (35.0, 90.0),
        (90.0, 185.0),
        (185.0, 380.0),
        (380.0, 820.0),
        (820.0, 1800.0),
        (1800.0, 4200.0),
        (4200.0, 12500.0)
    ]

    /// Maps squared FFT magnitudes (`vDSP_zvmags` output) into 7 smoothed normalized bar levels.
    @discardableResult
    public static func processFFTMagnitudesSquared(
        _ magnitudesSquared: [Float],
        sampleRate: Double,
        fftLength: Int,
        state: inout AudioSpectrumState
    ) -> [Double] {
        guard fftLength >= 64,
              sampleRate >= 8000.0,
              magnitudesSquared.count >= (fftLength / 2) else {
            return zeroBands
        }

        if state.smoothedBands.count != bandCount {
            state.smoothedBands = zeroBands
        }

        let halfN = fftLength / 2
        let binHz = sampleRate / Double(fftLength)
        // Compensates vDSP_fft_zrip 2x scaling and Hann window coherent gain across fftLength bins.
        let powerNormFactor = 1.0 / (Double(fftLength * fftLength) * 0.125)

        var bandDbs = [Double](repeating: -72.0, count: bandCount)
        for bandIdx in 0..<bandCount {
            let range = frequencyBands[bandIdx]
            let lowBin = max(1, Int(floor(range.lowHz / binHz)))
            let highBin = min(halfN - 1, max(lowBin, Int(ceil(range.highHz / binHz))))

            var maxPower = 0.0
            var sumPower = 0.0
            for bin in lowBin...highBin {
                let power = max(0.0, Double(magnitudesSquared[bin])) * powerNormFactor
                if power > maxPower {
                    maxPower = power
                }
                sumPower += power
            }
            let binCount = Double(max(1, highBin - lowBin + 1))
            let meanPower = sumPower / binCount
            // Peak-weighted blend preserves narrow hi-hats/harmonics in wide upper frequency bands.
            let blendedPower = 0.65 * maxPower + 0.35 * meanPower
            let rawDb = 10.0 * log10(max(blendedPower, 1e-12))
            // Mild pink-noise compensation keeps high bands lively while preserving natural left-to-right roll-off.
            let tiltDb = Double(bandIdx) * 1.45
            bandDbs[bandIdx] = rawDb + tiltDb
        }

        let framePeakDb = bandDbs.max() ?? -78.0
        if framePeakDb < -68.0 {
            for i in 0..<bandCount {
                state.smoothedBands[i] *= 0.78
                if state.smoothedBands[i] < 0.005 {
                    state.smoothedBands[i] = 0.0
                }
            }
            state.adaptivePeakDb = max(-58.0, state.adaptivePeakDb - 0.14)
            state.previousSubBassEnergy *= 0.75
            return state.smoothedBands
        }

        if framePeakDb > state.adaptivePeakDb {
            state.adaptivePeakDb += (framePeakDb - state.adaptivePeakDb) * 0.55
        } else {
            state.adaptivePeakDb = max(-58.0, state.adaptivePeakDb - 0.08)
        }

        let dynamicWindowDb = 26.0
        let floorDb = state.adaptivePeakDb - dynamicWindowDb

        let subBassNorm = max(0.0, min(1.0, ((0.6 * bandDbs[0] + 0.4 * bandDbs[1]) - floorDb) / dynamicWindowDb))
        let onsetFlux = max(0.0, subBassNorm - state.previousSubBassEnergy)
        state.previousSubBassEnergy = subBassNorm

        for i in 0..<bandCount {
            let normalized = max(0.0, min(1.0, (bandDbs[i] - floorDb) / dynamicWindowDb))
            var shaped = pow(normalized, 1.08)
            if i <= 2 && onsetFlux > 0.05 {
                shaped = min(1.0, shaped + onsetFlux * 0.45)
            }

            let alpha = shaped > state.smoothedBands[i] ? 0.80 : 0.22
            let next = state.smoothedBands[i] + (shaped - state.smoothedBands[i]) * alpha
            state.smoothedBands[i] = max(0.0, min(1.0, next))
        }

        return state.smoothedBands
    }

    /// Generates a dynamic 7-band beat-reactive fallback silhouette when CoreAudio Process Tap
    /// is unavailable or awaiting macOS System Audio Recording permission.
    @discardableResult
    public static func stepFallbackEnvelope(
        state: inout AudioSpectrumState,
        dt: Double,
        trackSeed: Double,
        volumeScale: Double
    ) -> [Double] {
        if state.smoothedBands.count != bandCount {
            state.smoothedBands = zeroBands
        }

        let safeDt = max(0.001, min(0.1, dt))
        let clampedVolume = max(0.45, min(1.0, volumeScale))
        state.fallbackPhase += safeDt * (2.15 * max(0.65, trackSeed))

        let beat = state.fallbackPhase
        // Broad kick/sub-bass body paired with melodic mid swell and crisp hi-hat sparkles
        let kick = pow(max(0.0, sin(beat * .pi)), 2.4)
        let bassLine = pow(max(0.0, sin((beat * 1.5 + 0.25) * .pi)), 1.6)
        let clap = pow(max(0.0, sin((beat * 2.0 + 0.5) * .pi)), 4.0)
        let vocalSwell = 0.5 * (sin(beat * 0.72 + trackSeed) + 1.0)
        let hiHat = pow(max(0.0, sin((beat * 4.0 + 0.15) * .pi)), 5.0)

        let rawTargets: [Double] = [
            min(1.0, (0.72 * kick + 0.34 * bassLine + 0.14) * clampedVolume),
            min(1.0, (0.60 * kick + 0.42 * bassLine + 0.10) * clampedVolume),
            min(1.0, (0.34 * bassLine + 0.36 * vocalSwell + 0.24 * clap) * clampedVolume),
            min(1.0, (0.40 * vocalSwell + 0.32 * clap + 0.12 * kick) * clampedVolume),
            min(1.0, (0.24 * vocalSwell + 0.26 * clap + 0.18 * hiHat) * clampedVolume),
            min(1.0, (0.10 * vocalSwell + 0.24 * hiHat + 0.08 * clap) * clampedVolume),
            min(1.0, (0.22 * hiHat + 0.04 * clap) * clampedVolume)
        ]

        for i in 0..<bandCount {
            let shaped = max(0.0, min(1.0, rawTargets[i]))
            let alpha = shaped > state.smoothedBands[i] ? 0.75 : 0.16
            state.smoothedBands[i] = max(0.0, min(1.0, state.smoothedBands[i] + (shaped - state.smoothedBands[i]) * alpha))
        }

        return state.smoothedBands
    }
}
