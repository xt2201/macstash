import Foundation
import CoreAudio
import AudioToolbox
import Accelerate
import MacStashCore

/// Captures real-time stereo system audio via macOS 14.2+ CoreAudio Process Tap (`CATapDescription`)
/// and computes 5 smoothed FFT frequency bands (`40Hz-9kHz`) for beat-reactive visualizer bars.
/// Strictly idle-gated: starts only when audio is playing AND a visualizer UI consumer is visible,
/// and tears down all CoreAudio resources immediately on pause or hide.
final class SystemAudioTapAnalyzer: @unchecked Sendable {
    private let lock = NSLock()
    private var isRunning = false
    private var tapAttemptedThisSession = false
    private var smoothedBands: [Double] = [0.18, 0.18, 0.18, 0.18, 0.18]
    private var lastSignalUptime: TimeInterval = 0
    private var adaptivePeak: Double = 0.05

    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var sampleRate: Double = 48_000.0
    private var channelCount: UInt32 = 2
    private var isNonInterleaved: Bool = false

    // FFT scratch state (accessed exclusively from CoreAudio IOProc or locked teardown)
    private let fftLength = 512
    private var ringBuffer = [Float](repeating: 0, count: 512)
    private var ringWriteIndex = 0
    private var windowedSamples = [Float](repeating: 0, count: 512)
    private var hannWindow = [Float](repeating: 0, count: 512)
    private var realPart = [Float](repeating: 0, count: 256)
    private var imagPart = [Float](repeating: 0, count: 256)
    private var magnitudes = [Float](repeating: 0, count: 256)
    private var fftSetup: FFTSetup?

    init() {
        var window = [Float](repeating: 0, count: fftLength)
        vDSP_hann_window(&window, vDSP_Length(fftLength), Int32(vDSP_HANN_NORM))
        hannWindow = window
    }

    deinit {
        stop()
    }

    func startIfNeeded() {
        guard #available(macOS 14.2, *) else { return }
        lock.lock()
        let shouldStart = !isRunning && !tapAttemptedThisSession
        if shouldStart {
            tapAttemptedThisSession = true
        }
        lock.unlock()

        guard shouldStart else { return }
        startMacOS142Tap()
    }

    func resetSessionAttempt() {
        lock.lock()
        tapAttemptedThisSession = false
        lock.unlock()
    }

    func readBands() -> [Double]? {
        lock.lock()
        defer { lock.unlock() }
        guard isRunning else { return nil }
        let now = ProcessInfo.processInfo.systemUptime
        guard (now - lastSignalUptime) < 0.55 else {
            return nil
        }
        return smoothedBands
    }

