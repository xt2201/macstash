import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct MenuBarHardwareCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject private var audio = AudioManager.shared
    @ObservedObject private var keyboard = KeyboardBrightnessManager.shared

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let displays = appState.connectedDisplays()

        VStack(spacing: 9) {
            // Audio Volume & Output Routing
            VStack(spacing: 4) {
                VolumeSliderRow(
                    audio: audio,
                    localizedMute: appState.localized("menubar.mute"),
                    localizedUnmute: appState.localized("menubar.unmute")
                )

                if !audio.outputDevices.isEmpty {
                    HStack(spacing: 0) {
                        Menu {
                            ForEach(audio.outputDevices) { dev in
                                Button(action: {
                                    audio.selectOutputDevice(id: dev.id)
                                }) {
                                    HStack {
                                        Text(dev.name)
                                        if dev.isDefault {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: audio.deviceName.localizedCaseInsensitiveContains("airpods") ? "airpodspro" : "hifispeaker.fill")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.blue)
                                Text(audio.deviceName)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.system(size: 8.5))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(DSSurface.pillChipFill(for: colorScheme))
                            )
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(DSBorder.subtle(for: colorScheme), lineWidth: 0.6)
                            )
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()

                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 24)
                }
            }

            Rectangle()
                .fill(DSBorder.subtle(for: colorScheme))
                .frame(height: 0.5)

            // Display Brightness (single or scrollable multi-monitor list)
            if displays.count <= 1 {
                HStack(spacing: 8) {
                    Button(action: {
                        let current = appState.getValue(for: .brightness)
                        let next: Double = current < 0.45 ? 0.65 : (current < 0.85 ? 1.0 : 0.25)
                        appState.setValue(for: .brightness, value: next)
                    }) {
                        Image(systemName: "sun.max.fill")
                            .foregroundColor(.orange)
                            .frame(width: 16)
                    }
                    .buttonStyle(.plain)
                    .help(appState.localized("displays.presets"))

                    TactileHardwareSlider(
                        value: Binding(
                            get: { appState.getValue(for: .brightness) },
                            set: { appState.setValue(for: .brightness, value: $0) }
                        ),
                        gradientColors: DSColor.brightnessGradient,
                        accessibilityLabel: appState.localized("palette.brightness")
                    )

                    Text("\(Int(round(appState.getValue(for: .brightness) * 100)))%")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary.opacity(0.85))
                        .frame(width: 34, alignment: .trailing)
                }
            } else {
                ScrollView(.vertical, showsIndicators: displays.count > 3) {
                    VStack(spacing: 7) {
                        ForEach(displays, id: \.uuid) { disp in
                            HStack(spacing: 8) {
                                Button(action: {
                                    let current = appState.getValue(for: .brightness, displayID: disp.id)
                                    let next: Double = current < 0.45 ? 0.65 : (current < 0.85 ? 1.0 : 0.25)
                                    appState.setValue(for: .brightness, value: next, displayID: disp.id)
                                }) {
                                    Image(systemName: disp.isBuiltIn ? "laptopcomputer" : "display")
                                        .foregroundColor(.orange)
                                        .frame(width: 16)
                                }
                                .buttonStyle(.plain)
                                .help(appState.localized("displays.presets"))

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(disp.name)
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)

                                    TactileHardwareSlider(
                                        value: Binding(
                                            get: { appState.getValue(for: .brightness, displayID: disp.id) },
                                            set: { appState.setValue(for: .brightness, value: $0, displayID: disp.id) }
                                        ),
                                        gradientColors: DSColor.brightnessGradient,
                                        accessibilityLabel: disp.name
                                    )
                                }

                                Text("\(Int(round(appState.getValue(for: .brightness, displayID: disp.id) * 100)))%")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .frame(width: 34, alignment: .trailing)
                            }
                        }
                    }
                }
                .frame(height: min(CGFloat(displays.count) * 44.0, 148.0))
            }

            // Keyboard Backlight
            if keyboard.isSupported {
                Rectangle()
                    .fill(DSBorder.subtle(for: colorScheme))
                    .frame(height: 0.5)
                KeyboardBrightnessSliderRow(keyboard: keyboard)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(DSSurface.cardElevatedFill(for: colorScheme))
        )
        .overlay(
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(DSBorder.hairline(for: colorScheme), lineWidth: 0.75)

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: DSBorder.specularTop(for: colorScheme), location: 0.0),
                                .init(color: Color.clear, location: 0.24)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            }
        )
    }
}

private struct VolumeSliderRow: View {
    @ObservedObject var audio: AudioManager
    var localizedMute: String
    var localizedUnmute: String

    var body: some View {
        HStack(spacing: 8) {
            Button(action: {
                audio.toggleMute()
            }) {
                Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .foregroundColor(audio.isMuted ? .red : .blue)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)
            .help(audio.isMuted ? localizedUnmute : localizedMute)

            TactileHardwareSlider(
                value: Binding(
                    get: { Double(audio.volume) },
                    set: { audio.setVolume(Float($0)) }
                ),
                gradientColors: audio.isMuted ? DSColor.defaultMutedGradient : DSColor.volumeGradient,
                isDimmed: audio.isMuted,
                accessibilityLabel: LocalizationService.shared.localized("palette.volume")
            )

            Text(audio.isMuted ? "0%" : "\(Int(round(audio.volume * 100)))%")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(audio.isMuted ? .red : .primary.opacity(0.85))
                .frame(width: 34, alignment: .trailing)
        }
    }
}

private struct KeyboardBrightnessSliderRow: View {
    @ObservedObject var keyboard: KeyboardBrightnessManager

    var body: some View {
        HStack(spacing: 8) {
            Button(action: {
                keyboard.setBrightness(KeyboardBrightnessPolicy.toggle(current: keyboard.brightness))
            }) {
                Image(systemName: "keyboard.fill")
                    .foregroundColor(.teal)
                    .frame(width: 16)
            }
            .buttonStyle(.plain)

            TactileHardwareSlider(
                value: Binding(
                    get: { Double(keyboard.brightness) },
                    set: { keyboard.setBrightness(Float($0)) }
                ),
                gradientColors: DSColor.keyboardGradient,
                accessibilityLabel: LocalizationService.shared.localized("corners.action.backlight")
            )

            Text("\(Int(round(keyboard.brightness * 100)))%")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(.primary.opacity(0.85))
                .frame(width: 34, alignment: .trailing)
        }
    }
}
