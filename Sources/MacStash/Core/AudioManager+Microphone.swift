import Foundation
import CoreAudio
import AudioToolbox
import MacStashCore

extension AudioManager {
    private static let fallbackUnmutedInputGain: Float32 = 0.85

    private func defaultInputDeviceID() -> AudioDeviceID {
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

    /// Queries whether the current default microphone input device is muted.
    public func isMicrophoneMuted() -> Bool {
        let deviceID = defaultInputDeviceID()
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

        var vol: Float32 = Self.fallbackUnmutedInputGain
        var volSize = UInt32(MemoryLayout.size(ofValue: vol))
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol) == noErr {
            return vol <= 0.001
        }
        return false
    }

    /// Toggles mute on the default input device (falls back to scalar input gain when mute is unsupported).
    /// Returns the resulting muted state.
    @discardableResult
    public func toggleMicrophoneMute() -> Bool {
        let deviceID = defaultInputDeviceID()
        guard deviceID != 0 else { return false }

        let targetMuted = !isMicrophoneMuted()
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
            return targetMuted
        }

        var vol: Float32 = targetMuted ? 0.0 : Self.fallbackUnmutedInputGain
        let volSize = UInt32(MemoryLayout.size(ofValue: vol))
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        let volStatus = AudioObjectSetPropertyData(deviceID, &volAddr, 0, nil, volSize, &vol)
        if volStatus == noErr {
            AppLogger.audio.info("Microphone mute fallback via input gain -> \(vol)")
            return targetMuted
        }

        AppLogger.audio.warning("Failed to toggle microphone mute (muteStatus=\(muteStatus), volStatus=\(volStatus))")
        return !targetMuted
    }
}
