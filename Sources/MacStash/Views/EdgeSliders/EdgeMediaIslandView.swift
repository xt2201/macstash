import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Dynamic Island style horizontal expandable media controller for the Edge Bar.
/// Morphs outward horizontally when hovering the artwork capsule, revealing track details,
/// a live audio visualizer, an interactive scrubber bar (supports both drag and vertical two-finger swipe),
/// and 5 transport controls plus an edge-most Volume Logo button.
public struct EdgeMediaIslandView: View {
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var audio = AudioManager.shared
    @ObservedObject var appState: AppState
    public let edge: EdgePosition

    @Binding var isVolumeHovered: Bool
    public var onAudioMenuOpenChanged: (Bool) -> Void

    @State private var isPrevHovered: Bool = false
    @State private var isRewindHovered: Bool = false
    @State private var isPlayHovered: Bool = false
    @State private var isForwardHovered: Bool = false
    @State private var isNextHovered: Bool = false
    @State private var isVolBtnHovered: Bool = false

    @State private var isScrubbing: Bool = false
    @State private var scrubFraction: Double = 0.0

    public init(
        appState: AppState,
        edge: EdgePosition = .right,
        isVolumeHovered: Binding<Bool>,
        onAudioMenuOpenChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.appState = appState
        self.edge = edge
        self._isVolumeHovered = isVolumeHovered
        self.onAudioMenuOpenChanged = onAudioMenuOpenChanged
    }

    private var activeProgress: Double {
        if isScrubbing {
            return scrubFraction
        }
        if nowPlaying.isInteractiveScrubbing && nowPlaying.duration > 0.0 {
            return max(0.0, min(1.0, nowPlaying.liveScrubTime / nowPlaying.duration))
        }
        if nowPlaying.duration > 0.0 {
            return max(0.0, min(1.0, nowPlaying.elapsedTime / nowPlaying.duration))
        }
        return 0.0
    }

    public var body: some View {
        expandedIslandView
            .onAppear {
                nowPlaying.pollLivePlaybackPosition()
                nowPlaying.setVisualizerConsumer("edgeIsland", active: true)
            }
            .onDisappear {
                nowPlaying.setVisualizerConsumer("edgeIsland", active: false)
            }
    }

    // MARK: - Expanded Dynamic Island View (312x98)

