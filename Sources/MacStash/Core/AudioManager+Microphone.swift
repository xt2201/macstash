import Foundation
import CoreAudio
import AudioToolbox
import MacStashCore

private final class MicGainState: @unchecked Sendable {
    static let shared = MicGainState()
    private let lock = NSLock()
    private var lastUnmutedGain: Float32 = 0.85

    func read() -> Float32 {
        lock.lock()
        defer { lock.unlock() }
        return lastUnmutedGain
    }

    func update(_ value: Float32) {
        guard value > 0.02 else { return }
        lock.lock()
        lastUnmutedGain = max(0.05, min(1.0, value))
        lock.unlock()
    }
}

extension AudioManager {
    private static func queryDefaultInputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout.size(ofValue: deviceID))
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        if status != noErr {
            AppLogger.audio.debug("Failed to query default input device: \(status)")
            return 0
        }
        return deviceID
    }

    private static func queryInputGain(deviceID: AudioDeviceID) -> Float32? {
        var vol: Float32 = 0.0
        var volSize = UInt32(MemoryLayout.size(ofValue: vol))
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol) == noErr {
            return vol
        }
        return nil
    }

    /// Queries whether the current default microphone input device is muted.
    public func isMicrophoneMuted() -> Bool {
        let deviceID = Self.queryDefaultInputDeviceID()
        guard deviceID != 0 else { return false }

        var muteVal: UInt32 = 0
        var muteSize = UInt32(MemoryLayout.size(ofValue: muteVal))
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        let muteStatus = AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muteVal)
        if muteStatus == noErr {
            return muteVal == 1
        }

        if let vol = Self.queryInputGain(deviceID: deviceID) {
            return vol <= 0.001
        }
        return false
    }

    /// Toggles mute on the default input device asynchronously on `hardwareQueue` so `@MainActor` never stalls.
    /// Returns the optimistic resulting muted state.
    @discardableResult
    public func toggleMicrophoneMute() -> Bool {
        let deviceID = Self.queryDefaultInputDeviceID()
        guard deviceID != 0 else { return false }

        let targetMuted = !isMicrophoneMuted()
        if targetMuted, let currentGain = Self.queryInputGain(deviceID: deviceID) {
            MicGainState.shared.update(currentGain)
        }
        let restoreGain = MicGainState.shared.read()

        hardwareQueue.async {
            var muteVal: UInt32 = targetMuted ? 1 : 0
            let muteSize = UInt32(MemoryLayout.size(ofValue: muteVal))
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            let muteStatus = AudioObjectSetPropertyData(deviceID, &muteAddr, 0, nil, muteSize, &muteVal)
            if muteStatus == noErr {
                AppLogger.audio.info("Microphone mute toggled via kAudioDevicePropertyMute -> \(targetMuted)")
                return
            }

            var vol: Float32 = targetMuted ? 0.0 : restoreGain
            let volSize = UInt32(MemoryLayout.size(ofValue: vol))
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            let volStatus = AudioObjectSetPropertyData(deviceID, &volAddr, 0, nil, volSize, &vol)
            if volStatus == noErr {
                AppLogger.audio.info("Microphone mute fallback via input gain -> \(vol)")
                return
            }

            AppLogger.audio.warning("Failed to toggle microphone mute (muteStatus=\(muteStatus), volStatus=\(volStatus))")
        }

        return targetMuted
    }
}
