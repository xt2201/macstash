import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct DialSatelliteCluster: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var audio = AudioManager.shared
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    public let action: ControlAction
    public let corner: CornerPosition
    public let geometry: RadialDialGeometry
    public let satelliteRadius: CGFloat
    public let satSize: CGFloat
    public let displayID: CGDirectDisplayID

    @State private var hoveredKey: String? = nil

    public init(
        appState: AppState,
        action: ControlAction,
        corner: CornerPosition = .bottomLeft,
        geometry: RadialDialGeometry,
        satelliteRadius: CGFloat,
        satSize: CGFloat,
        displayID: CGDirectDisplayID = 0
    ) {
        self.appState = appState
        self.action = action
        self.corner = corner
        self.geometry = geometry
        self.satelliteRadius = satelliteRadius
        self.satSize = satSize
        self.displayID = displayID
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    public var body: some View {
        Group {
            if action == .timer {
                timerSatellites
            } else if action == .volume && appState.nowPlaying.hasMedia {
                volumeMediaSatellites
            } else if action == .volume {
                volumeQuickSatellites
            } else if action == .brightness {
                brightnessSatellites
            } else if action == .keyboardBrightness {
                keyboardSatellites
            } else if action == .mediaPlayback {
                mediaPlaybackSatellites
            } else if action == .keepAwake {
                keepAwakeSatellites
            }
        }
    }

    // MARK: - Timer Satellites

    private var timerSatellites: some View {
        Group {
            satelliteButton(
                key: "timer_reset",
                icon: "arrow.counterclockwise",
                iconSize: 9,
                tint: .purple,
                label: appState.localized("menubar.reset"),
                normalizedAngle: 0.14
            ) {
                appState.resetPomodoro()
            }

            satelliteButton(
                key: "timer_skip",
                icon: "forward.fill",
                iconSize: 8,
                tint: appState.pomodoroMode == .focus ? .purple : .green,
                label: appState.localized("menubar.skip"),
                normalizedAngle: 0.86
            ) {
                appState.skipPomodoroMode()
            }
        }
    }

    // MARK: - Volume + Media Satellites

    private var volumeMediaSatellites: some View {
        Group {
            satelliteButton(
                key: "vol_rwd",
                icon: "gobackward.10",
                iconSize: 9.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.seekBackward"),
                normalizedAngle: 0.16
            ) {
                appState.nowPlaying.skipBackward(seconds: 10)
            }

            satelliteButton(
                key: "vol_playpause",
                icon: appState.nowPlaying.isPlaying ? "pause.fill" : "play.fill",
                iconSize: 9,
                tint: appState.nowPlaying.isPlaying ? appState.nowPlaying.artworkTint : .clear,
                label: appState.nowPlaying.isPlaying ? appState.localized("corners.media.pause") : appState.localized("corners.media.play"),
                normalizedAngle: 0.50
            ) {
                appState.nowPlaying.togglePlayPause()
            }

            satelliteButton(
                key: "vol_fwd",
                icon: "goforward.10",
                iconSize: 9.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.seekForward"),
                normalizedAngle: 0.84
            ) {
                appState.nowPlaying.skipForward(seconds: 10)
            }
        }
    }

    // MARK: - Volume Quick Satellites (when no media playing)

    private var volumeQuickSatellites: some View {
        Group {
            satelliteButton(
                key: "vol_mute",
                icon: audio.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                iconSize: 9,
                tint: audio.isMuted ? .red : .blue,
                label: audio.isMuted ? appState.localized("menubar.unmute") : appState.localized("menubar.mute"),
                normalizedAngle: 0.18
            ) {
                audio.toggleMute()
                appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            }

            satelliteButton(
                key: "vol_hub",
                icon: "dot.radiowaves.left.and.right",
                iconSize: 9,
                tint: .blue,
                label: appState.localized("hub.audio.title"),
                normalizedAngle: 0.82
            ) {
                ScreenManager.shared.toggleQuickHub(.audio, corner: corner, displayID: displayID)
            }
        }
    }

    // MARK: - Brightness Satellites

    private var brightnessSatellites: some View {
        Group {
            satelliteButton(
                key: "bri_hub",
                icon: "slider.horizontal.3",
                iconSize: 9,
                tint: .orange,
                label: appState.localized("hub.display.title"),
                normalizedAngle: 0.18
            ) {
                ScreenManager.shared.toggleQuickHub(.display, corner: corner, displayID: displayID)
            }

            satelliteButton(
                key: "bri_sleep",
                icon: "moon.zzz.fill",
                iconSize: 9,
                tint: .indigo,
                label: appState.localized("hub.display.sleep"),
                normalizedAngle: 0.82
            ) {
                appState.sleepDisplays()
            }
        }
    }

    // MARK: - Keyboard Backlight Satellites

    private var keyboardSatellites: some View {
        Group {
            satelliteButton(
                key: "kbd_hub",
                icon: "slider.horizontal.3",
                iconSize: 9,
                tint: .teal,
                label: appState.localized("hub.keyboard.title"),
                normalizedAngle: 0.18
            ) {
                ScreenManager.shared.toggleQuickHub(.keyboard, corner: corner, displayID: displayID)
            }

            satelliteButton(
                key: "kbd_off",
                icon: "power",
                iconSize: 9,
                tint: .clear,
                label: appState.localized("hub.display.off"),
                normalizedAngle: 0.82
            ) {
                appState.setValue(for: .keyboardBrightness, value: 0.0, displayID: displayID)
            }
        }
    }

    // MARK: - Dedicated Media Playback Satellites

    private var mediaPlaybackSatellites: some View {
        Group {
            satelliteButton(
                key: "media_prev",
                icon: "backward.fill",
                iconSize: 8.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.previous"),
                normalizedAngle: 0.14
            ) {
                appState.nowPlaying.previousTrack()
            }

            satelliteButton(
                key: "media_rwd",
                icon: "gobackward.10",
                iconSize: 9.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.seekBackward"),
                normalizedAngle: 0.38
            ) {
                appState.nowPlaying.skipBackward(seconds: 10)
            }

            satelliteButton(
                key: "media_fwd",
                icon: "goforward.10",
                iconSize: 9.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.seekForward"),
                normalizedAngle: 0.62
            ) {
                appState.nowPlaying.skipForward(seconds: 10)
            }

            satelliteButton(
                key: "media_next",
                icon: "forward.fill",
                iconSize: 8.5,
                tint: appState.nowPlaying.artworkTint,
                label: appState.localized("corners.media.next"),
                normalizedAngle: 0.86
            ) {
                appState.nowPlaying.nextTrack()
            }
        }
    }

    // MARK: - Keep Awake Satellites

    private var keepAwakeSatellites: some View {
        Group {
            satelliteButton(
                key: "awake_inf",
                icon: "infinity",
                iconSize: 9,
                tint: .orange,
                label: appState.localized("menubar.keepAwakeIndefinite"),
                normalizedAngle: 0.14
            ) {
                appState.keepAwake.activate(minutes: -1)
            }

            satelliteButton(
                key: "awake_off",
                icon: "power",
                iconSize: 9,
                tint: .clear,
                label: appState.localized("general.turnOffKeepAwake"),
                normalizedAngle: 0.86
            ) {
                appState.keepAwake.deactivate()
            }
        }
    }

    // MARK: - Shared Satellite Button Builder

    private func satelliteButton(
        key: String,
        icon: String,
        iconSize: CGFloat,
        tint: Color,
        label: String,
        normalizedAngle: Double,
        action: @escaping () -> Void
    ) -> some View {
        let pt = geometry.point(radius: satelliteRadius, angleDegrees: geometry.angle(for: normalizedAngle))
        let isHovered = hoveredKey == key

        return Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: iconSize, weight: .bold))
                .foregroundColor(tint == .clear ? .secondary : (isHovered ? .primary : tint))
                .frame(width: satSize, height: satSize)
                .contentShape(Circle())
                .circularLiquidGlass(
                    tint: tint,
                    specularIntensity: 1.0,
                    causticOpacity: 0.25,
                    isHighlighted: isHovered
                )
                .scaleEffect(reduceMotion ? 1.0 : (isHovered ? 1.15 : 1.0))
                .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.7), value: isHovered)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
        .onHover { isHovered in
            if isHovered {
                hoveredKey = key
            } else if hoveredKey == key {
                hoveredKey = nil
            }
        }
        .position(x: pt.x, y: pt.y)
    }
}
