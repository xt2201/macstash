import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacStashCore

public struct NativeFileDragContextAction {
    public let copy: () -> Void
    public let copyPath: () -> Void
    public let runOCR: (() -> Void)?
    public let open: () -> Void
    public let revealInFinder: () -> Void
    public let togglePin: () -> Void
    public let isPinned: Bool
    public let trash: () -> Void

    public init(
        copy: @escaping () -> Void,
        copyPath: @escaping () -> Void,
        runOCR: (() -> Void)?,
        open: @escaping () -> Void,
        revealInFinder: @escaping () -> Void,
        togglePin: @escaping () -> Void,
        isPinned: Bool,
        trash: @escaping () -> Void
    ) {
        self.copy = copy
        self.copyPath = copyPath
        self.runOCR = runOCR
        self.open = open
        self.revealInFinder = revealInFinder
        self.togglePin = togglePin
        self.isPinned = isPinned
        self.trash = trash
    }
}

public struct NativeFileDragSourceView: NSViewRepresentable {
    public let item: ScreenshotMediaItem
    public let thumbnailImage: NSImage?
    public let urlsProvider: () -> [URL]
    public let onClick: (NSEvent.ModifierFlags) -> Void
    public let onDoubleClick: () -> Void
    public let onHoverChanged: (Bool) -> Void
    public let onDragBegan: () -> Void
    public let onDragMoved: (NSPoint) -> Void
    public let onDragEnded: (Bool) -> Void
    public let contextAction: NativeFileDragContextAction

    public init(
        item: ScreenshotMediaItem,
        thumbnailImage: NSImage?,
        urlsProvider: @escaping () -> [URL],
        onClick: @escaping (NSEvent.ModifierFlags) -> Void,
        onDoubleClick: @escaping () -> Void,
        onHoverChanged: @escaping (Bool) -> Void,
        onDragBegan: @escaping () -> Void,
        onDragMoved: @escaping (NSPoint) -> Void,
        onDragEnded: @escaping (Bool) -> Void,
        contextAction: NativeFileDragContextAction
    ) {
        self.item = item
        self.thumbnailImage = thumbnailImage
        self.urlsProvider = urlsProvider
        self.onClick = onClick
        self.onDoubleClick = onDoubleClick
        self.onHoverChanged = onHoverChanged
        self.onDragBegan = onDragBegan
        self.onDragMoved = onDragMoved
        self.onDragEnded = onDragEnded
        self.contextAction = contextAction
    }

    public func makeNSView(context: Context) -> FileDragNSView {
        let view = FileDragNSView(frame: .zero)
        apply(to: view)
        return view
    }

    public func updateNSView(_ nsView: FileDragNSView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: FileDragNSView) {
        view.item = item
        view.thumbnailImage = thumbnailImage
        view.urlsProvider = urlsProvider
        view.onClick = onClick
        view.onDoubleClick = onDoubleClick
        view.onHoverChanged = onHoverChanged
        view.onDragBegan = onDragBegan
        view.onDragMoved = onDragMoved
        view.onDragEnded = onDragEnded
        view.contextAction = contextAction
    }
}

/// Lazy multi-representation pasteboard provider so dragging a single image supplies:
/// - `public.file-url` (Finder, Mail, AirDrop, Messages, Xcode)
/// - `public.png` (Slack, Discord, Chrome, Notion, Telegram web)
/// - `public.tiff` (legacy native macOS drop targets)
/// Bytes are only loaded/encoded on demand if the drop target actually requests them.
private final class ImageMultiRepDataProvider: NSObject, NSPasteboardItemDataProvider {
    private let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        if type == .fileURL {
            item.setString(fileURL.absoluteString, forType: .fileURL)
            return
        }

        if type == .png {
            if fileURL.pathExtension.lowercased() == "png",
               let directData = try? Data(contentsOf: fileURL) {
                item.setData(directData, forType: .png)
                return
            }
            if let nsImage = NSImage(contentsOf: fileURL),
               let tiff = nsImage.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                item.setData(png, forType: .png)
            }
            return
        }

        if type == .tiff {
            if let nsImage = NSImage(contentsOf: fileURL),
               let tiff = nsImage.tiffRepresentation {
                item.setData(tiff, forType: .tiff)
            }
        }
    }
}

