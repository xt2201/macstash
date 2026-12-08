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

    @State private var isScrubbing: Bool = false
    @State private var scrubFraction: Double = 0.0
    @State private var isScrubberHovered: Bool = false

    public init(appState: AppState) {
        self.appState = appState
    }

    private var progressFraction: Double {
        if isScrubbing {
            return scrubFraction
        }
        if nowPlaying.isInteractiveScrubbing && nowPlaying.duration > 0 {
            return max(0.0, min(1.0, nowPlaying.liveScrubTime / nowPlaying.duration))
        }
        guard nowPlaying.duration > 0 else { return 0 }
        return max(0.0, min(1.0, nowPlaying.elapsedTime / nowPlaying.duration))
    }

    private var displayedElapsedText: String {
        if isScrubbing && nowPlaying.duration > 0 {
            let secs = scrubFraction * nowPlaying.duration
            return String(format: "%d:%02d", Int(secs) / 60, Int(secs) % 60)
        }
        if nowPlaying.isInteractiveScrubbing {
            let secs = nowPlaying.liveScrubTime
            return String(format: "%d:%02d", Int(secs) / 60, Int(secs) % 60)
        }
        return nowPlaying.formattedElapsedTime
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
                                Text(nowPlaying.artist.isEmpty ? (nowPlaying.appName.isEmpty ? "MacStash" : nowPlaying.appName) : nowPlaying.artist)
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
                .background(
                    VerticalSwipePagerBackground(
                        isEnabled: nowPlaying.sessions.count > 1,
                        onSwipeNext: { nowPlaying.switchToNextSession() },
                        onSwipePrevious: { nowPlaying.switchToPreviousSession() }
                    )
                )
                .help(nowPlaying.sessions.count > 1 ? appState.localized("media.swipeSwitchHint") : "")

                // Interactive Scrubber Strip with Time Readouts
                HStack(spacing: 6) {
                    Text(displayedElapsedText)
                        .font(.system(size: 9, weight: isScrubbing ? .bold : .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(isScrubbing ? nowPlaying.artworkTint : .secondary)
                        .frame(width: 30, alignment: .leading)

                    GeometryReader { geo in
                        let w = max(1.0, geo.size.width)
                        let h = geo.size.height
                        let thumbSize: CGFloat = (isScrubbing || isScrubberHovered) ? 10.0 : 6.0
                        let thumbRadius = thumbSize * 0.5
                        let usableW = max(1.0, w - thumbSize)
                        let thumbCenterX = thumbRadius + usableW * CGFloat(progressFraction)
                        let fillWidth = max(thumbRadius, thumbCenterX)

                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.12))
                                .frame(width: w, height: (isScrubbing || isScrubberHovered) ? 5 : 3.5)

                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [nowPlaying.artworkTint, nowPlaying.artworkSecondaryTint],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: fillWidth, height: (isScrubbing || isScrubberHovered) ? 5 : 3.5)

                            Circle()
                                .fill(Color.white)
                                .frame(width: thumbSize, height: thumbSize)
                                .shadow(color: Color.black.opacity(0.28), radius: 2, y: 0.5)
                                .scaleEffect(isScrubbing ? 1.15 : 1.0)
                                .animation(.spring(response: 0.16, dampingFraction: 0.78), value: isScrubbing || isScrubberHovered)
                                .position(x: thumbCenterX, y: h * 0.5)
                        }
                        .frame(width: w, height: h, alignment: .leading)
                        .overlay(
                            ScrubberInteractionOverlay(
                                isEnabled: nowPlaying.duration > 0,
                                thumbRadius: thumbRadius,
                                onHoverChanged: { isScrubberHovered = $0 },
                                onScrubChanged: { fraction in
                                    guard nowPlaying.duration > 0 else { return }
                                    isScrubbing = true
                                    scrubFraction = fraction
                                    nowPlaying.previewInteractiveScrub(toFraction: fraction)
                                },
                                onScrubEnded: { fraction in
                                    scrubFraction = fraction
                                    isScrubbing = false
                                    if nowPlaying.duration > 0 {
                                        nowPlaying.previewInteractiveScrub(toFraction: fraction)
                                        nowPlaying.commitInteractiveScrub()
                                    }
                                }
                            )
                        )
                    }
                    .frame(height: 16)

                    Text(nowPlaying.duration > 0 ? nowPlaying.formattedDuration : "--:--")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 30, alignment: .trailing)
                }
                .help(appState.localized("corners.media.scrubber"))
            }
            .onAppear {
                nowPlaying.pollLivePlaybackPosition()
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
}
