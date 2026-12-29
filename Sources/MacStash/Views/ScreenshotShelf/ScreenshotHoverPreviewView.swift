import SwiftUI
import AppKit
import AVFoundation
import MacStashCore
import MacStashDesignSystem

public struct ScreenshotHoverPreviewView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var manager: ScreenshotShelfManager
    public let item: ScreenshotMediaItem?

    @State private var previewImage: NSImage? = nil
    @State private var isMuted: Bool = true

    public init(appState: AppState, manager: ScreenshotShelfManager = .shared, item: ScreenshotMediaItem?) {
        self.appState = appState
        self.manager = manager
        self.item = item
    }

    public var body: some View {
        Group {
            if let item {
                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        mediaSurface(for: item)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        if item.kind == .video {
                            Button {
                                isMuted.toggle()
                            } label: {
                                Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.white)
                                    .frame(width: 26, height: 26)
                                    .background(Circle().fill(Color.black.opacity(0.65)))
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.24), lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)
                            .padding(8)
                            .help(appState.localized(isMuted ? "shelf.action.unmute" : "shelf.action.mute"))
                            .accessibilityLabel(appState.localized(isMuted ? "shelf.action.unmute" : "shelf.action.mute"))
                        }

                        if let status = manager.ocrStatuses[item.id] {
                            previewOCRStatusPill(status: status)
                                .padding(8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        }
                    }
                    .padding(8)

                    metadataBar(for: item)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)

                    quickActionBar(for: item)
                        .padding(.horizontal, 10)
                        .padding(.bottom, 9)
                }
                .frame(
                    width: Defaults.ScreenshotShelf.previewWidthPoints,
                    height: Defaults.ScreenshotShelf.previewHeightPoints
                )
                .liquidGlass(cornerRadius: 16, tint: .cyan, specularIntensity: 1.05, causticOpacity: 0.16)
                .onHover { hovering in
                    ScreenshotShelfPanelController.shared.setPreviewPanelHovered(hovering)
                }
                .task(id: "\(item.id)|\(Int64(item.modifiedAt.timeIntervalSince1970))") {
                    previewImage = nil
                    isMuted = true
                    if item.kind == .image {
                        if let cgImg = await ScreenshotThumbnailCache.shared.thumbnailCGImage(
                            for: item,
                            maxPixelSize: Defaults.ScreenshotShelf.previewMaxPixelSize
                        ), !Task.isCancelled {
                            previewImage = NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
                        }
                    }
                }
            }
        }
        .macStashTheme(appState.resolvedColorScheme)
    }

    @ViewBuilder
    private func mediaSurface(for item: ScreenshotMediaItem) -> some View {
        switch item.kind {
        case .image:
            if let img = previewImage {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .video:
            LoopingVideoPreviewNSView(url: item.url, isMuted: isMuted)
                .id(item.id)
        }
    }

    private func metadataBar(for item: ScreenshotMediaItem) -> some View {
        HStack(spacing: 8) {
            Image(systemName: item.kind == .video ? "video.fill" : "photo.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.cyan)

            Text(item.fileName)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 4)

            if let w = item.pixelWidth, let h = item.pixelHeight, w > 0, h > 0 {
                Text("\(w)x\(h)")
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            if item.kind == .video, let dur = item.durationSeconds {
                Text(ScreenshotShelfFilterPolicy.formatDuration(dur))
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            Text(ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes))
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundColor(.secondary)
        }
    }

    private func quickActionBar(for item: ScreenshotMediaItem) -> some View {
        HStack(spacing: 6) {
            previewActionButton(
                icon: manager.copiedItemIDs.contains(item.id) ? "checkmark" : "doc.on.doc.fill",
                title: appState.localized("shelf.action.copy"),
                tint: manager.copiedItemIDs.contains(item.id) ? .green : .accentColor
            ) {
                manager.copyItems([item])
            }

            if item.kind == .image {
                previewActionButton(
                    icon: manager.isOCRProcessing(item.id) ? "hourglass" : "text.viewfinder",
                    title: appState.localized("shelf.action.ocr"),
                    tint: .cyan
                ) {
                    manager.runOCR(for: item)
                }
                .disabled(manager.isOCRProcessing(item.id))
            }

            Spacer(minLength: 2)

            previewActionButton(
                icon: "arrow.up.forward.app",
                title: appState.localized("shelf.action.open"),
                tint: .secondary
            ) {
                manager.openItem(item)
            }

            previewActionButton(
                icon: "folder",
                title: "",
                tint: .secondary
            ) {
                manager.revealInFinder([item])
            }
            .help(appState.localized("shelf.action.revealFinder"))
        }
    }

    private func previewActionButton(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundColor(tint == .secondary ? .primary : tint)
            .padding(.horizontal, title.isEmpty ? 7 : 8)
            .padding(.vertical, 4)
            .background(
                Capsule(style: .continuous)
                    .fill(tint == .secondary ? Color.primary.opacity(0.08) : tint.opacity(0.16))
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func previewOCRStatusPill(status: ScreenshotShelfManager.OCRItemStatus) -> some View {
        let (text, icon, tint, spinning): (String, String, Color, Bool) = {
            switch status {
            case .processing:
                return (appState.localized("shelf.toast.ocrProcessing"), "text.viewfinder", .cyan, true)
            case .succeeded(let count, let preview):
                return (String(format: appState.localized("shelf.toast.ocrSuccessSnippet"), count, preview), "checkmark.circle.fill", .green, false)
            case .empty:
                return (appState.localized("shelf.toast.ocrEmpty"), "exclamationmark.triangle.fill", .orange, false)
            case .failed:
                return (appState.localized("shelf.toast.ocrFailed"), "xmark.octagon.fill", .red, false)
            }
        }()

        HStack(spacing: 5) {
            if spinning {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(tint)
            }
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.black.opacity(0.75)))
        .overlay(Capsule().strokeBorder(tint.opacity(0.55), lineWidth: 0.8))
    }
}

private struct LoopingVideoPreviewNSView: NSViewRepresentable {
    let url: URL
    let isMuted: Bool

    func makeNSView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView(frame: .zero)
        view.configure(url: url, isMuted: isMuted)
        return view
    }

    func updateNSView(_ nsView: PlayerContainerView, context: Context) {
        nsView.update(url: url, isMuted: isMuted)
    }

    static func dismantleNSView(_ nsView: PlayerContainerView, coordinator: ()) {
        nsView.teardown()
    }
}

@MainActor
private final class PlayerContainerView: NSView {
    private let playerLayer = AVPlayerLayer()
    private var player: AVPlayer?
    private var currentURL: URL?
    private var endObserver: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        playerLayer.videoGravity = .resizeAspect
        layer?.addSublayer(playerLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }

    func configure(url: URL, isMuted: Bool) {
        if currentURL == url, let existing = player {
            existing.isMuted = isMuted
            return
        }
        teardown()
        currentURL = url

        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.isMuted = isMuted
        newPlayer.actionAtItemEnd = .none
        playerLayer.player = newPlayer
        player = newPlayer

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak newPlayer] _ in
            Task { @MainActor in
                newPlayer?.seek(to: .zero)
                newPlayer?.play()
            }
        }
        newPlayer.play()
    }

    func update(url: URL, isMuted: Bool) {
        if currentURL != url {
            configure(url: url, isMuted: isMuted)
        } else {
            player?.isMuted = isMuted
        }
    }

    func teardown() {
        if let obs = endObserver {
            NotificationCenter.default.removeObserver(obs)
            endObserver = nil
        }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        playerLayer.player = nil
        player = nil
        currentURL = nil
    }
}