    @ViewBuilder
    private var expandedIslandView: some View {
        let switchEdge: Edge = nowPlaying.sessionSwitchDirection >= 0 ? .bottom : .top
        let removalEdge: Edge = nowPlaying.sessionSwitchDirection >= 0 ? .top : .bottom

        VStack(spacing: 6) {
            // Row 1: Session Dots + Artwork + Track Details + Waveform Visualizer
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
                    // Album artwork thumbnail
                    Button(action: { nowPlaying.activateCurrentApp() }) {
                        ZStack {
                            if let artwork = nowPlaying.artworkImage {
                                Image(nsImage: artwork)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 34, height: 34)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            } else {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Color.primary.opacity(0.12))
                                    .frame(width: 34, height: 34)
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(.secondary)
                                    )
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help(appState.localized("corners.media.openApp"))

                    // Title and Artist
                    VStack(alignment: .leading, spacing: 1) {
                        Text(nowPlaying.title.isEmpty ? appState.localized("edge.noMedia") : nowPlaying.title)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.primary)
                            .lineLimit(1)

                        Text(nowPlaying.artist.isEmpty ? (nowPlaying.appName.isEmpty ? "MacStash" : nowPlaying.appName) : nowPlaying.artist)
                            .font(.system(size: 9.5, weight: .medium))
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

                // Dancing audio visualizer waveform
                if appState.settings.edgeBarVisualizerEnabled {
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
            .background(
                VerticalSwipePagerBackground(
                    isEnabled: nowPlaying.sessions.count > 1,
                    onSwipeNext: { nowPlaying.switchToNextSession() },
                    onSwipePrevious: { nowPlaying.switchToPreviousSession() }
                )
            )
            .help(nowPlaying.sessions.count > 1 ? appState.localized("media.swipeSwitchHint") : "")

            // Row 2: Audio Scrubber Bar with Time Readouts
            islandScrubberView

            // Row 3: Transport Controls + Extreme Edge Volume Logo Button
            HStack(spacing: 8) {
                if edge == .left {
                    volumeButton
                    audioOutputQuickButton
                    Spacer(minLength: 2)
                } else {
                    audioOutputQuickButton
                    Spacer(minLength: 2)
                }

                // Previous Track
                Button(action: { nowPlaying.previousTrack() }) {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(isPrevHovered ? .primary : .secondary)
                        .frame(width: 24, height: 24)
                        .circularLiquidGlass(tint: .clear, specularIntensity: 0.8, causticOpacity: 0.15, isHighlighted: isPrevHovered)
                }
                .buttonStyle(.plain)
                .help(appState.localized("corners.media.previous"))
                .onHover { isPrevHovered = $0 }

                // Quick Skip Backward 10s
                Button(action: { nowPlaying.skipBackward(seconds: 10) }) {
                    Image(systemName: "gobackward.10")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(isRewindHovered ? nowPlaying.artworkTint : .secondary)
                        .frame(width: 26, height: 24)
                        .circularLiquidGlass(tint: isRewindHovered ? nowPlaying.artworkTint : .clear, specularIntensity: 0.9, causticOpacity: 0.20, isHighlighted: isRewindHovered)
                }
                .buttonStyle(.plain)
                .help(appState.localized("corners.media.seekBackward"))
                .onHover { isRewindHovered = $0 }

                // Play / Pause Toggle
                Button(action: { nowPlaying.togglePlayPause() }) {
                    Image(systemName: nowPlaying.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.primary)
                        .offset(x: nowPlaying.isPlaying ? 0 : 0.8)
                        .frame(width: 30, height: 30)
                        .circularLiquidGlass(
                            tint: nowPlaying.isPlaying ? nowPlaying.artworkTint : .clear,
                            specularIntensity: 1.2,
                            causticOpacity: 0.35,
                            isHighlighted: isPlayHovered
                        )
                }
                .buttonStyle(.plain)
                .help(nowPlaying.isPlaying ? appState.localized("corners.media.pause") : appState.localized("corners.media.play"))
                .onHover { isPlayHovered = $0 }

                // Quick Skip Forward 10s
                Button(action: { nowPlaying.skipForward(seconds: 10) }) {
                    Image(systemName: "goforward.10")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(isForwardHovered ? nowPlaying.artworkTint : .secondary)
                        .frame(width: 26, height: 24)
                        .circularLiquidGlass(tint: isForwardHovered ? nowPlaying.artworkTint : .clear, specularIntensity: 0.9, causticOpacity: 0.20, isHighlighted: isForwardHovered)
                }
                .buttonStyle(.plain)
                .help(appState.localized("corners.media.seekForward"))
                .onHover { isForwardHovered = $0 }

                // Next Track
                Button(action: { nowPlaying.nextTrack() }) {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(isNextHovered ? .primary : .secondary)
                        .frame(width: 24, height: 24)
                        .circularLiquidGlass(tint: .clear, specularIntensity: 0.8, causticOpacity: 0.15, isHighlighted: isNextHovered)
                }
                .buttonStyle(.plain)
                .help(appState.localized("corners.media.next"))
                .onHover { isNextHovered = $0 }

                if edge == .right {
                    Spacer(minLength: 2)
                    volumeButton
                } else {
                    Spacer(minLength: 2)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(width: 312, height: 98)
        .background {
            if let artwork = nowPlaying.artworkImage {
                Image(nsImage: artwork)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 312, height: 98)
                    .scaleEffect(1.35)
                    .blur(radius: 26)
                    .opacity(0.24)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
            }
        }
        .liquidGlass(
            cornerRadius: 18,
            tint: nowPlaying.artworkTint,
            specularIntensity: 1.1,
            causticOpacity: 0.22,
            shadowRadius: 14
        )
    }

    // MARK: - Audio Output Quick Switcher

    @ViewBuilder
    private var audioOutputQuickButton: some View {
        if !audio.outputDevices.isEmpty {
            AudioOutputPopupButton(
                devices: audio.outputDevices,
                activeDeviceName: audio.deviceName,
                helpText: appState.localized("edge.audioOutput"),
                onSelectDevice: { id in audio.selectOutputDevice(id: id) },
                onMenuOpenChanged: onAudioMenuOpenChanged
            )
            .frame(width: 24, height: 24)
            .circularLiquidGlass(tint: .clear, specularIntensity: 0.75, causticOpacity: 0.14)
            .help(appState.localized("edge.audioOutput"))
            .accessibilityLabel(appState.localized("edge.audioOutput"))
        }
    }

    // MARK: - Edge Volume Logo Button

    @ViewBuilder
    private var volumeButton: some View {
        let isHighlighted = isVolumeHovered
        Button(action: {
            appState.audio.toggleMute()
        }) {
            Image(systemName: appState.audio.isMuted ? "speaker.slash.fill" : (audio.volume > 0.5 ? "speaker.wave.2.fill" : (audio.volume > 0.01 ? "speaker.wave.1.fill" : "speaker.fill")))
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(isHighlighted ? .primary : nowPlaying.artworkTint)
                .scaleEffect(isHighlighted ? 1.08 : 1.0)
                .animation(.easeInOut(duration: 0.14), value: isHighlighted)
                .frame(width: 28, height: 26)
                .circularLiquidGlass(
                    tint: nowPlaying.artworkTint,
                    specularIntensity: 1.2,
                    causticOpacity: 0.30,
                    isHighlighted: isHighlighted
                )
        }
        .buttonStyle(.plain)
        .frame(width: 28, height: 26)
        .contentShape(Rectangle())
        .help(appState.audio.isMuted ? appState.localized("menubar.unmute") : appState.localized("menubar.mute"))
        .onHover { hovering in
            isVolBtnHovered = hovering
            isVolumeHovered = hovering
        }
    }

    private var displayedElapsedText: String {
        if isScrubbing && nowPlaying.duration > 0.0 {
            let secs = scrubFraction * nowPlaying.duration
            let m = Int(secs) / 60
            let s = Int(secs) % 60
            return String(format: "%d:%02d", m, s)
        }
        if nowPlaying.isInteractiveScrubbing {
            let secs = nowPlaying.liveScrubTime
            let m = Int(secs) / 60
            let s = Int(secs) % 60
            return String(format: "%d:%02d", m, s)
        }
        return nowPlaying.formattedElapsedTime
    }

    // MARK: - Scrubber View

    @ViewBuilder
    private var islandScrubberView: some View {
        let isScrubbingActive = isScrubbing || nowPlaying.isInteractiveScrubbing

        HStack(spacing: 6) {
            Text(displayedElapsedText)
                .font(.system(size: 10, weight: isScrubbingActive ? .heavy : .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(isScrubbingActive ? nowPlaying.artworkTint : .secondary)
                .frame(width: 36, alignment: .leading)

            GeometryReader { geo in
                let w = max(1, geo.size.width)
                let h = geo.size.height
                let thumbFrame: CGFloat = 10.0
                let thumbRadius = thumbFrame * 0.5
                let usableW = max(1.0, w - thumbFrame)
                let thumbCenterX = thumbRadius + usableW * CGFloat(activeProgress)
                let fillWidth = max(thumbRadius, thumbCenterX)

                ZStack(alignment: .leading) {
                    // Track background
                    Capsule()
                        .fill(Color.primary.opacity(0.16))
                        .frame(width: w, height: 5)

                    // Active progress fill aligned cleanly to thumb center
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [nowPlaying.artworkTint, nowPlaying.artworkSecondaryTint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: fillWidth, height: 5)

                    // Scrubber thumb: scaleEffect precedes position so center coordinate is never scaled
                    Circle()
                        .fill(Color.white)
                        .frame(width: thumbFrame, height: thumbFrame)
                        .overlay(
                            Circle()
                                .stroke(nowPlaying.artworkTint.opacity(isScrubbingActive ? 0.90 : 0.0), lineWidth: 1.5)
                        )
                        .shadow(
                            color: isScrubbingActive ? nowPlaying.artworkTint.opacity(0.65) : Color.black.opacity(0.40),
                            radius: isScrubbingActive ? 4 : 2,
                            x: 0,
                            y: 1
                        )
                        .scaleEffect(isScrubbingActive ? 1.15 : 0.82)
                        .animation(.spring(response: 0.18, dampingFraction: 0.75), value: isScrubbingActive)
                        .position(x: thumbCenterX, y: h * 0.5)

                    if isScrubbingActive {
                        Text(displayedElapsedText)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(nowPlaying.artworkTint)
                            )
                            .shadow(color: Color.black.opacity(0.28), radius: 3, y: 1)
                            .position(x: min(max(18, thumbCenterX), max(18, w - 18)), y: -10)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
                .frame(width: w, height: h, alignment: .leading)
                .overlay(
                    ScrubberInteractionOverlay(
                        isEnabled: nowPlaying.duration > 0.0,
                        thumbRadius: thumbRadius,
                        onHoverChanged: { _ in },
                        onScrubChanged: { fraction in
                            guard nowPlaying.duration > 0.0 else { return }
                            isScrubbing = true
                            scrubFraction = fraction
                            nowPlaying.previewInteractiveScrub(toFraction: fraction)
                        },
                        onScrubEnded: { fraction in
                            scrubFraction = fraction
                            isScrubbing = false
                            if nowPlaying.duration > 0.0 {
                                nowPlaying.previewInteractiveScrub(toFraction: fraction)
                                nowPlaying.commitInteractiveScrub()
                            }
                        }
                    )
                )
            }
            .frame(height: 16)

            Text(nowPlaying.duration > 0 ? nowPlaying.formattedDuration : "--:--")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
        .frame(height: 16)
        .help(appState.localized("corners.media.scrubber"))
    }
}

private struct AudioOutputPopupButton: View {
    let devices: [AudioDeviceItem]
    let activeDeviceName: String
    let helpText: String
    let onSelectDevice: (UInt32) -> Void
    let onMenuOpenChanged: (Bool) -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        AudioOutputMenuAnchor(
            devices: devices,
            activeDeviceName: activeDeviceName,
            onSelectDevice: onSelectDevice,
            onMenuOpenChanged: onMenuOpenChanged
        )
        .overlay(
            Image(systemName: activeDeviceName.localizedCaseInsensitiveContains("airpods") ? "airpodspro" : "hifispeaker.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(isHovered ? .primary : .secondary)
                .allowsHitTesting(false)
        )
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}

private struct AudioOutputMenuAnchor: NSViewRepresentable {
    let devices: [AudioDeviceItem]
    let activeDeviceName: String
    let onSelectDevice: (UInt32) -> Void
    let onMenuOpenChanged: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelectDevice: onSelectDevice, onMenuOpenChanged: onMenuOpenChanged)
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(frame: .zero)
        button.title = ""
        button.isBordered = false
        button.bezelStyle = .regularSquare
        button.target = context.coordinator
        button.action = #selector(Coordinator.openMenu(_:))
        return button
    }

    func updateNSView(_ nsView: NSButton, context: Context) {
        context.coordinator.devices = devices
        context.coordinator.onSelectDevice = onSelectDevice
        context.coordinator.onMenuOpenChanged = onMenuOpenChanged
    }

    @MainActor
    final class Coordinator: NSObject {
        var devices: [AudioDeviceItem] = []
        var onSelectDevice: (UInt32) -> Void
        var onMenuOpenChanged: (Bool) -> Void

        init(
            onSelectDevice: @escaping (UInt32) -> Void,
            onMenuOpenChanged: @escaping (Bool) -> Void
        ) {
            self.onSelectDevice = onSelectDevice
            self.onMenuOpenChanged = onMenuOpenChanged
        }

        @objc func openMenu(_ sender: NSButton) {
            let menu = NSMenu()
            for dev in devices {
                let item = NSMenuItem(
                    title: dev.name,
                    action: #selector(selectDevice(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.tag = Int(dev.id)
                item.state = dev.isDefault ? .on : .off
                menu.addItem(item)
            }
            onMenuOpenChanged(true)
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.height + 4), in: sender)
            onMenuOpenChanged(false)
        }

        @objc private func selectDevice(_ sender: NSMenuItem) {
            onSelectDevice(UInt32(sender.tag))
        }
    }
}
