import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct ScreenshotItemTileView: View {
    @ObservedObject var manager: ScreenshotShelfManager
    @ObservedObject var appState: AppState
    public let item: ScreenshotMediaItem
    public let index: Int
    public let isSelected: Bool
    public let isFocused: Bool
    public let isPinned: Bool
    public let onHoverChanged: (ScreenshotMediaItem, Bool) -> Void
    public let onDragBegan: () -> Void
    public let onDragMoved: (NSPoint) -> Void
    public let onDragEnded: (Bool) -> Void

    @State private var thumbnail: NSImage? = nil
    @State private var isHovered: Bool = false
    @State private var isButtonStripHovered: Bool = false

    public init(
        manager: ScreenshotShelfManager,
        appState: AppState,
        item: ScreenshotMediaItem,
        index: Int,
        isSelected: Bool,
        isFocused: Bool,
        isPinned: Bool,
        onHoverChanged: @escaping (ScreenshotMediaItem, Bool) -> Void,
        onDragBegan: @escaping () -> Void,
        onDragMoved: @escaping (NSPoint) -> Void,
        onDragEnded: @escaping (Bool) -> Void
    ) {
        self.manager = manager
        self.appState = appState
        self.item = item
        self.index = index
        self.isSelected = isSelected
        self.isFocused = isFocused
        self.isPinned = isPinned
        self.onHoverChanged = onHoverChanged
        self.onDragBegan = onDragBegan
        self.onDragMoved = onDragMoved
        self.onDragEnded = onDragEnded
    }

    private var tileSize: CGSize {
        CGSize(width: 108, height: 104)
    }

    private var taskKey: String {
        "\(item.id)|\(Int64(item.modifiedAt.timeIntervalSince1970))|\(item.fileSizeBytes)"
    }

    public var body: some View {
        ZStack {
            thumbnailLayer

            NativeFileDragSourceView(
                item: item,
                thumbnailImage: thumbnail,
                urlsProvider: {
                    let targets = manager.resolvedActionItems(primaryItem: item)
                    return targets.map(\.url)
                },
                onClick: { modifiers in
                    if modifiers.contains(.command) {
                        manager.toggleSelection(item)
                    } else if modifiers.contains(.shift) {
                        manager.selectRange(to: item)
                    } else {
                        manager.selectSingle(item)
                    }
                },
                onDoubleClick: {
                    manager.openItem(item)
                },
                onHoverChanged: { hovering in
                    isHovered = hovering
                    if hovering || !isButtonStripHovered {
                        onHoverChanged(item, hovering)
                    }
                },
                onDragBegan: onDragBegan,
                onDragMoved: onDragMoved,
                onDragEnded: onDragEnded,
                contextAction: NativeFileDragContextAction(
                    copy: {
                        let targets = manager.resolvedActionItems(primaryItem: item)
                        manager.copyItems(targets)
                    },
                    copyPath: {
                        manager.copyFilePath(item)
                    },
                    runOCR: item.kind == .image ? { manager.runOCR(for: item) } : nil,
                    open: { manager.openItem(item) },
                    revealInFinder: {
                        let targets = manager.resolvedActionItems(primaryItem: item)
                        manager.revealInFinder(targets)
                    },
                    togglePin: { manager.togglePin(for: item) },
                    isPinned: isPinned,
                    trash: {
                        let targets = manager.resolvedActionItems(primaryItem: item)
                        manager.trashItems(targets)
                    }
                )
            )

            overlaysLayer
        }
        .frame(width: tileSize.width, height: tileSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .shadow(
            color: (isSelected || isFocused) ? Color.accentColor.opacity(0.26) : Color.black.opacity(0.14),
            radius: (isSelected || isFocused) ? 6 : 3,
            y: 2
        )
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.84), value: isHovered)
        .task(id: taskKey) {
            await loadThumbnailAndMetadata()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.fileName)
        .accessibilityValue(accessibilityValueText)
        .accessibilityHint(appState.localized("shelf.peek.dragHint"))
    }

    @ViewBuilder
    private var thumbnailLayer: some View {
        if let image = thumbnail {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: tileSize.width, height: tileSize.height)
                .clipped()
        } else {
            ZStack {
                Color.primary.opacity(0.06)
                Image(systemName: item.kind == .video ? "video.fill" : "photo")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(.secondary.opacity(0.7))
            }
        }
    }

    @ViewBuilder
    private var overlaysLayer: some View {
        VStack(spacing: 0) {
            // Top bar: Pin badge (left) + Quick hover actions (right)
            let ocrStatus = manager.ocrStatuses[item.id]
            let isCopied = manager.copiedItemIDs.contains(item.id)
            let showActions = isHovered || isButtonStripHovered || isSelected || ocrStatus != nil || isCopied

            HStack(alignment: .top, spacing: 4) {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                        .padding(4)
                        .background(Circle().fill(Color.orange.opacity(0.92)))
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                }

                Spacer(minLength: 2)

                if showActions {
                    HStack(spacing: 3) {
                        quickActionButton(
                            systemImage: isCopied ? "checkmark" : "doc.on.doc.fill",
                            tint: isCopied ? Color.green.opacity(0.92) : Color.black.opacity(0.68),
                            help: appState.localized("shelf.action.copy")
                        ) {
                            let targets = manager.resolvedActionItems(primaryItem: item)
                            manager.copyItems(targets)
                        }

                        if item.kind == .image {
                            ocrQuickActionButton(status: ocrStatus)
                        }

                        quickActionButton(
                            systemImage: isPinned ? "pin.slash.fill" : "pin.fill",
                            tint: Color.black.opacity(0.68),
                            help: appState.localized(isPinned ? "shelf.action.unpinItem" : "shelf.action.pinItem")
                        ) {
                            manager.togglePin(for: item)
                        }
                    }
                    .onHover { hovering in
                        isButtonStripHovered = hovering
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                }
            }
            .padding(5)

            Spacer()

            // Bottom bar: Video badge (left) + Filename micro pill
            HStack(spacing: 4) {
                if item.kind == .video {
                    HStack(spacing: 3) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 7, weight: .bold))
                        Text(item.durationSeconds.map { ScreenshotShelfFilterPolicy.formatDuration($0) } ?? "VID")
                            .font(.system(size: 9, weight: .semibold))
                            .monospacedDigit()
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.68)))
                } else {
                    Text(ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes))
                        .font(.system(size: 8.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.95))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.black.opacity(0.54)))
                }

                Spacer(minLength: 2)

                if index < 9 {
                    Text("\(index + 1)")
                        .font(.system(size: 8.5, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.9))
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(Color.black.opacity(0.55)))
                }
            }
            .padding(5)
        }
    }

    private func quickActionButton(
        systemImage: String,
        tint: Color,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 9, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(tint))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.26), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    private func ocrQuickActionButton(status: ScreenshotShelfManager.OCRItemStatus?) -> some View {
        let bgColor: Color
        let symbol: String
        switch status {
        case .processing:
            bgColor = Color.cyan.opacity(0.92)
            symbol = "text.viewfinder"
        case .succeeded:
            bgColor = Color.green.opacity(0.92)
            symbol = "checkmark"
        case .empty:
            bgColor = Color.orange.opacity(0.92)
            symbol = "exclamationmark"
        case .failed:
            bgColor = Color.red.opacity(0.92)
            symbol = "xmark"
        case nil:
            bgColor = Color.black.opacity(0.68)
            symbol = "text.viewfinder"
        }

        return Button {
            manager.runOCR(for: item)
        } label: {
            ZStack {
                Circle().fill(bgColor)
                if status == .processing {
                    ProgressView()
                        .controlSize(.mini)
                        .colorScheme(.dark)
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .frame(width: 20, height: 20)
            .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6))
        }
        .buttonStyle(.plain)
        .disabled(status == .processing)
        .help(appState.localized("shelf.action.ocr"))
        .accessibilityLabel(appState.localized("shelf.action.ocr"))
    }

    private var borderColor: Color {
        if isSelected || isFocused {
            return Color.accentColor
        }
        return isHovered ? Color.white.opacity(0.55) : Color.primary.opacity(0.14)
    }

    private var borderWidth: CGFloat {
        (isSelected || isFocused) ? 2.2 : 0.9
    }

    private var accessibilityValueText: String {
        if item.kind == .video, let duration = item.durationSeconds {
            return "\(ScreenshotShelfFilterPolicy.formatDuration(duration)), \(ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes))"
        }
        return ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes)
    }

    private func loadThumbnailAndMetadata() async {
        let maxPx = Defaults.ScreenshotShelf.thumbnailMaxPixelSize
        if let cgImg = await ScreenshotThumbnailCache.shared.thumbnailCGImage(for: item, maxPixelSize: maxPx) {
            if Task.isCancelled { return }
            thumbnail = NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
        }
        if (item.kind == .video && item.durationSeconds == nil) || item.pixelWidth == nil {
            let meta = await ScreenshotThumbnailCache.shared.loadMetadata(for: item)
            if Task.isCancelled { return }
            manager.updateMetadata(
                for: item.id,
                duration: meta.duration,
                width: meta.pixelWidth,
                height: meta.pixelHeight
            )
        }
    }
}
