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

                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.localized("shelf.peek.newCapture"))
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.primary)
                            .lineLimit(1)

                        Text(ScreenshotShelfFilterPolicy.formatFileSize(item.fileSizeBytes))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(.secondary)

                        Text(appState.localized("shelf.peek.dragHint"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.cyan)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 2)

                    VStack(spacing: 4) {
                        HStack(spacing: 4) {
                            peekActionButton(systemImage: "doc.on.doc.fill", help: appState.localized("shelf.action.copy")) {
                                manager.copyItems([item])
                            }

                            if item.kind == .image {
                                peekActionButton(systemImage: "text.viewfinder", help: appState.localized("shelf.action.ocr")) {
                                    manager.runOCR(for: item)
                                }
                            }
                        }

                        HStack(spacing: 4) {
                            peekActionButton(systemImage: "rectangle.stack", help: appState.localized("shelf.peek.openShelf")) {
                                onOpenFullShelf()
                            }

                            peekActionButton(systemImage: "xmark", help: appState.localized("shelf.action.close")) {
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

    private func peekActionButton(
        systemImage: String,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.primary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}