    func stop() {
        let localIOProc: AudioDeviceIOProcID?
        let localAgg: AudioObjectID
        let localTap: AudioObjectID
        let localFFT: FFTSetup?

        lock.lock()
        localIOProc = ioProcID
        localAgg = aggregateDeviceID
        localTap = tapID
        localFFT = fftSetup
        ioProcID = nil
        aggregateDeviceID = kAudioObjectUnknown
        tapID = kAudioObjectUnknown
        fftSetup = nil
        isRunning = false
        smoothedBands = [0.18, 0.18, 0.18, 0.18, 0.18]
        lastSignalUptime = 0
        adaptivePeak = 0.05
        lock.unlock()

        if localAgg != kAudioObjectUnknown, let procID = localIOProc {
            _ = AudioDeviceStop(localAgg, procID)
            _ = AudioDeviceDestroyIOProcID(localAgg, procID)
        }
        if localAgg != kAudioObjectUnknown {
            _ = AudioHardwareDestroyAggregateDevice(localAgg)
        }
        if #available(macOS 14.2, *), localTap != kAudioObjectUnknown {
            _ = AudioHardwareDestroyProcessTap(localTap)
        }
        if let setup = localFFT {
            vDSP_destroy_fftsetup(setup)
        }
    }

    @available(macOS 14.2, *)
    private func startMacOS142Tap() {
        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        tapDesc.muteBehavior = .unmuted
        tapDesc.isPrivate = true

        var createdTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTapID)
        guard tapStatus == noErr, createdTapID != kAudioObjectUnknown else {
            AppLogger.audio.debug("CoreAudio ProcessTap unavailable (status \(tapStatus)); using envelope visualizer")
            return
        }

        guard let tapUID = readTapUID(tapID: createdTapID) else {
            _ = AudioHardwareDestroyProcessTap(createdTapID)
            return
        }

        let aggUID = "com.macstash.audiotap.\(UUID().uuidString)"
        let aggDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MacStash Audio Visualizer Tap",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUID,
                    kAudioSubTapDriftCompensationKey: true
                ]
            ]
        ]

        var createdAggID: AudioObjectID = kAudioObjectUnknown
        let aggStatus = AudioHardwareCreateAggregateDevice(aggDescription as CFDictionary, &createdAggID)
        guard aggStatus == noErr, createdAggID != kAudioObjectUnknown else {
            AppLogger.audio.debug("Failed to create aggregate device for tap (status \(aggStatus))")
            _ = AudioHardwareDestroyProcessTap(createdTapID)
            return
        }

        let format = readStreamFormat(deviceID: createdAggID)
        let log2n = vDSP_Length(round(log2(Double(fftLength))))
        guard let createdFFT = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            _ = AudioHardwareDestroyAggregateDevice(createdAggID)
            _ = AudioHardwareDestroyProcessTap(createdTapID)
            return
        }

        lock.lock()
        self.tapID = createdTapID
        self.aggregateDeviceID = createdAggID
        self.sampleRate = format.sampleRate
        self.channelCount = max(1, format.channels)
        self.isNonInterleaved = format.isNonInterleaved
        self.fftSetup = createdFFT
        self.ringBuffer = [Float](repeating: 0, count: fftLength)
        self.ringWriteIndex = 0
        lock.unlock()

        var createdIOProcID: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(&createdIOProcID, createdAggID, nil) { [weak self] _, inInputData, _, _, _ in
            self?.processAudioBufferList(inInputData)
        }
        guard procStatus == noErr, let validProcID = createdIOProcID else {
            AppLogger.audio.debug("Failed to create tap IOProc (status \(procStatus))")
            stop()
            return
        }

        lock.lock()
        self.ioProcID = validProcID
        self.isRunning = true
        lock.unlock()

        let startStatus = AudioDeviceStart(createdAggID, validProcID)
        if startStatus != noErr {
            AppLogger.audio.debug("Failed to start aggregate tap device (status \(startStatus))")
            stop()
        }
    }

    @available(macOS 14.2, *)
    private func readTapUID(tapID: AudioObjectID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var unmanagedUID: Unmanaged<CFString>?
        let status = AudioObjectGetPropertyData(tapID, &addr, 0, nil, &size, &unmanagedUID)
        guard status == noErr, let cfStr = unmanagedUID?.takeRetainedValue() else {
            return nil
        }
        return cfStr as String
    }

    private func readStreamFormat(deviceID: AudioObjectID) -> (sampleRate: Double, channels: UInt32, isNonInterleaved: Bool) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamFormat,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &asbd)
        guard status == noErr, asbd.mSampleRate > 1000 else {
            return (48_000.0, 2, false)
        }
        let nonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        return (asbd.mSampleRate, max(1, asbd.mChannelsPerFrame), nonInterleaved)
    }

    private func processAudioBufferList(_ bufferListPtr: UnsafePointer<AudioBufferList>) {
        let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: bufferListPtr))
        guard !abl.isEmpty, let firstData = abl[0].mData else { return }

        let byteSize = Int(abl[0].mDataByteSize)
        guard byteSize >= MemoryLayout<Float>.size else { return }

        let sr: Double
        let ch: Int
        let nonInterleaved: Bool
        lock.lock()
        let active = isRunning
        sr = sampleRate
        ch = Int(channelCount)
        nonInterleaved = isNonInterleaved
        lock.unlock()
        guard active else { return }

        if nonInterleaved {
            let frames = byteSize / MemoryLayout<Float>.size
            let ch0 = firstData.assumingMemoryBound(to: Float.self)
            let ch1 = abl.count > 1 ? abl[1].mData?.assumingMemoryBound(to: Float.self) : nil
            ingestMonoFrames(frames: frames) { idx in
                if let ch1 = ch1 {
                    return 0.5 * (ch0[idx] + ch1[idx])
                }
                return ch0[idx]
            }
        } else {
            let totalFloats = byteSize / MemoryLayout<Float>.size
            let frames = totalFloats / max(1, ch)
            let ptr = firstData.assumingMemoryBound(to: Float.self)
            ingestMonoFrames(frames: frames) { idx in
                if ch >= 2 {
                    let base = idx * ch
                    return 0.5 * (ptr[base] + ptr[base + 1])
                }
                return ptr[idx]
            }
        }

        computeFFTBands(sampleRate: sr)
    }

    private func ingestMonoFrames(frames: Int, sampleAt: (Int) -> Float) {
        guard frames > 0 else { return }
        for i in 0..<frames {
            ringBuffer[ringWriteIndex] = sampleAt(i)
            ringWriteIndex = (ringWriteIndex + 1) % fftLength
        }
    }

    private func computeFFTBands(sampleRate: Double) {
        guard let setup = fftSetup else { return }

        var rmsSum: Float = 0
        for i in 0..<fftLength {
            let sample = ringBuffer[(ringWriteIndex + i) % fftLength]
            windowedSamples[i] = sample * hannWindow[i]
            rmsSum += sample * sample
        }
        let rms = sqrt(rmsSum / Float(fftLength))

        realPart.withUnsafeMutableBufferPointer { realBuf in
            imagPart.withUnsafeMutableBufferPointer { imagBuf in
                guard let rBase = realBuf.baseAddress, let iBase = imagBuf.baseAddress else { return }
                var split = DSPSplitComplex(realp: rBase, imagp: iBase)
                windowedSamples.withUnsafeBufferPointer { winBuf in
                    winBuf.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: fftLength / 2) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(fftLength / 2))
                    }
                }
                let log2n = vDSP_Length(round(log2(Double(fftLength))))
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(fftLength / 2))
            }
        }

        let binHz = sampleRate / Double(fftLength)
        let edges: [(Double, Double)] = [
            (40.0, 140.0),
            (140.0, 340.0),
            (340.0, 950.0),
            (950.0, 2600.0),
            (2600.0, 9000.0)
        ]

        var bandEnergies = [Double](repeating: 0.0, count: 5)
        for (bandIdx, range) in edges.enumerated() {
            let lowBin = max(1, Int(floor(range.0 / binHz)))
            let highBin = min((fftLength / 2) - 1, max(lowBin, Int(ceil(range.1 / binHz))))
            var sumMag: Double = 0.0
            for b in lowBin...highBin {
                sumMag += sqrt(Double(magnitudes[b]))
            }
            let avg = sumMag / Double(max(1, highBin - lowBin + 1))
            // Boost treble slightly to compensate 1/f music spectral roll-off
            let tilt = 1.0 + Double(bandIdx) * 0.22
            bandEnergies[bandIdx] = avg * tilt
        }

        let frameMax = bandEnergies.max() ?? 0.0
        let now = ProcessInfo.processInfo.systemUptime

        lock.lock()
        defer { lock.unlock() }
        if rms > 0.0002 {
            lastSignalUptime = now
        }
        adaptivePeak = max(0.02, adaptivePeak * 0.992, frameMax)
        for i in 0..<5 {
            let norm = min(1.0, bandEnergies[i] / max(0.02, adaptivePeak))
            let target = max(0.18, min(1.0, 0.16 + pow(norm, 0.72) * 0.84))
            let alpha = target > smoothedBands[i] ? 0.65 : 0.30
            smoothedBands[i] += (target - smoothedBands[i]) * alpha
        }
    }
}
