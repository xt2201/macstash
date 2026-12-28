import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Compact Now Playing mini-card rendered inside the Menu Bar popover when media is active.
/// Features a live beat-reactive equalizer visualizer and an interactive click/drag scrubber.
public struct MenuBarNowPlayingCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var audio = AudioManager.shared

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        if nowPlaying.hasMedia {
            let switchEdge: Edge = nowPlaying.sessionSwitchDirection >= 0 ? .bottom : .top
            let removalEdge: Edge = nowPlaying.sessionSwitchDirection >= 0 ? .top : .bottom

            VStack(spacing: 7) {
                HStack(spacing: 8) {
                    if nowPlaying.sessions.count > 1 {
                        MediaSessionDotsIndicator(
                            sessions: nowPlaying.sessions,
                            selectedID: nowPlaying.selectedSessionID,
                            tint: nowPlaying.artworkTint
                        ) { id, dir in
                            nowPlaying.selectSession(id: id, direction: dir)
                        }
                    }

                    HStack(spacing: 8) {
                        Button(action: { nowPlaying.activateCurrentApp() }) {
                            if let artwork = nowPlaying.artworkImage {
                                Image(nsImage: artwork)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 38, height: 38)
                                    .clipShape(RoundedRectangle(cornerRadius: 9.5, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                            .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.20 : 0.45), lineWidth: 0.6)
                                    )
                                    .shadow(color: nowPlaying.artworkTint.opacity(0.28), radius: 6, y: 2)
                            } else {
                                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                    .fill(nowPlaying.artworkTint.opacity(0.16))
                                    .frame(width: 38, height: 38)
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(nowPlaying.artworkTint)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                                            .strokeBorder(nowPlaying.artworkTint.opacity(0.26), lineWidth: 0.6)
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .help(appState.localized("corners.media.openApp"))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(nowPlaying.title.isEmpty ? appState.localized("menubar.nowPlaying") : nowPlaying.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .lineLimit(1)

                            Text(subtitleText)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .id(nowPlaying.selectedSessionID ?? "single")
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: switchEdge).combined(with: .opacity),
                            removal: .move(edge: removalEdge).combined(with: .opacity)
                        )
                    )
                    .clipped()
                    .animation(DSMotion.snappy(), value: nowPlaying.selectedSessionID)

                    Spacer(minLength: 4)

                    if appState.settings.edgeBarVisualizerEnabled {
                        DancingVisualizerView(
                            isPlaying: nowPlaying.isPlaying,
                            volumeFraction: audio.volume,
                            primaryTint: nowPlaying.artworkTint,
                            secondaryTint: nowPlaying.artworkSecondaryTint
                        )
                        .padding(.trailing, 2)
                    }

                    HStack(spacing: 4) {
                        Button(action: { nowPlaying.previousTrack() }) {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help(appState.localized("corners.media.previous"))
                        .accessibilityLabel(appState.localized("corners.media.previous"))

                        Button(action: { nowPlaying.togglePlayPause() }) {
                            Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.primary)
                                .frame(width: 26, height: 26)
                                .background(
                                    Circle().fill(nowPlaying.artworkTint.opacity(colorScheme == .dark ? 0.24 : 0.18))
                                )
                                .overlay(
                                    Circle().strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(colorScheme == .dark ? 0.42 : 0.72), nowPlaying.artworkTint.opacity(0.42)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.75
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .help(nowPlaying.isPlaying ? appState.localized("corners.media.pause") : appState.localized("corners.media.play"))
                        .accessibilityLabel(nowPlaying.isPlaying ? appState.localized("corners.media.pause") : appState.localized("corners.media.play"))

                        Button(action: { nowPlaying.nextTrack() }) {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.secondary)
                                .frame(width: 22, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help(appState.localized("corners.media.next"))
                        .accessibilityLabel(appState.localized("corners.media.next"))
                    }
                }

                // Interactive Scrubber Strip with Time Readouts
                MediaScrubberBarView(
                    idleTrackHeight: 3.5,
                    activeTrackHeight: 5.0,
                    idleThumbSize: 6.0,
                    activeThumbSize: 10.0,
                    hitHeight: 16.0,
                    showFloatingTooltip: false,
                    showTimestamps: true,
                    timestampWidth: 30.0,
                    timestampFontSize: 9.0,
                    helpText: appState.localized("corners.media.scrubber")
                )
            }
            .background(
                VerticalSwipePagerBackground(
                    isEnabled: nowPlaying.sessions.count > 1,
                    onSwipeNext: { nowPlaying.switchToNextSession() },
                    onSwipePrevious: { nowPlaying.switchToPreviousSession() }
                )
            )
            .help(nowPlaying.sessions.count > 1 ? appState.localized("media.swipeSwitchHint") : "")
            .onAppear {
                nowPlaying.syncNow()
                nowPlaying.setVisualizerConsumer("menubar", active: true)
            }
            .onDisappear {
                nowPlaying.setVisualizerConsumer("menubar", active: false)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                nowPlaying.artworkTint.opacity(colorScheme == .dark ? 0.14 : 0.11),
                                nowPlaying.artworkSecondaryTint.opacity(colorScheme == .dark ? 0.045 : 0.035)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(nowPlaying.artworkTint.opacity(0.24), lineWidth: 0.75)
            )
        }
    }

    private var subtitleText: String {
        let baseArtist = nowPlaying.artist
        let appLabel = nowPlaying.appName
        if nowPlaying.sessions.count > 1, !appLabel.isEmpty {
            return baseArtist.isEmpty ? appLabel : "\(appLabel) • \(baseArtist)"
        }
        return baseArtist.isEmpty ? (appLabel.isEmpty ? "MacStash" : appLabel) : baseArtist
    }
}
