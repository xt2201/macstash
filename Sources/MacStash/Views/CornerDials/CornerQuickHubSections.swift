import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

// MARK: - Audio & Bluetooth Section

struct CornerAudioHubSection: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject var audio: AudioManager
    @ObservedObject var bluetooth: BluetoothManager
    @ObservedObject var nowPlaying: NowPlayingManager
    @State private var showVirtualDevices: Bool = false

    private var primaryOutputDevices: [AudioDeviceItem] {
        audio.outputDevices.filter { $0.category != .virtual || $0.isDefault }
    }

    private var virtualOutputDevices: [AudioDeviceItem] {
        audio.outputDevices.filter { $0.category == .virtual && !$0.isDefault }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. System Volume Slider
            HStack(spacing: 8) {
                Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(audio.isMuted ? .red : .blue)
                    .frame(width: 15)

                TactileHardwareSlider(
                    value: Binding(
                        get: { Double(audio.isMuted ? 0 : audio.volume) },
                        set: { audio.setVolume(Float($0)) }
                    ),
                    gradientColors: audio.isMuted ? DSColor.defaultMutedGradient : DSColor.volumeGradient,
                    isDimmed: audio.isMuted,
                    accessibilityLabel: appState.localized("palette.volume")
                )

                Text(audio.isMuted ? "0%" : "\(Int(round(audio.volume * 100)))%")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(audio.isMuted ? .red : .primary)
                    .frame(width: 34, alignment: .trailing)
            }

            // 2. Bluetooth Toggle Tile
            bluetoothRow

            if let note = bluetooth.statusNote, !note.isEmpty {
                HStack(spacing: 6) {
                    Text(note)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundColor(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Button(appState.localized("hub.audio.openSettings")) {
                        bluetooth.openSystemSettings()
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .buttonStyle(.plain)
                    .foregroundColor(.accentColor)
                }
            }

            // 3. Paired Bluetooth Quick Connect Chips (when Bluetooth is on)
            if bluetooth.isPoweredOn && !bluetooth.pairedAudioDevices.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(bluetooth.pairedAudioDevices) { bt in
                            pairedBluetoothChip(bt)
                        }
                    }
                }
            }

            // 4. Output Device Picker (Real devices first, virtual drivers collapsed cleanly)
            if !audio.outputDevices.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(appState.localized("hub.audio.outputSources"))
                            .font(.system(size: 9.5, weight: .bold))
                            .tracking(0.5)
                            .foregroundColor(.secondary)
                        Spacer()
                        if !virtualOutputDevices.isEmpty {
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    showVirtualDevices.toggle()
                                }
                                CornerQuickHubController.shared.refreshLayout()
                            }) {
                                HStack(spacing: 3) {
                                    Text("\(appState.localized("hub.audio.virtual")) (\(virtualOutputDevices.count))")
                                    Image(systemName: showVirtualDevices ? "chevron.up" : "chevron.down")
                                }
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                        }
                        Button(action: {
                            audio.refreshOutputDevices()
                            bluetooth.refreshState(includePairedDevices: true)
                        }) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    let visibleList = showVirtualDevices ? (primaryOutputDevices + virtualOutputDevices) : primaryOutputDevices
                    ScrollView(.vertical, showsIndicators: visibleList.count > 4) {
                        VStack(spacing: 3) {
                            ForEach(visibleList) { dev in
                                outputDeviceRow(dev)
                            }
                        }
                    }
                    .frame(maxHeight: min(CGFloat(visibleList.count) * 34.0, 140.0))
                }
            }

            // 4. Compact Now Playing Mini Strip
            if nowPlaying.hasMedia {
                Rectangle()
                    .fill(DSBorder.subtle(for: colorScheme))
                    .frame(height: 0.5)
                nowPlayingStrip
            }
        }
        .onChange(of: bluetooth.pairedAudioDevices) { _, _ in
            CornerQuickHubController.shared.refreshLayout()
        }
        .onChange(of: audio.outputDevices) { _, _ in
            CornerQuickHubController.shared.refreshLayout()
        }
    }

    private var bluetoothRow: some View {
        let isOn = bluetooth.isPoweredOn
        let subtitle: String = {
            if !isOn { return appState.localized("hub.audio.bluetoothOff") }
            if let first = bluetooth.connectedAudioDevices.first {
                return bluetooth.connectedAudioDevices.count > 1
                    ? "\(first.name) +\(bluetooth.connectedAudioDevices.count - 1)"
                    : first.name
            }
            return appState.localized("hub.audio.bluetoothOn")
        }()

        return HStack(spacing: 9) {
            Button(action: {
                bluetooth.togglePower()
                appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            }) {
                ZStack {
                    Circle()
                        .fill(isOn ? Color.blue : Color.primary.opacity(0.11))
                        .frame(width: 28, height: 28)
                    if bluetooth.isToggling {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(isOn ? .white : .primary)
                    } else {
                        Image(systemName: "dot.radiowaves.left.and.right")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(isOn ? .white : .secondary)
                    }
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(appState.localized("hub.audio.bluetooth"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.primary)
                Text(subtitle)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(isOn ? .blue : .secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Button(action: { bluetooth.openSystemSettings() }) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help(appState.localized("hub.audio.openSettings"))

            Toggle("", isOn: Binding(
                get: { bluetooth.isPoweredOn },
                set: {
                    bluetooth.setPower($0)
                    appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.mini)
            .tint(.blue)
            .disabled(bluetooth.isToggling)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isOn ? Color.blue.opacity(colorScheme == .dark ? 0.14 : 0.08) : DSSurface.pillChipFill(for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isOn ? Color.blue.opacity(0.28) : DSBorder.subtle(for: colorScheme), lineWidth: 0.7)
        )
    }

    private func pairedBluetoothChip(_ dev: BluetoothAudioDeviceInfo) -> some View {
        let isBusy = bluetooth.busyDeviceAddress == dev.id
        return Button(action: {
            bluetooth.toggleDeviceConnection(address: dev.id)
            appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        }) {
            HStack(spacing: 5) {
                if isBusy {
                    ProgressView().controlSize(.mini).scaleEffect(0.65)
                } else {
                    Circle()
                        .fill(dev.isConnected ? Color.green : Color.secondary.opacity(0.45))
                        .frame(width: 6, height: 6)
                }
                Text(dev.name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(dev.isConnected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(dev.isConnected ? Color.blue.opacity(colorScheme == .dark ? 0.16 : 0.10) : DSSurface.pillChipFill(for: colorScheme))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(dev.isConnected ? Color.blue.opacity(0.32) : DSBorder.subtle(for: colorScheme), lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
    }

    private func outputDeviceRow(_ dev: AudioDeviceItem) -> some View {
        Button(action: {
            audio.selectOutputDevice(id: dev.id)
            appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        }) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(dev.isDefault ? Color.blue.opacity(0.22) : Color.primary.opacity(0.07))
                        .frame(width: 22, height: 22)
                    Image(systemName: dev.systemImageName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(dev.isDefault ? .blue : .secondary)
                }

                Text(dev.name)
                    .font(.system(size: 11, weight: dev.isDefault ? .semibold : .medium))
                    .foregroundColor(dev.isDefault ? .primary : .primary.opacity(0.82))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if dev.isDefault {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(dev.isDefault ? Color.blue.opacity(colorScheme == .dark ? 0.15 : 0.10) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var nowPlayingStrip: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(nowPlaying.artworkTint.opacity(0.22))
                .frame(width: 24, height: 24)
                .overlay(
                    Image(systemName: "music.note")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(nowPlaying.artworkTint)
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(nowPlaying.title.isEmpty ? appState.localized("corners.action.mediaPlayback") : nowPlaying.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                if !nowPlaying.artist.isEmpty {
                    Text(nowPlaying.artist)
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 4) {
                miniMediaButton("gobackward.10") { nowPlaying.skipBackward(seconds: 10) }
                miniMediaButton(nowPlaying.isPlaying ? "pause.fill" : "play.fill", prominent: true) {
                    nowPlaying.togglePlayPause()
                }
                miniMediaButton("goforward.10") { nowPlaying.skipForward(seconds: 10) }
            }
        }
    }

    private func miniMediaButton(_ icon: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: prominent ? 9.5 : 9, weight: .bold))
                .foregroundColor(prominent ? nowPlaying.artworkTint : .secondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(prominent ? nowPlaying.artworkTint.opacity(0.18) : Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Display & Blackout Section

struct CornerDisplayHubSection: View {
    @ObservedObject var appState: AppState
    let displayID: CGDirectDisplayID

    private let presets: [Double] = [0.25, 0.5, 0.75, 1.0]

    var body: some View {
        let displays = appState.connectedDisplays()
        let isBlackout = appState.isBlackoutActive(displayID: displayID)

        VStack(alignment: .leading, spacing: 10) {
            ForEach(displays, id: \.uuid) { disp in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: disp.isBuiltIn ? "laptopcomputer" : "display")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.orange)
                        Text(disp.name)
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                        Spacer()
                        Text(appState.isBlackoutActive(displayID: disp.id)
                             ? appState.localized("hub.display.off")
                             : "\(Int(round(appState.getValue(for: .brightness, displayID: disp.id) * 100)))%")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(appState.isBlackoutActive(displayID: disp.id) ? .indigo : .secondary)
                    }
                    TactileHardwareSlider(
                        value: Binding(
                            get: { appState.getValue(for: .brightness, displayID: disp.id) },
                            set: { appState.setValue(for: .brightness, value: $0, displayID: disp.id) }
                        ),
                        gradientColors: DSColor.brightnessGradient,
                        accessibilityLabel: disp.name
                    )
                }
            }

            HStack(spacing: 5) {
                ForEach(presets, id: \.self) { level in
                    Button {
                        appState.setValue(for: .brightness, value: level, displayID: displayID)
                    } label: {
                        Text("\(Int(level * 100))%")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 7) {
                Button {
                    appState.toggleBlackout(for: displayID)
                } label: {
                    Label(
                        isBlackout ? appState.localized("hub.display.restore") : appState.localized("hub.display.blackout"),
                        systemImage: isBlackout ? "sun.max.fill" : "moon.fill"
                    )
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(isBlackout ? .white : .indigo)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isBlackout ? Color.indigo : Color.indigo.opacity(0.14))
                    )
                }
                .buttonStyle(.plain)

                Button {
                    appState.sleepDisplays()
                } label: {
                    Label(appState.localized("hub.display.sleep"), systemImage: "moon.zzz.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity, minHeight: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Timer Section

struct CornerTimerHubSection: View {
    @ObservedObject var appState: AppState
    private let durations: [Int] = [15, 25, 45, 60]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                modeButton(.focus, title: appState.localized("hub.timer.focus"), tint: .purple)
                modeButton(.shortBreak, title: appState.localized("hub.timer.shortBreak"), tint: .green)
                modeButton(.longBreak, title: appState.localized("hub.timer.longBreak"), tint: .teal)
            }

            HStack(spacing: 5) {
                ForEach(durations, id: \.self) { mins in
                    Button {
                        appState.setValue(for: .timer, value: Double(mins) / 60.0)
                    } label: {
                        Text("\(mins)m")
                            .font(.system(size: 10.5, weight: .semibold))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 25)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .disabled(appState.isPomodoroRunning)
                }
            }

            HStack(spacing: 7) {
                Button {
                    appState.togglePomodoro()
                } label: {
                    Label(
                        appState.isPomodoroRunning ? appState.localized("corners.media.pause") : appState.localized("corners.media.play"),
                        systemImage: appState.isPomodoroRunning ? "pause.fill" : "play.fill"
                    )
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(appState.pomodoroMode == .focus ? Color.purple : Color.green))
                }
                .buttonStyle(.plain)

                Button { appState.resetPomodoro() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 32, height: 28)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)

                Button { appState.skipPomodoroMode() } label: {
                    Image(systemName: "forward.fill")
                        .frame(width: 32, height: 28)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func modeButton(_ mode: PomodoroMode, title: String, tint: Color) -> some View {
        let selected = appState.pomodoroMode == mode
        return Button {
            appState.setPomodoroMode(mode)
        } label: {
            Text(title)
                .font(.system(size: 10, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? tint : .secondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 24)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? tint.opacity(0.16) : Color.primary.opacity(0.05))
                )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Keep Awake Section

struct CornerKeepAwakeHubSection: View {
    @ObservedObject var appState: AppState
    @ObservedObject var keepAwake: KeepAwakeManager
    private let presets: [(String, Int)] = [("15m", 15), ("30m", 30), ("1h", 60), ("2h", 120), ("5h", 300), ("∞", -1)]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 4) {
                ForEach(presets, id: \.1) { label, mins in
                    let isSelected = keepAwake.isActive && keepAwake.durationMinutes == mins
                    Button {
                        keepAwake.activate(minutes: mins)
                        appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
                    } label: {
                        Text(label)
                            .font(.system(size: 10, weight: isSelected ? .bold : .semibold))
                            .monospacedDigit()
                            .foregroundColor(isSelected ? .white : .primary)
                            .frame(maxWidth: .infinity, minHeight: 26)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isSelected ? Color.orange : Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                sleepModePill(title: appState.localized("keepAwake.modeDisplayShort"), icon: "sun.max.fill", mode: .displayAndSystem)
                sleepModePill(title: appState.localized("keepAwake.modeSystemShort"), icon: "moon.zzz.fill", mode: .systemOnly)
            }

            if keepAwake.isActive {
                Button {
                    keepAwake.deactivate()
                } label: {
                    Label(appState.localized("general.turnOffKeepAwake"), systemImage: "power")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.red)
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.red.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func sleepModePill(title: String, icon: String, mode: KeepAwakeSleepMode) -> some View {
        let selected = keepAwake.sleepMode == mode
        return Button {
            keepAwake.sleepMode = mode
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(selected ? .orange : .secondary)
            .frame(maxWidth: .infinity, minHeight: 26)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? Color.orange.opacity(0.15) : Color.primary.opacity(0.05)))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Keyboard Backlight Section

struct CornerKeyboardHubSection: View {
    @ObservedObject var appState: AppState
    @ObservedObject var keyboard: KeyboardBrightnessManager
    private let presets: [Double] = [0.0, 0.25, 0.5, 0.75, 1.0]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.teal)
                TactileHardwareSlider(
                    value: Binding(
                        get: { Double(keyboard.brightness) },
                        set: { appState.setValue(for: .keyboardBrightness, value: $0) }
                    ),
                    gradientColors: DSColor.keyboardGradient,
                    accessibilityLabel: appState.localized("corners.action.backlight")
                )
                Text("\(Int(round(keyboard.brightness * 100)))%")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }

            HStack(spacing: 5) {
                ForEach(presets, id: \.self) { level in
                    Button {
                        appState.setValue(for: .keyboardBrightness, value: level)
                    } label: {
                        Text("\(Int(level * 100))%")
                            .font(.system(size: 10, weight: .semibold))
                            .monospacedDigit()
                            .frame(maxWidth: .infinity, minHeight: 25)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
