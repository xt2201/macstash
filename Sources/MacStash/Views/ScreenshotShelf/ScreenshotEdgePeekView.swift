import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct ScreenshotEdgePeekView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var manager: ScreenshotShelfManager

    public let onHoverChanged: (Bool) -> Void
    public let onOpenFullShelf: () -> Void
    public let onDismiss: () -> Void
    public let onDragBegan: () -> Void
    public let onDragEnded: (Bool) -> Void

    @State private var thumbnail: NSImage? = nil

    public init(
        appState: AppState,
        manager: ScreenshotShelfManager,
        onHoverChanged: @escaping (Bool) -> Void,
        onOpenFullShelf: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onDragBegan: @escaping () -> Void,
        onDragEnded: @escaping (Bool) -> Void
    ) {
        self.appState = appState
        self.manager = manager
        self.onHoverChanged = onHoverChanged
        self.onOpenFullShelf = onOpenFullShelf
        self.onDismiss = onDismiss
        self.onDragBegan = onDragBegan
        self.onDragEnded = onDragEnded
    }

    public var body: some View {
        Group {
            if let item = manager.activePeekItem {
                HStack(spacing: 10) {
                    ZStack {
                        if let img = thumbnail {
                            Image(nsImage: img)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fill)
                                .frame(width: 54, height: 54)
                                .clipped()
                        } else {
                            Color.primary.opacity(0.08)
                            Image(systemName: item.kind == .video ? "video.fill" : "photo")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.secondary)
                        }

                        NativeFileDragSourceView(
                            item: item,
                            thumbnailImage: thumbnail,
                            urlsProvider: { [item.url] },
                            onClick: { _ in },
                            onDoubleClick: { manager.openItem(item) },
                            onHoverChanged: { _ in },
                            onDragBegan: onDragBegan,
                            onDragMoved: { _ in },
                            onDragEnded: onDragEnded,
                            contextAction: NativeFileDragContextAction(
                                copy: { manager.copyItems([item]) },
                                copyPath: { manager.copyFilePath(item) },
                                runOCR: item.kind == .image ? { manager.runOCR(for: item) } : nil,
                                open: { manager.openItem(item) },
                                revealInFinder: { manager.revealInFinder([item]) },
                                togglePin: { manager.togglePin(for: item) },
                                isPinned: manager.isPinned(item),
                                trash: { manager.trashItems([item]) }
                            )
                        )
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
                    )

                    let ocrStatus = manager.ocrStatuses[item.id]
                    let isCopied = manager.copiedItemIDs.contains(item.id)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(peekTitle(for: ocrStatus, isCopied: isCopied))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(peekTitleColor(for: ocrStatus, isCopied: isCopied))
                            .lineLimit(1)

                        Text(ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(.secondary)

                        Text(peekSubtitle(for: ocrStatus, isCopied: isCopied))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(peekSubtitleColor(for: ocrStatus, isCopied: isCopied))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: 2)

                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            peekActionButton(
                                systemImage: isCopied ? "checkmark" : "doc.on.doc.fill",
                                tint: isCopied ? Color.green.opacity(0.22) : Color.primary.opacity(0.08),
                                foreground: isCopied ? .green : .primary,
                                help: appState.localized("shelf.action.copy")
                            ) {
                                manager.copyItems([item])
                            }

                            if item.kind == .image {
                                peekOCRButton(item: item, status: ocrStatus)
                            }
                        }

                        HStack(spacing: 4) {
                            peekActionButton(
                                systemImage: "rectangle.stack",
                                tint: Color.primary.opacity(0.08),
                                foreground: .primary,
                                help: appState.localized("shelf.peek.openShelf")
                            ) {
                                onOpenFullShelf()
                            }

                            peekActionButton(
                                systemImage: "xmark",
                                tint: Color.primary.opacity(0.08),
                                foreground: .primary,
                                help: appState.localized("shelf.action.close")
                            ) {
                                onDismiss()
                            }
                        }
                    }
                }
                .padding(10)
                .frame(
                    width: Defaults.ScreenshotShelf.edgePeekWidthPoints,
                    height: Defaults.ScreenshotShelf.edgePeekHeightPoints
                )
                .liquidGlass(cornerRadius: 16, tint: .cyan, specularIntensity: 1.1, causticOpacity: 0.20)
                .onHover { hovering in
                    onHoverChanged(hovering)
                }
                .task(id: item.id) {
                    thumbnail = nil
                    if let cgImg = await ScreenshotThumbnailCache.shared.thumbnailCGImage(
                        for: item,
                        maxPixelSize: Defaults.ScreenshotShelf.thumbnailMaxPixelSize
                    ), !Task.isCancelled {
                        thumbnail = NSImage(cgImage: cgImg, size: NSSize(width: cgImg.width, height: cgImg.height))
                    }
                }
            }
        }
        .macStashTheme(appState.resolvedColorScheme)
    }

    private func peekTitle(for status: ScreenshotShelfManager.OCRItemStatus?, isCopied: Bool) -> String {
        switch status {
        case .processing:
            return appState.localized("shelf.toast.ocrProcessing")
        case .succeeded(let charCount, _):
            return String(format: appState.localized("shelf.peek.ocrDone"), charCount)
        case .empty:
            return appState.localized("shelf.toast.ocrEmpty")
        case .failed:
            return appState.localized("shelf.toast.ocrFailed")
        case nil:
            return isCopied ? appState.localized("shelf.toast.copied") : appState.localized("shelf.peek.newCapture")
        }
    }

    private func peekTitleColor(for status: ScreenshotShelfManager.OCRItemStatus?, isCopied: Bool) -> Color {
        switch status {
        case .processing: return .cyan
        case .succeeded: return .green
        case .empty: return .orange
        case .failed: return .red
        case nil: return isCopied ? .green : .primary
        }
    }

    private func peekSubtitle(for status: ScreenshotShelfManager.OCRItemStatus?, isCopied: Bool) -> String {
        switch status {
        case .succeeded(_, let preview):
            return "\"\(preview)\""
        default:
            return isCopied ? appState.localized("shelf.toast.copied") : appState.localized("shelf.peek.dragHint")
        }
    }

    private func peekSubtitleColor(for status: ScreenshotShelfManager.OCRItemStatus?, isCopied: Bool) -> Color {
        switch status {
        case .succeeded: return .primary
        case .empty: return .orange
        case .failed: return .red
        default: return isCopied ? .green : .cyan
        }
    }

    private func peekOCRButton(item: ScreenshotMediaItem, status: ScreenshotShelfManager.OCRItemStatus?) -> some View {
        let tint: Color
        let fg: Color
        let symbol: String
        switch status {
        case .processing:
            tint = Color.cyan.opacity(0.24)
            fg = .cyan
            symbol = "text.viewfinder"
        case .succeeded:
            tint = Color.green.opacity(0.24)
            fg = .green
            symbol = "checkmark"
        case .empty:
            tint = Color.orange.opacity(0.24)
            fg = .orange
            symbol = "exclamationmark"
        case .failed:
            tint = Color.red.opacity(0.24)
            fg = .red
            symbol = "xmark"
        case nil:
            tint = Color.primary.opacity(0.08)
            fg = .primary
            symbol = "text.viewfinder"
        }

        return Button {
            manager.runOCR(for: item)
        } label: {
            ZStack {
                Circle().fill(tint)
                if status == .processing {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(fg)
                }
            }
            .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .disabled(status == .processing)
        .help(appState.localized("shelf.action.ocr"))
        .accessibilityLabel(appState.localized("shelf.action.ocr"))
    }

    private func peekActionButton(
        systemImage: String,
        tint: Color,
        foreground: Color,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(foreground)
                .frame(width: 24, height: 24)
                .background(Circle().fill(tint))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}
