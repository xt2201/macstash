import Foundation
import CoreAudio
import AudioToolbox
import Accelerate
import os
import MacStashCore

/// Real-time lock-protected storage shared solely between CoreAudio's IOProc callback
/// and the dedicated high-priority DSP worker queue.
private final class TapRingStorage: @unchecked Sendable {
    let capacity: Int
    let samples: UnsafeMutablePointer<Float>
    var writeIndex: Int = 0
    var sampleRate: Double = 48_000.0
    var channelCount: Int = 2
    var isNonInterleaved: Bool = false
    var isFloatPCM: Bool = true
    var active: Bool = false
    var hasSeenCallback: Bool = false

    init(capacity: Int) {
        self.capacity = capacity
        self.samples = UnsafeMutablePointer<Float>.allocate(capacity: capacity)
        self.samples.initialize(repeating: 0.0, count: capacity)
    }

    deinit {
        samples.deinitialize(count: capacity)
        samples.deallocate()
    }

    func resetAudioState(sampleRate: Double, channels: Int, isNonInterleaved: Bool, isFloatPCM: Bool) {
        samples.initialize(repeating: 0.0, count: capacity)
        writeIndex = 0
        self.sampleRate = sampleRate
        self.channelCount = max(1, channels)
        self.isNonInterleaved = isNonInterleaved
        self.isFloatPCM = isFloatPCM
        self.hasSeenCallback = false
    }

    func copyOrderedFrame(into destination: inout [Float]) -> (sampleRate: Double, hasSeenCallback: Bool)? {
        guard active else { return nil }
        let idx = writeIndex
        let tailCount = capacity - idx
        destination.withUnsafeMutableBufferPointer { dst in
            guard let base = dst.baseAddress else { return }
            if tailCount > 0 {
                base.update(from: samples.advanced(by: idx), count: tailCount)
            }
            if idx > 0 {
                base.advanced(by: tailCount).update(from: samples, count: idx)
            }
        }
        return (sampleRate, hasSeenCallback)
    }
}

/// Captures real-time system audio via macOS 14.2+ CoreAudio Process Tap (`CATapDescription`)
/// and computes 7 logarithmic FFT spectrum bands off the real-time IOProc thread (`dspQueue`).
/// Strictly idle-gated: starts only when audio is playing AND a visualizer UI consumer is visible,
/// automatically tracks default output device switches, and tears down cleanly on pause or hide.
final class SystemAudioTapAnalyzer: @unchecked Sendable {
    private let fftLength = 2048
    private let lifecycleQueue = DispatchQueue(label: "com.macstash.audiotap.lifecycle", qos: .userInitiated)
    private let dspQueue = DispatchQueue(label: "com.macstash.audiotap.dsp", qos: .userInteractive)

    private let ringLock: OSAllocatedUnfairLock<TapRingStorage>
    private let stateLock = NSLock()

    private var isRunning = false
    private var tapAttemptedThisSession = false
    private var tapUnavailable = false
    private var startedUptime: TimeInterval = 0
    private var lastSignalUptime: TimeInterval = 0
    private var hasSeenNonZeroAudio = false
    private var spectrumState = AudioSpectrumState()
    private var latestBands: [Double] = AudioSpectrumEngine.zeroBands

    // Lifecycle resources (mutated exclusively on lifecycleQueue)
    private var tapID: AudioObjectID = kAudioObjectUnknown
    private var aggregateDeviceID: AudioObjectID = kAudioObjectUnknown
    private var ioProcID: AudioDeviceIOProcID?
    private var defaultOutputListenerBlock: AudioObjectPropertyListenerBlock?
    private var pendingDeviceRestartWorkItem: DispatchWorkItem?
    private var dspSource: DispatchSourceUserDataAdd?

    // FFT buffers (used exclusively on dspQueue)
    private var fftSetup: FFTSetup?
    private var hannWindow: [Float]
    private var orderedSamples: [Float]
    private var windowedSamples: [Float]
    private var realPart: [Float]
    private var imagPart: [Float]
    private var magnitudes: [Float]

    init() {
        let len = 2048
        self.ringLock = OSAllocatedUnfairLock(initialState: TapRingStorage(capacity: len))
        var window = [Float](repeating: 0.0, count: len)
        vDSP_hann_window(&window, vDSP_Length(len), Int32(vDSP_HANN_NORM))
        self.hannWindow = window
        self.orderedSamples = [Float](repeating: 0.0, count: len)
        self.windowedSamples = [Float](repeating: 0.0, count: len)
        self.realPart = [Float](repeating: 0.0, count: len / 2)
        self.imagPart = [Float](repeating: 0.0, count: len / 2)
        self.magnitudes = [Float](repeating: 0.0, count: len / 2)
    }

