import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Floating Liquid Glass 2.0 Quick Hub anchored beside an active corner dial.
/// Gives immediate deep controls (Bluetooth toggle, CoreAudio output selector, Now Playing mini controls,
/// per-display brightness + blackout + sleep display, Pomodoro presets, Keep Awake timers, keyboard presets).
public struct CornerQuickHubView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject private var audio = AudioManager.shared
    @ObservedObject private var bluetooth = BluetoothManager.shared
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    @ObservedObject private var keyboard = KeyboardBrightnessManager.shared

    public let hubKind: CornerQuickHubKind
    public let displayID: CGDirectDisplayID
    public let onClose: () -> Void

    public init(
        appState: AppState,
        hubKind: CornerQuickHubKind,
        displayID: CGDirectDisplayID,
        onClose: @escaping () -> Void
    ) {
        self.appState = appState
        self.hubKind = hubKind
        self.displayID = displayID
        self.onClose = onClose
    }

    private var accentColor: Color {
        switch hubKind {
        case .audio:
            if audio.isMuted { return .red }
            return DSColor.volumeGradient.first ?? .blue
        case .display:
            return appState.isBlackoutActive(displayID: displayID)
                ? .indigo
                : (DSColor.brightnessGradient.first ?? .orange)
        case .timer:
            return appState.pomodoroMode == .focus ? .purple : .green
        case .keepAwake:
            return .orange
        case .keyboard:
            return DSColor.keyboardGradient.first ?? .teal
        }
    }

    private var headerIcon: String {
        switch hubKind {
        case .audio:
            if audio.isMuted { return "speaker.slash.fill" }
            return audio.volume > 0.5 ? "speaker.wave.2.fill" : "speaker.wave.1.fill"
        case .display:
            return appState.isBlackoutActive(displayID: displayID) ? "moon.fill" : "sun.max.fill"
        case .timer:
            return appState.pomodoroMode == .focus ? "brain.head.profile" : "cup.and.saucer.fill"
        case .keepAwake:
            return "cup.and.saucer.fill"
        case .keyboard:
            return "keyboard.fill"
        }
    }

    private var headerTitle: String {
        switch hubKind {
        case .audio: return appState.localized("hub.audio.title")
        case .display: return appState.localized("hub.display.title")
        case .timer: return appState.localized("hub.timer.title")
        case .keepAwake: return appState.localized("hub.keepAwake.title")
        case .keyboard: return appState.localized("hub.keyboard.title")
        }
    }

    private var headerSubtitle: String {
        switch hubKind {
        case .audio:
            return audio.isMuted ? appState.localized("dial.mute") : audio.deviceName
        case .display:
            let pct = Int(round(appState.getValue(for: .brightness, displayID: displayID) * 100))
            return appState.isBlackoutActive(displayID: displayID)
                ? appState.localized("hub.display.blackoutActive")
                : "\(pct)%"
        case .timer:
            return appState.formattedTimerTime
        case .keepAwake:
            return keepAwake.isActive ? keepAwake.formattedRemaining : appState.localized("keepAwake.statusOff")
        case .keyboard:
            let pct = Int(round(keyboard.brightness * 100))
            return "\(pct)%"
        }
    }

    public var body: some View {
        let isDark = colorScheme == .dark
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency

        VStack(alignment: .leading, spacing: 11) {
            headerBar

            Rectangle()
                .fill(DSBorder.subtle(for: colorScheme))
                .frame(height: 0.6)

            contentSection
        }
        .padding(13)
        .frame(width: 282)
        .background(
            ZStack {
                if reduceTransparency {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(isDark ? Color(white: 0.14) : Color(white: 0.94))
                } else {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(isDark ? Color.black.opacity(0.30) : Color.white.opacity(0.56))
                }

                // Subtle caustic tint bloom anchored at top-left
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [accentColor.opacity(isDark ? 0.22 : 0.12), Color.clear],
                            center: .topLeading,
                            startRadius: 8,
                            endRadius: 210
                        )
                    )
            }
        )
        .overlay(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(isDark ? 0.42 : 0.85), location: 0.0),
                                .init(color: Color.primary.opacity(0.10), location: 0.48),
                                .init(color: accentColor.opacity(0.28), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.9
                    )

                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: DSBorder.specularTop(for: colorScheme), location: 0.0),
                                .init(color: Color.clear, location: 0.22)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            }
        )
        .shadow(color: Color.black.opacity(isDark ? 0.42 : 0.16), radius: 18, x: 0, y: 10)
        .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.08), radius: 4, x: 0, y: 2)
        .macStashTheme(appState.resolvedColorScheme)
        .onAppear {
            if hubKind == .audio {
                audio.refreshDefaultDevice()
                audio.refreshOutputDevices()
                bluetooth.refreshState(includePairedDevices: false)
                nowPlaying.syncNow(force: true)
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 9) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.18))
                    .frame(width: 28, height: 28)
                Image(systemName: headerIcon)
                    .font(.system(size: 12.5, weight: .bold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundColor(accentColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(headerTitle)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                Text(headerSubtitle)
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if hubKind == .audio {
                Button(action: {
                    audio.toggleMute()
                    appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                }) {
                    Image(systemName: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(audio.isMuted ? .white : .primary.opacity(0.85))
                        .frame(width: 26, height: 24)
                        .background(
                            Capsule(style: .continuous)
                                .fill(audio.isMuted ? Color.red : Color.primary.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help(audio.isMuted ? appState.localized("menubar.unmute") : appState.localized("menubar.mute"))
            }

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help(appState.localized("hub.close"))
        }
    }

    // MARK: - Section Router

    @ViewBuilder
    private var contentSection: some View {
        switch hubKind {
        case .audio:
            CornerAudioHubSection(
                appState: appState,
                audio: audio,
                bluetooth: bluetooth,
                nowPlaying: nowPlaying
            )
        case .display:
            CornerDisplayHubSection(
                appState: appState,
                displayID: displayID
            )
        case .timer:
            CornerTimerHubSection(appState: appState)
        case .keepAwake:
            CornerKeepAwakeHubSection(appState: appState, keepAwake: keepAwake)
        case .keyboard:
            CornerKeyboardHubSection(appState: appState, keyboard: keyboard)
        }
    }
}
