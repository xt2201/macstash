import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Compact Now Playing mini-card rendered inside the Menu Bar popover when media is active.
/// Features a live beat-reactive equalizer visualizer and an interactive click/drag scrubber.
public struct MenuBarNowPlayingCard: View {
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
                                    .frame(width: 34, height: 34)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
                                    )
                            } else {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(nowPlaying.artworkTint.opacity(0.16))
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(nowPlaying.artworkTint)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(nowPlaying.artworkTint.opacity(0.28), lineWidth: 0.6)
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .help(appState.localized("corners.media.openApp"))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(nowPlaying.title.isEmpty ? appState.localized("menubar.nowPlaying") : nowPlaying.title)
                                .font(.system(size: 11.5, weight: .semibold))
                                .lineLimit(1)

                            HStack(spacing: 6) {
                                Text(subtitleText)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)

                                if appState.settings.edgeBarVisualizerEnabled {
                                    Spacer(minLength: 4)
                                    DancingVisualizerView(
                                        isPlaying: nowPlaying.isPlaying,
                                        volumeFraction: audio.volume,
                                        levels: nowPlaying.audioLevels,
                                        primaryTint: nowPlaying.artworkTint,
                                        secondaryTint: nowPlaying.artworkSecondaryTint
                                    )
                                    .frame(width: 26, height: 18)
                                }
                            }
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

                    Spacer(minLength: 6)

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
                                    Circle().fill(nowPlaying.artworkTint.opacity(0.26))
                                )
                                .overlay(
                                    Circle().strokeBorder(nowPlaying.artworkTint.opacity(0.48), lineWidth: 0.8)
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
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .fill(nowPlaying.artworkTint.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                    .strokeBorder(nowPlaying.artworkTint.opacity(0.22), lineWidth: 0.8)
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
