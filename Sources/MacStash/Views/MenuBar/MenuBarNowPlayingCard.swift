import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Compact Now Playing mini-card rendered inside the Menu Bar popover when media is active.
public struct MenuBarNowPlayingCard: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var audio = AudioManager.shared

    public init(appState: AppState) {
        self.appState = appState
    }

    private var progressFraction: Double {
        guard nowPlaying.duration > 0 else { return 0 }
        return max(0.0, min(1.0, nowPlaying.elapsedTime / nowPlaying.duration))
    }

    public var body: some View {
        if nowPlaying.hasMedia {
            VStack(spacing: 7) {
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
                            Text(nowPlaying.artist.isEmpty ? "MacStash" : nowPlaying.artist)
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
                                .frame(width: 18, height: 11)
                            }
                        }
                    }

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

                // Slim adaptive progress strip
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(0.10))
                            .frame(height: 3)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [nowPlaying.artworkTint, nowPlaying.artworkSecondaryTint],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(3, geo.size.width * CGFloat(progressFraction)), height: 3)
                    }
                }
                .frame(height: 3)
            }
            .onAppear {
                nowPlaying.pollLivePlaybackPosition()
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
}