    deinit {
        tearDownCoreAudioSync()
    }

    func startIfNeeded() {
        guard #available(macOS 14.2, *) else {
            stateLock.lock()
            tapUnavailable = true
            stateLock.unlock()
            return
        }

        stateLock.lock()
        let shouldStart = !isRunning && !tapAttemptedThisSession
        if shouldStart {
            tapAttemptedThisSession = true
        }
        stateLock.unlock()

        guard shouldStart else { return }

        lifecycleQueue.async { [weak self] in
            self?.startMacOS142Tap()
        }
    }

    func resetSessionAttempt() {
        stateLock.lock()
        tapAttemptedThisSession = false
        stateLock.unlock()
    }

    func snapshot() -> (bands: [Double]?, signalState: AudioTapSignalState) {
        let now = ProcessInfo.processInfo.systemUptime
        let hasCallback = ringLock.withLock { $0.hasSeenCallback }

        stateLock.lock()
        defer { stateLock.unlock() }

        if tapUnavailable {
            return (nil, .unavailable)
        }
        guard isRunning else {
            return (nil, .idle)
        }

        if hasSeenNonZeroAudio && (now - lastSignalUptime) < 0.75 {
            return (latestBands, .capturingLiveAudio)
        }

        if hasCallback && !hasSeenNonZeroAudio && (now - startedUptime) >= 1.6 {
            return (nil, .silentPermissionSuspected)
        }

        return (nil, .awaitingSignal)
    }

    func stop() {
        stateLock.lock()
        isRunning = false
        startedUptime = 0
        lastSignalUptime = 0
        hasSeenNonZeroAudio = false
        spectrumState = AudioSpectrumState()
        latestBands = AudioSpectrumEngine.zeroBands
        stateLock.unlock()

        ringLock.withLock { storage in
            storage.active = false
            storage.hasSeenCallback = false
        }

        lifecycleQueue.async { [weak self] in
            self?.tearDownCoreAudioSync()
        }
    }

    // MARK: - CoreAudio Tap Lifecycle (lifecycleQueue)

    @available(macOS 14.2, *)
    private func startMacOS142Tap() {
        tearDownCoreAudioSync()

        var excludeProcesses: [AudioObjectID] = []
        if let ownObj = ownProcessAudioObjectID() {
            excludeProcesses.append(ownObj)
        }

        let tapDesc = CATapDescription(stereoGlobalTapButExcludeProcesses: excludeProcesses)
        let tapUUID = UUID()
        tapDesc.name = "MacStash Audio Visualizer"
        tapDesc.uuid = tapUUID
        tapDesc.muteBehavior = .unmuted
        tapDesc.isPrivate = true

        var createdTapID: AudioObjectID = kAudioObjectUnknown
        let tapStatus = AudioHardwareCreateProcessTap(tapDesc, &createdTapID)
        guard tapStatus == noErr, createdTapID != kAudioObjectUnknown else {
            AppLogger.audio.debug("CoreAudio ProcessTap unavailable (status \(tapStatus)); using envelope visualizer")
            stateLock.lock()
            tapUnavailable = true
            stateLock.unlock()
            return
        }

        let tapUIDString = readTapUID(tapID: createdTapID) ?? tapUUID.uuidString
        let aggUID = "com.macstash.audiotap.\(UUID().uuidString)"
        let aggDescription: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MacStash Audio Visualizer Tap",
            kAudioAggregateDeviceUIDKey: aggUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapUIDKey: tapUIDString,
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

        let format = readTapStreamFormat(tapID: createdTapID) ?? readDeviceStreamFormat(deviceID: createdAggID)
        let log2n = vDSP_Length(round(log2(Double(fftLength))))
        guard let createdFFT = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            _ = AudioHardwareDestroyAggregateDevice(createdAggID)
            _ = AudioHardwareDestroyProcessTap(createdTapID)
            return
        }

        dspQueue.sync { [weak self] in
            if let oldSetup = self?.fftSetup {
                vDSP_destroy_fftsetup(oldSetup)
            }
            self?.fftSetup = createdFFT
        }

        ringLock.withLock { storage in
            storage.resetAudioState(
                sampleRate: format.sampleRate,
                channels: Int(format.channels),
                isNonInterleaved: format.isNonInterleaved,
                isFloatPCM: format.isFloatPCM
            )
            storage.active = true
        }

        let source = DispatchSource.makeUserDataAddSource(queue: dspQueue)
        source.setEventHandler { [weak self] in
            self?.processFFTFromRing()
        }
        source.resume()
        self.dspSource = source

        var createdIOProcID: AudioDeviceIOProcID?
        let procStatus = AudioDeviceCreateIOProcIDWithBlock(&createdIOProcID, createdAggID, nil) { [weak self, source] _, inInputData, _, _, _ in
            guard let self else { return }
            self.ingestIOProcAudio(inInputData)
            source.add(data: 1)
        }
        guard procStatus == noErr, let validProcID = createdIOProcID else {
            AppLogger.audio.debug("Failed to create tap IOProc (status \(procStatus))")
            self.tapID = createdTapID
            self.aggregateDeviceID = createdAggID
            tearDownCoreAudioSync()
            return
        }

        self.tapID = createdTapID
        self.aggregateDeviceID = createdAggID
        self.ioProcID = validProcID
        installDefaultOutputChangeListener()

        let now = ProcessInfo.processInfo.systemUptime
        stateLock.lock()
        self.startedUptime = now
        self.lastSignalUptime = 0
        self.hasSeenNonZeroAudio = false
        self.tapUnavailable = false
        self.isRunning = true
        stateLock.unlock()

        let startStatus = AudioDeviceStart(createdAggID, validProcID)
        if startStatus != noErr {
            AppLogger.audio.debug("Failed to start aggregate tap device (status \(startStatus))")
            stateLock.lock()
            self.isRunning = false
            stateLock.unlock()
            tearDownCoreAudioSync()
        }
    }

    private func tearDownCoreAudioSync() {
        pendingDeviceRestartWorkItem?.cancel()
        pendingDeviceRestartWorkItem = nil
        removeDefaultOutputChangeListener()

        dspSource?.cancel()
        dspSource = nil

        let localAgg = aggregateDeviceID
        let localIOProc = ioProcID
        let localTap = tapID

        aggregateDeviceID = kAudioObjectUnknown
        ioProcID = nil
        tapID = kAudioObjectUnknown

        ringLock.withLock { storage in
            storage.active = false
            storage.hasSeenCallback = false
        }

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

        dspQueue.sync { [weak self] in
            if let setup = self?.fftSetup {
                vDSP_destroy_fftsetup(setup)
                self?.fftSetup = nil
            }
        }
    }

    // MARK: - CoreAudio Metadata & Device Switch Observation

    @available(macOS 14.2, *)
    private func ownProcessAudioObjectID() -> AudioObjectID? {
        var pid = ProcessInfo.processInfo.processIdentifier
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var processObj: AudioObjectID = kAudioObjectUnknown
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            UInt32(MemoryLayout<pid_t>.size),
            &pid,
            &size,
            &processObj
        )
        guard status == noErr, processObj != kAudioObjectUnknown else { return nil }
        return processObj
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

    @available(macOS 14.2, *)
    private func readTapStreamFormat(tapID: AudioObjectID) -> (sampleRate: Double, channels: UInt32, isNonInterleaved: Bool, isFloatPCM: Bool)? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(tapID, &addr, 0, nil, &size, &asbd)
        guard status == noErr, asbd.mSampleRate > 1000 else {
            return nil
        }
        let nonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        return (asbd.mSampleRate, max(1, asbd.mChannelsPerFrame), nonInterleaved, isFloat)
    }

    private func readDeviceStreamFormat(deviceID: AudioObjectID) -> (sampleRate: Double, channels: UInt32, isNonInterleaved: Bool, isFloatPCM: Bool) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreamFormat,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        let status = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &asbd)
        guard status == noErr, asbd.mSampleRate > 1000 else {
            return (48_000.0, 2, false, true)
        }
        let nonInterleaved = (asbd.mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        return (asbd.mSampleRate, max(1, asbd.mChannelsPerFrame), nonInterleaved, isFloat)
    }

    private func installDefaultOutputChangeListener() {
        removeDefaultOutputChangeListener()
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.scheduleTapRestartForDeviceChange()
        }
        let status = AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            lifecycleQueue,
            block
        )
        if status == noErr {
            defaultOutputListenerBlock = block
        }
    }

    private func removeDefaultOutputChangeListener() {
        guard let block = defaultOutputListenerBlock else { return }
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        _ = AudioObjectRemovePropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &addr,
            lifecycleQueue,
            block
        )
        defaultOutputListenerBlock = nil
    }

    private func scheduleTapRestartForDeviceChange() {
        pendingDeviceRestartWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.stateLock.lock()
            let stillActive = self.isRunning
            self.stateLock.unlock()
            guard stillActive else { return }
            if #available(macOS 14.2, *) {
                self.startMacOS142Tap()
            }
        }
        pendingDeviceRestartWorkItem = item
        lifecycleQueue.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    // MARK: - Real-Time IOProc Audio Ingestion (Lock-Free Allocation)

    private struct UncheckedBufferListBox: @unchecked Sendable {
        // CoreAudio AudioBufferList memory remains valid strictly for the synchronous duration of the IOProc callback.
        let ptr: UnsafePointer<AudioBufferList>
    }

    private func ingestIOProcAudio(_ bufferListPtr: UnsafePointer<AudioBufferList>) {
        let box = UncheckedBufferListBox(ptr: bufferListPtr)
        ringLock.withLock { storage in
            let abl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: box.ptr))
            guard !abl.isEmpty, let firstData = abl[0].mData else { return }

            let byteSize = Int(abl[0].mDataByteSize)
            guard byteSize >= MemoryLayout<Float>.size else { return }
            guard storage.active, storage.isFloatPCM else { return }
            storage.hasSeenCallback = true

            let planarDetected = storage.isNonInterleaved || (abl.count >= 2 && abl[0].mNumberChannels == 1)
            let capacity = storage.capacity
            var wIdx = storage.writeIndex

            if planarDetected {
                let frames = byteSize / MemoryLayout<Float>.size
                let ch0 = firstData.assumingMemoryBound(to: Float.self)
                if abl.count > 1, let ch1Data = abl[1].mData {
                    let ch1 = ch1Data.assumingMemoryBound(to: Float.self)
                    for i in 0..<frames {
                        storage.samples[wIdx] = 0.5 * (ch0[i] + ch1[i])
                        wIdx += 1
                        if wIdx >= capacity { wIdx = 0 }
                    }
                } else {
                    for i in 0..<frames {
                        storage.samples[wIdx] = ch0[i]
                        wIdx += 1
                        if wIdx >= capacity { wIdx = 0 }
                    }
                }
            } else {
                let liveChannels = max(1, Int(abl[0].mNumberChannels) > 0 ? Int(abl[0].mNumberChannels) : storage.channelCount)
                let totalFloats = byteSize / MemoryLayout<Float>.size
                let frames = totalFloats / liveChannels
                let ptr = firstData.assumingMemoryBound(to: Float.self)
                for i in 0..<frames {
                    let sample: Float
                    if liveChannels >= 2 {
                        let base = i * liveChannels
                        sample = 0.5 * (ptr[base] + ptr[base + 1])
                    } else {
                        sample = ptr[i]
                    }
                    storage.samples[wIdx] = sample
                    wIdx += 1
                    if wIdx >= capacity { wIdx = 0 }
                }
            }

            storage.writeIndex = wIdx
        }
    }

    // MARK: - Off-Audio-Thread vDSP FFT & Perceptual Band Mapping (dspQueue)

    private func processFFTFromRing() {
        guard let setup = fftSetup else { return }
        guard let frameMeta = ringLock.withLock({ $0.copyOrderedFrame(into: &orderedSamples) }) else {
            return
        }

        var rmsSq: Float = 0.0
        vDSP_measqv(orderedSamples, 1, &rmsSq, vDSP_Length(fftLength))
        let rms = sqrt(rmsSq)

        vDSP_vmul(orderedSamples, 1, hannWindow, 1, &windowedSamples, 1, vDSP_Length(fftLength))

        let halfN = fftLength / 2
        let log2n = vDSP_Length(round(log2(Double(fftLength))))
        realPart.withUnsafeMutableBufferPointer { realBuf in
            imagPart.withUnsafeMutableBufferPointer { imagBuf in
                guard let rBase = realBuf.baseAddress, let iBase = imagBuf.baseAddress else { return }
                var split = DSPSplitComplex(realp: rBase, imagp: iBase)
                windowedSamples.withUnsafeBufferPointer { winBuf in
                    winBuf.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(kFFTDirection_Forward))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        let now = ProcessInfo.processInfo.systemUptime
        stateLock.lock()
        defer { stateLock.unlock() }
        guard isRunning else { return }

        if rms > 0.00001 {
            hasSeenNonZeroAudio = true
            lastSignalUptime = now
        }

        latestBands = AudioSpectrumEngine.processFFTMagnitudesSquared(
            magnitudes,
            sampleRate: frameMeta.sampleRate,
            fftLength: fftLength,
            state: &spectrumState
        )
    }
}