@MainActor
public final class FileDragNSView: NSView, NSDraggingSource {
    private static let dragThresholdSquared: CGFloat = 16.0

    var item: ScreenshotMediaItem?
    var thumbnailImage: NSImage?
    var urlsProvider: (() -> [URL])?
    var onClick: ((NSEvent.ModifierFlags) -> Void)?
    var onDoubleClick: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onDragBegan: (() -> Void)?
    var onDragMoved: ((NSPoint) -> Void)?
    var onDragEnded: ((Bool) -> Void)?
    var contextAction: NativeFileDragContextAction?

    private var mouseDownLocation: NSPoint?
    private var didStartDrag: Bool = false
    private var trackingAreaRef: NSTrackingArea?
    private var activeProviders: [ImageMultiRepDataProvider] = []

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    public override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        onHoverChanged?(true)
    }

    public override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        onHoverChanged?(false)
    }

    public override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
        didStartDrag = false
        if event.clickCount == 2 {
            onDoubleClick?()
        }
    }

    public override func mouseUp(with event: NSEvent) {
        if !didStartDrag && mouseDownLocation != nil {
            onClick?(event.modifierFlags)
        }
        mouseDownLocation = nil
        didStartDrag = false
    }

    public override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let downLoc = mouseDownLocation else { return }
        let dx = event.locationInWindow.x - downLoc.x
        let dy = event.locationInWindow.y - downLoc.y
        guard (dx * dx + dy * dy) >= Self.dragThresholdSquared else { return }

        didStartDrag = true
        let localAnchor = convert(downLoc, from: nil)
        mouseDownLocation = nil

        let urls = urlsProvider?() ?? (item.map { [$0.url] } ?? [])
        guard !urls.isEmpty else { return }

        let dragPreview = makeDragPreviewImage(count: urls.count, primaryURL: urls[0])
        // Anchor preview directly around the cursor point so it never jumps at drag start
        let previewFrame = NSRect(
            x: localAnchor.x - dragPreview.size.width * 0.5,
            y: localAnchor.y - dragPreview.size.height * 0.5,
            width: dragPreview.size.width,
            height: dragPreview.size.height
        )

        activeProviders.removeAll()
        var draggingItems: [NSDraggingItem] = []

        if urls.count == 1, let singleURL = urls.first,
           ScreenshotShelfFilterPolicy.mediaKind(forFileName: singleURL.lastPathComponent) == .image {
            let pbItem = NSPasteboardItem()
            let provider = ImageMultiRepDataProvider(fileURL: singleURL)
            activeProviders.append(provider)
            pbItem.setDataProvider(provider, forTypes: [.fileURL, .png, .tiff])
            pbItem.setString(singleURL.absoluteString, forType: .fileURL)

            let dragItem = NSDraggingItem(pasteboardWriter: pbItem)
            dragItem.setDraggingFrame(previewFrame, contents: dragPreview)
            draggingItems.append(dragItem)
        } else {
            for (idx, url) in urls.enumerated() {
                let dragItem = NSDraggingItem(pasteboardWriter: url as NSURL)
                if idx == 0 {
                    dragItem.setDraggingFrame(previewFrame, contents: dragPreview)
                } else {
                    let offsetFrame = previewFrame.offsetBy(dx: CGFloat(min(idx, 4)) * 5, dy: -CGFloat(min(idx, 4)) * 4)
                    dragItem.setDraggingFrame(offsetFrame, contents: nil)
                }
                draggingItems.append(dragItem)
            }
        }

        let session = beginDraggingSession(with: draggingItems, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        session.draggingFormation = urls.count > 1 ? .pile : .none
    }

    public override func rightMouseDown(with event: NSEvent) {
        guard let action = contextAction else {
            super.rightMouseDown(with: event)
            return
        }
        let loc = LocalizationService.shared
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(makeMenuItem(title: loc.localized("shelf.action.copy"), symbol: "doc.on.doc", handler: action.copy))
        menu.addItem(makeMenuItem(title: loc.localized("shelf.action.copyPath"), symbol: "link", handler: action.copyPath))

        if let ocrHandler = action.runOCR {
            menu.addItem(makeMenuItem(title: loc.localized("shelf.action.ocr"), symbol: "text.viewfinder", handler: ocrHandler))
        }

        menu.addItem(.separator())
        menu.addItem(makeMenuItem(title: loc.localized("shelf.action.open"), symbol: "arrow.up.forward.app", handler: action.open))
        menu.addItem(makeMenuItem(title: loc.localized("shelf.action.revealFinder"), symbol: "folder", handler: action.revealInFinder))

        let shareItem = makeMenuItem(title: loc.localized("shelf.action.share"), symbol: "square.and.arrow.up") { [weak self] in
            guard let self else { return }
            let urls = self.urlsProvider?() ?? (self.item.map { [$0.url] } ?? [])
            guard !urls.isEmpty else { return }
            let picker = NSSharingServicePicker(items: urls)
            picker.show(relativeTo: self.bounds, of: self, preferredEdge: .minY)
        }
        menu.addItem(shareItem)

        let pinTitle = loc.localized(action.isPinned ? "shelf.action.unpinItem" : "shelf.action.pinItem")
        let pinSymbol = action.isPinned ? "pin.slash" : "pin"
        menu.addItem(makeMenuItem(title: pinTitle, symbol: pinSymbol, handler: action.togglePin))

        menu.addItem(.separator())
        menu.addItem(makeMenuItem(title: loc.localized("shelf.action.trash"), symbol: "trash", handler: action.trash))

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    private func makeMenuItem(title: String, symbol: String, handler: @escaping () -> Void) -> NSMenuItem {
        let menuItem = CallbackMenuItem(title: title, handler: handler)
        menuItem.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return menuItem
    }

    private func makeDragPreviewImage(count: Int, primaryURL: URL) -> NSImage {
        let size = NSSize(width: 96, height: 76)
        let baseImage = thumbnailImage ?? NSWorkspace.shared.icon(forFile: primaryURL.path)
        let composed = NSImage(size: size)
        composed.lockFocus()

        // Slight stacked back card when dragging multiple files
        if count > 1 {
            let backRect = NSRect(x: 8, y: 2, width: size.width - 14, height: size.height - 10)
            let backPath = NSBezierPath(roundedRect: backRect, xRadius: 10, yRadius: 10)
            NSColor.white.withAlphaComponent(0.35).setFill()
            backPath.fill()
        }

        let rect = NSRect(x: count > 1 ? 2 : 0, y: count > 1 ? 6 : 0, width: count > 1 ? size.width - 12 : size.width, height: count > 1 ? size.height - 10 : size.height)
        let path = NSBezierPath(roundedRect: rect, xRadius: 10, yRadius: 10)
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        baseImage.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.98)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.white.withAlphaComponent(0.45).setStroke()
        path.lineWidth = 1.2
        path.stroke()

        if count > 1 {
            let badgeRect = NSRect(x: size.width - 26, y: size.height - 22, width: 22, height: 20)
            NSColor.systemBlue.setFill()
            NSBezierPath(roundedRect: badgeRect, xRadius: 10, yRadius: 10).fill()
            let str = "\(count)" as NSString
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .bold),
                .foregroundColor: NSColor.white
            ]
            let textSize = str.size(withAttributes: attrs)
            let textOrigin = NSPoint(
                x: badgeRect.midX - textSize.width * 0.5,
                y: badgeRect.midY - textSize.height * 0.5
            )
            str.draw(at: textOrigin, withAttributes: attrs)
        }

        composed.unlockFocus()
        return composed
    }

    // MARK: - NSDraggingSource

    public func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        [.copy, .link, .generic]
    }

    public func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragBegan?()
    }

    public func draggingSession(_ session: NSDraggingSession, movedTo screenPoint: NSPoint) {
        onDragMoved?(screenPoint)
    }

    public func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        activeProviders.removeAll()
        onDragEnded?(operation != [])
    }
}

private final class CallbackMenuItem: NSMenuItem {
    private let callback: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.callback = handler
        super.init(title: title, action: #selector(invokeCallback), keyEquivalent: "")
        self.target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func invokeCallback() {
        callback()
    }
}
