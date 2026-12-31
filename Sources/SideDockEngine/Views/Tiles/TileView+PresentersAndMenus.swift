//
//  TileView.swift
//  MacStash
//
//  Generic tile wrapper. Picks a concrete content view based on the tile's
//  case and applies any chrome shared across all tile types (hover, etc).
//

import AppKit
import Combine
import OSLog
import QuickLookThumbnailing
import SwiftUI
import MacStashCore

@inline(__always)
private func L(_ key: String) -> String {
    LocalizationService.shared.localized(key)
}

struct TileTooltipView: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.callout.weight(.medium))
            .foregroundStyle(.primary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .fixedSize()
    }
}

struct TileTooltipPopoverPresenter: NSViewRepresentable {
    let title: String
    let isPresented: Bool
    let preferredEdge: NSRectEdge
    /// Changes whenever the anchor view's bounds change (e.g., magnification
    /// reshaping the tile under the cursor). Forces `updateNSView` to fire
    /// so the popover can resync `positioningRect` to the new bounds ,
    /// otherwise it stays pinned to the resting bounds captured at show
    /// time and ends up under the magnified icon.
    let repositionKey: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(title: title, preferredEdge: preferredEdge)
    }

    func makeNSView(context: Context) -> TooltipAnchorView {
        TooltipAnchorView()
    }

    func updateNSView(_ nsView: TooltipAnchorView, context: Context) {
        context.coordinator.update(title: title, preferredEdge: preferredEdge)

        if isPresented {
            context.coordinator.show(relativeTo: nsView)
        } else {
            context.coordinator.close()
        }
    }

    static func dismantleNSView(_ nsView: TooltipAnchorView, coordinator: Coordinator) {
        coordinator.close()
    }

    final class Coordinator {
        private let hostingController = NSHostingController(rootView: TileTooltipView(title: ""))
        private let popover = NSPopover()
        private var preferredEdge: NSRectEdge
        private var currentTitle: String
        private var lastAnchorRect: NSRect?

        init(title: String, preferredEdge: NSRectEdge) {
            self.preferredEdge = preferredEdge
            self.currentTitle = title
            hostingController.rootView = TileTooltipView(title: title)
            popover.contentViewController = hostingController
            popover.animates = false
            popover.behavior = .applicationDefined
            updateContentSize()
        }

        func update(title: String, preferredEdge: NSRectEdge) {
            self.preferredEdge = preferredEdge
            guard title != currentTitle else { return }
            currentTitle = title
            hostingController.rootView = TileTooltipView(title: title)
            updateContentSize()
            // NSPopover does not reliably recenter its pointer arrow when
            // contentSize changes on a live popover, leaving the arrow
            // offset from the (resized) bubble when the title width changes
            // (e.g. folder rename). Close so the next show() reopens with
            // the arrow correctly centered against the new bubble width.
            if popover.isShown {
                popover.close()
            }
        }

        func show(relativeTo view: NSView) {
            guard view.window != nil else { return }
            let anchorRect = anchorRect(in: view.bounds)
            if popover.isShown {
                if Self.shouldReposition(from: lastAnchorRect, to: anchorRect) {
                    lastAnchorRect = anchorRect
                    popover.positioningRect = anchorRect
                }
            } else {
                lastAnchorRect = anchorRect
                popover.show(relativeTo: anchorRect, of: view, preferredEdge: preferredEdge)
            }
        }

        func close() {
            lastAnchorRect = nil
            popover.performClose(nil)
        }

        private static func shouldReposition(from previous: NSRect?, to next: NSRect) -> Bool {
            guard let previous else { return true }
            return abs(previous.minX - next.minX) >= 2
                || abs(previous.minY - next.minY) >= 2
                || abs(previous.width - next.width) >= 2
                || abs(previous.height - next.height) >= 2
        }

        private func updateContentSize() {
            // sizeThatFits asks SwiftUI to measure the rootView for the given
            // proposed size and works whether or not the hosting view is in a
            // window. view.fittingSize is unreliable when the popover is
            // hidden (e.g. while the grid popover is open), so a rename in
            // that state would leave contentSize stale, and the next hover
            // would show a bubble whose width didn't match its arrow.
            let size = hostingController.sizeThatFits(
                in: NSSize(width: CGFloat.greatestFiniteMagnitude,
                           height: CGFloat.greatestFiniteMagnitude)
            )
            hostingController.preferredContentSize = size
            popover.contentSize = size
        }

        private func anchorRect(in bounds: NSRect) -> NSRect {
            switch preferredEdge {
            case .minX:
                NSRect(x: bounds.minX, y: bounds.midY - 0.5, width: 1, height: 1)
            case .maxX:
                NSRect(x: bounds.maxX - 1, y: bounds.midY - 0.5, width: 1, height: 1)
            case .minY:
                NSRect(x: bounds.midX - 0.5, y: bounds.minY, width: 1, height: 1)
            case .maxY:
                NSRect(x: bounds.midX - 0.5, y: bounds.maxY - 1, width: 1, height: 1)
            @unknown default:
                NSRect(x: bounds.midX - 0.5, y: bounds.maxY - 1, width: 1, height: 1)
            }
        }
    }
}

final class TileFrameBox {
    var rect: CGRect = .zero
}

final class TooltipAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

struct FolderListMenuPresenter: NSViewRepresentable {
    let tile: FolderTile
    @Binding var isPresented: Bool
    let preferredEdge: NSRectEdge

    func makeCoordinator() -> Coordinator {
        Coordinator(tile: tile, isPresented: $isPresented, preferredEdge: preferredEdge)
    }

    func makeNSView(context: Context) -> FolderListMenuAnchorView {
        FolderListMenuAnchorView()
    }

    func updateNSView(_ nsView: FolderListMenuAnchorView, context: Context) {
        context.coordinator.update(tile: tile, isPresented: $isPresented, preferredEdge: preferredEdge)

        if isPresented {
            DispatchQueue.main.async {
                context.coordinator.show(relativeTo: nsView)
            }
        } else {
            context.coordinator.close()
        }
    }

    static func dismantleNSView(_ nsView: FolderListMenuAnchorView, coordinator: Coordinator) {
        coordinator.close()
    }

    final class Coordinator: NSObject, NSMenuDelegate {
        /// Estimated height (pt) per NSMenuItem row that carries a 16x16 image
        /// + single-line title. Used to derive how many items fit in the
        /// menu's screen before macOS would force scroll arrows.
        private static let menuRowHeight: CGFloat = 22
        /// Vertical padding reserved for: menu top/bottom inset, the
        /// "Open in Finder" item + separator, the "Show More" item itself.
        private static let reservedMenuChrome: CGFloat = 72
        /// Hard floor so we never collapse the menu absurdly small even on
        /// a tiny external display.
        private static let minimumInlineItemLimit: Int = 20
        /// Extra rows shaved off the fits-on-screen count so the menu
        /// doesn't kiss the screen edge — keeps the "Show More" item
        /// comfortably above the bottom of the visible area.
        private static let inlineItemSafetyMargin: Int = 5

        private var tile: FolderTile
        private var isPresented: Binding<Bool>
        private var preferredEdge: NSRectEdge
        private weak var anchorView: NSView?
        private var isShowing = false
        private var isInterruptingAutohide = false
        private var folderURLByMenuID: [ObjectIdentifier: URL] = [:]
        private var inlineItemLimit: Int = 60

        init(tile: FolderTile, isPresented: Binding<Bool>, preferredEdge: NSRectEdge) {
            self.tile = tile
            self.isPresented = isPresented
            self.preferredEdge = preferredEdge
            super.init()
        }

        func update(tile: FolderTile, isPresented: Binding<Bool>, preferredEdge: NSRectEdge) {
            self.tile = tile
            self.isPresented = isPresented
            self.preferredEdge = preferredEdge
        }

        func show(relativeTo view: NSView) {
            guard view.window != nil, !isShowing else { return }

            anchorView = view
            isShowing = true
            beginAutohideInterruption(for: view)
            folderURLByMenuID.removeAll()
            inlineItemLimit = Self.computeInlineItemLimit(
                for: view.window?.screen ?? NSScreen.main,
                dockWindowFrame: view.window?.frame
            )
            let menu = buildMenu(for: tile.url, title: tile.displayName)
            popUp(menu: menu, in: view)
            endAutohideInterruption()
            isShowing = false

            DispatchQueue.main.async { [isPresented] in
                guard isPresented.wrappedValue else { return }
                isPresented.wrappedValue = false
            }
        }

        func close() {
            endAutohideInterruption()
            isShowing = false
            folderURLByMenuID.removeAll()
        }

        private func buildMenu(for folderURL: URL, title: String) -> NSMenu {
            let menu = NSMenu(title: title)
            populate(menu: menu, for: folderURL)
            return menu
        }

        private func populate(menu: NSMenu, for folderURL: URL) {
            menu.removeAllItems()

            switch FolderAccessService.shared.snapshot(of: folderURL) {
            case .loaded(let itemURLs):
                let sortedItemURLs = FolderAccessService.shared.sortedItems(in: itemURLs, sortMode: tile.sortMode)
                if sortedItemURLs.isEmpty {
                    let emptyItem = NSMenuItem(title: "No visible items", action: nil, keyEquivalent: "")
                    emptyItem.isEnabled = false
                    menu.addItem(emptyItem)
                } else if sortedItemURLs.count > inlineItemLimit {
                    for itemURL in sortedItemURLs.prefix(inlineItemLimit) {
                        menu.addItem(menuItem(for: itemURL))
                    }
                    let overflowCount = sortedItemURLs.count - inlineItemLimit
                    let showMoreItem = NSMenuItem(title: "Show More (\(overflowCount))", action: nil, keyEquivalent: "")
                    let overflowMenu = NSMenu(title: showMoreItem.title)
                    for itemURL in sortedItemURLs.dropFirst(inlineItemLimit) {
                        overflowMenu.addItem(menuItem(for: itemURL))
                    }
                    showMoreItem.submenu = overflowMenu
                    menu.addItem(showMoreItem)
                } else {
                    for itemURL in sortedItemURLs {
                        menu.addItem(menuItem(for: itemURL))
                    }
                }
            case .unreadable:
                let unreadableItem = NSMenuItem(title: "Can't read folder contents", action: nil, keyEquivalent: "")
                unreadableItem.isEnabled = false
                menu.addItem(unreadableItem)
            }

            if !menu.items.isEmpty {
                menu.addItem(.separator())
            }

            let openInFinderItem = NSMenuItem(title: "Open in Finder", action: #selector(openInFinder(_:)), keyEquivalent: "")
            openInFinderItem.target = self
            openInFinderItem.representedObject = folderURL
            menu.addItem(openInFinderItem)
        }

        private func menuItem(for itemURL: URL) -> NSMenuItem {
            let item = NSMenuItem(title: displayName(for: itemURL), action: nil, keyEquivalent: "")
            item.image = listMenuIcon(for: itemURL)

            if isNavigableFolder(itemURL) {
                let submenu = NSMenu(title: item.title)
                submenu.delegate = self
                folderURLByMenuID[ObjectIdentifier(submenu)] = itemURL
                item.submenu = submenu
            } else {
                item.action = #selector(openFile(_:))
                item.target = self
                item.representedObject = itemURL
            }

            return item
        }

        private static func computeInlineItemLimit(for screen: NSScreen?, dockWindowFrame: CGRect?) -> Int {
            let visibleHeight = screen?.visibleFrame.height ?? 800
            // Only subtract dock chrome when dock is horizontal (top/bottom) —
            // a vertical dock spans the screen's height and doesn't shrink
            // the menu's vertical headroom.
            let dockChromeHeight: CGFloat = {
                guard let dockWindowFrame else { return 0 }
                return dockWindowFrame.width > dockWindowFrame.height ? dockWindowFrame.height : 0
            }()
            let usableHeight = max(0, visibleHeight - reservedMenuChrome - dockChromeHeight)
            let fittedCount = Int((usableHeight / menuRowHeight).rounded(.down))
            return max(minimumInlineItemLimit, fittedCount - inlineItemSafetyMargin)
        }

        private func listMenuIcon(for itemURL: URL) -> NSImage {
            let icon = IconCacheService.shared.previewIcon(forFileURL: itemURL).copy() as? NSImage
                ?? IconCacheService.shared.previewIcon(forFileURL: itemURL)
            icon.size = NSSize(width: 16, height: 16)
            return icon
        }

        @objc private func openFile(_ sender: NSMenuItem) {
            guard let url = sender.representedObject as? URL else { return }
            _ = NSWorkspace.shared.open(url)
        }

        @objc private func openInFinder(_ sender: NSMenuItem) {
            guard let url = sender.representedObject as? URL else { return }
            Task {
                _ = await AppleScriptService.shared.openFinderWindow(for: url)
            }
        }

        private func displayName(for itemURL: URL) -> String {
            (try? itemURL.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? itemURL.lastPathComponent
        }

        private func isNavigableFolder(_ itemURL: URL) -> Bool {
            let values = try? itemURL.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return values?.isDirectory == true && values?.isPackage != true
        }

        func menuNeedsUpdate(_ menu: NSMenu) {
            guard let folderURL = folderURLByMenuID[ObjectIdentifier(menu)] else { return }
            populate(menu: menu, for: folderURL)
        }

        private func popUp(menu: NSMenu, in view: NSView) {
            let selector = NSSelectorFromString("_popUpMenuRelativeToRect:inView:preferredEdge:")
            if menu.responds(to: selector) {
                typealias Fn = @convention(c) (NSMenu, Selector, NSRect, NSView?, NSRectEdge) -> Void
                let imp = menu.method(for: selector)
                let fn = unsafeBitCast(imp, to: Fn.self)
                fn(menu, selector, view.bounds, view, preferredEdge)
                return
            }

            menu.update()
            let anchorRect = view.bounds
            let anchor: NSPoint
            switch preferredEdge {
            case .minX:
                anchor = NSPoint(x: anchorRect.minX, y: anchorRect.midY)
            case .maxX:
                anchor = NSPoint(x: anchorRect.maxX, y: anchorRect.midY)
            case .minY:
                anchor = NSPoint(x: anchorRect.midX - menu.size.width / 2, y: anchorRect.minY)
            case .maxY:
                anchor = NSPoint(x: anchorRect.midX - menu.size.width / 2, y: anchorRect.maxY)
            @unknown default:
                anchor = NSPoint(x: anchorRect.midX - menu.size.width / 2, y: anchorRect.maxY)
            }

            menu.popUp(positioning: nil, at: anchor, in: view)
        }

        private func beginAutohideInterruption(for view: NSView) {
            guard !isInterruptingAutohide else { return }
            (view.window as? MainWindow)?.beginInteraction()
            isInterruptingAutohide = true
        }

        private func endAutohideInterruption() {
            guard isInterruptingAutohide else { return }
            (anchorView?.window as? MainWindow)?.endInteraction()
            isInterruptingAutohide = false
        }
    }
}

final class FolderListMenuAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

struct FolderPopoverPresenter: NSViewRepresentable {
    let tile: FolderTile
    let initialSnapshot: FolderContentsSnapshot
    @Binding var isPresented: Bool
    let preferredEdge: NSRectEdge

    func makeCoordinator() -> Coordinator {
        Coordinator(
            tile: tile,
            initialSnapshot: initialSnapshot,
            isPresented: $isPresented,
            preferredEdge: preferredEdge
        )
    }

    func makeNSView(context: Context) -> FolderPopoverAnchorView {
        FolderPopoverAnchorView()
    }

    func updateNSView(_ nsView: FolderPopoverAnchorView, context: Context) {
        context.coordinator.update(
            tile: tile,
            initialSnapshot: initialSnapshot,
            isPresented: $isPresented,
            preferredEdge: preferredEdge
        )

        if isPresented {
            context.coordinator.show(relativeTo: nsView)
        } else {
            context.coordinator.close()
        }
    }

    static func dismantleNSView(_ nsView: FolderPopoverAnchorView, coordinator: Coordinator) {
        coordinator.close()
    }

    final class Coordinator: NSObject, NSPopoverDelegate {
        private let popover = NSPopover()
        private let hostingController = NSHostingController(
            rootView: FolderPopoverView(
                tile: FolderTile(
                    url: URL(fileURLWithPath: "/"),
                    displayName: "",
                    displayMode: .contents,
                    contentViewMode: .grid
                ),
                initialSnapshot: .loaded([]),
                isPresented: .constant(false)
            )
        )
        private var isPresented: Binding<Bool>
        private var preferredEdge: NSRectEdge
        private var lastContentSize = NSSize(width: 320, height: 240)
        private weak var anchorView: NSView?
        private var isInterruptingAutohide = false
        private var globalClickMonitor: Any?
        private var localClickMonitor: Any?
        private var dragEndSubscription: AnyCancellable?

        init(
            tile: FolderTile,
            initialSnapshot: FolderContentsSnapshot,
            isPresented: Binding<Bool>,
            preferredEdge: NSRectEdge
        ) {
            self.isPresented = isPresented
            self.preferredEdge = preferredEdge
            super.init()
            popover.contentViewController = hostingController
            popover.animates = true
            popover.behavior = .transient
            popover.delegate = self
            update(
                tile: tile,
                initialSnapshot: initialSnapshot,
                isPresented: isPresented,
                preferredEdge: preferredEdge
            )
        }

        func update(
            tile: FolderTile,
            initialSnapshot: FolderContentsSnapshot,
            isPresented: Binding<Bool>,
            preferredEdge: NSRectEdge
        ) {
            self.isPresented = isPresented
            self.preferredEdge = preferredEdge
            hostingController.rootView = FolderPopoverView(
                tile: tile,
                initialSnapshot: initialSnapshot,
                isPresented: isPresented,
                onPopoverSizeChange: { [weak self] size in
                    self?.updateContentSize(size)
                }
            )
        }

        func show(relativeTo view: NSView) {
            guard view.window != nil, !popover.isShown else { return }
            anchorView = view
            beginAutohideInterruption(for: view)
            updateContentSize(lastContentSize)
            popover.show(relativeTo: anchorRect(in: view.bounds), of: view, preferredEdge: preferredEdge)
            installClickAwayMonitors()
            installDragEndSubscriptionIfNeeded()
        }

        func close() {
            removeClickAwayMonitors()
            cancelDragEndSubscription()
            endAutohideInterruption()
            popover.performClose(nil)
        }

        func popoverDidClose(_ notification: Notification) {
            removeClickAwayMonitors()
            cancelDragEndSubscription()
            endAutohideInterruption()
            guard isPresented.wrappedValue else { return }
            DispatchQueue.main.async { [isPresented] in
                isPresented.wrappedValue = false
            }
        }

        /// Mirrors AppFolderPopoverPresenter: when the popover opens during
        /// an active drag, watch DockDragService so the popover closes when
        /// the drag ends, drop on us, drop elsewhere, or cancel.
        private func installDragEndSubscriptionIfNeeded() {
            cancelDragEndSubscription()
            guard DockDragService.shared.kind != nil else { return }
            dragEndSubscription = DockDragService.shared.$kind
                .dropFirst()
                .receive(on: DispatchQueue.main)
                .sink { [weak self] kind in
                    guard kind == nil else { return }
                    self?.dismissAfterDragEnd()
                }
        }

        private func cancelDragEndSubscription() {
            dragEndSubscription?.cancel()
            dragEndSubscription = nil
        }

        private func dismissAfterDragEnd() {
            cancelDragEndSubscription()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self, isPresented] in
                guard let self else { return }
                if isPresented.wrappedValue {
                    self.popover.performClose(nil)
                    isPresented.wrappedValue = false
                }
            }
        }

        private func installClickAwayMonitors() {
            removeClickAwayMonitors()
            let mask: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
                self?.dismissForClickAway()
            }
            localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                guard let self else { return event }
                let popoverWindow = self.popover.contentViewController?.view.window
                if event.window !== popoverWindow {
                    self.dismissForClickAway()
                }
                return event
            }
        }

        private func removeClickAwayMonitors() {
            if let monitor = globalClickMonitor {
                NSEvent.removeMonitor(monitor)
                globalClickMonitor = nil
            }
            if let monitor = localClickMonitor {
                NSEvent.removeMonitor(monitor)
                localClickMonitor = nil
            }
        }

        private func dismissForClickAway() {
            removeClickAwayMonitors()
            DispatchQueue.main.async { [weak self, isPresented] in
                self?.popover.performClose(nil)
                if isPresented.wrappedValue {
                    isPresented.wrappedValue = false
                }
            }
        }

        private func beginAutohideInterruption(for view: NSView) {
            guard !isInterruptingAutohide else { return }
            (view.window as? MainWindow)?.beginInteraction()
            isInterruptingAutohide = true
        }

        private func endAutohideInterruption() {
            guard isInterruptingAutohide else { return }
            (anchorView?.window as? MainWindow)?.endInteraction()
            isInterruptingAutohide = false
        }

        private func updateContentSize(_ size: CGSize) {
            let contentSize = NSSize(width: size.width, height: size.height)
            guard contentSize.width > 0, contentSize.height > 0 else { return }
            lastContentSize = contentSize
            hostingController.preferredContentSize = contentSize
            popover.contentSize = contentSize
        }

        private func anchorRect(in bounds: NSRect) -> NSRect {
            switch preferredEdge {
            case .minX:
                NSRect(x: bounds.minX, y: bounds.midY - 0.5, width: 1, height: 1)
            case .maxX:
                NSRect(x: bounds.maxX - 1, y: bounds.midY - 0.5, width: 1, height: 1)
            case .minY:
                NSRect(x: bounds.midX - 0.5, y: bounds.minY, width: 1, height: 1)
            case .maxY:
                NSRect(x: bounds.midX - 0.5, y: bounds.maxY - 1, width: 1, height: 1)
            @unknown default:
                NSRect(x: bounds.midX - 0.5, y: bounds.maxY - 1, width: 1, height: 1)
            }
        }
    }
}

final class FolderPopoverAnchorView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }
}

func folderNavigationContextActions(for folderURL: URL) -> [ContextAction] {
    let snapshot = FolderAccessService.shared.snapshot(of: folderURL)
    guard case .loaded(let items) = snapshot else {
        return [.action(L("Can't read folder")) {}]
    }

    let sortedItems = FolderAccessService.shared.sortedItems(in: items, sortMode: .name)

    var actions: [ContextAction] = sortedItems.map { url in
        let resources = try? url.resourceValues(forKeys: [
            .localizedNameKey,
            .isDirectoryKey,
            .isPackageKey
        ])
        let displayName = resources?.localizedName ?? url.lastPathComponent
        let isNavigableFolder = (resources?.isDirectory == true) && (resources?.isPackage != true)
        let icon = IconCacheService.shared.icon(forFileURL: url)

        if isNavigableFolder {
            return .lazySubmenu(displayName, image: icon) {
                folderNavigationContextActions(for: url)
            }
        }

        return .lazySubmenu(displayName, image: icon) {
            fileContextActions(for: url)
        }
    }

    if !actions.isEmpty {
        actions.append(.divider)
    }
    actions.append(.action(L("Open in Finder"), image: contextMenuSymbol("folder")) {
        Task {
            _ = await AppleScriptService.shared.openFinderWindow(for: folderURL)
        }
    })

    return actions
}

func fileContextActions(for url: URL) -> [ContextAction] {
    [
        .customView(FilePreviewMenuItemView(url: url)),
        .divider,
        .action(L("Open"), image: contextMenuSymbol("arrow.up.forward.app")) {
            NSWorkspace.shared.open(url)
        },
        .lazySubmenu(L("Open With"), image: contextMenuSymbol("app.badge")) {
            openWithApplicationActions(for: url)
        },
        .action(L("Reveal in Finder"), image: contextMenuSymbol("folder")) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        },
        .divider,
        .action(L("Copy"), image: contextMenuSymbol("doc.on.doc")) {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([url as NSURL])
        },
        .lazySubmenu(L("Share"), image: contextMenuSymbol("square.and.arrow.up")) {
            shareApplicationActions(for: url)
        },
        .divider,
        .action(
            "Move to Trash",
            image: contextMenuSymbol("trash"),
            isDestructive: true
        ) {
            try? FileManager.default.trashItem(at: url, resultingItemURL: nil)
        }
    ]
}

@MainActor
func recentFilesContextActions() -> [ContextAction] {
    let urls = RecentFilesService.shared.recentURLs
    Logger(subsystem: "com.macstash.app", category: "RecentFiles")
        .info("menu requested urls.count=\(urls.count, privacy: .public)")
    guard !urls.isEmpty else { return [] }

    let visibleLimit = 10
    let visible = urls.prefix(visibleLimit)
    let overflow = Array(urls.dropFirst(visibleLimit))

    var actions: [ContextAction] = visible.map(recentFileContextAction)

    if !overflow.isEmpty {
        actions.append(.lazySubmenu(L("More"), image: contextMenuSymbol("ellipsis")) {
            overflow.map(recentFileContextAction)
        })
    }

    return actions
}

@MainActor
func recentFileContextAction(for url: URL) -> ContextAction {
    let displayName = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName)
        ?? url.lastPathComponent
    let icon = IconCacheService.shared.icon(forFileURL: url)
    return .lazySubmenu(displayName, image: icon) {
        fileContextActions(for: url)
    }
}

func contextMenuSymbol(_ name: String) -> NSImage? {
    NSImage(systemSymbolName: name, accessibilityDescription: nil)
}

/// Inserts a "running windows" section into a catalog-driven app menu.
/// Each window becomes a top-level action that focuses the window when
/// chosen. Inserted before any "Options" submenu, falling back to the end
/// when none is present. Called from both the dock tile path and the app
/// folder grid path so menus stay in sync.
func injectingAppWindowActions(
    _ windows: [AppWindow],
    into actions: [ContextAction]
) -> [ContextAction] {
    guard !windows.isEmpty else { return actions }

    let windowActions = windows.map { window in
        ContextAction.action(appWindowMenuTitle(for: window)) {
            _ = WorkspaceService.shared.focus(window: window)
        }
    }

    var result = windowActions
    if !actions.isEmpty {
        result.append(.divider)
        result.append(contentsOf: actions)
    }

    while result.first?.kind == .divider {
        result.removeFirst()
    }

    while result.last?.kind == .divider {
        result.removeLast()
    }

    return result.enumerated().compactMap { index, action in
        if action.kind == .divider,
           index > 0,
           result[index - 1].kind == .divider {
            return nil
        }

        return action
    }
}

func appWindowMenuTitle(for window: AppWindow) -> String {
    guard window.isMinimized else {
        return window.windowTitle
    }

    return "\(window.windowTitle) (Minimized)"
}

func openWithApplicationActions(for url: URL) -> [ContextAction] {
    let appURLs = NSWorkspace.shared.urlsForApplications(toOpen: url)
    guard !appURLs.isEmpty else {
        return [.action(L("No Applications Available")) {}]
    }

    return appURLs.map { appURL in
        let appName = (try? appURL.resourceValues(forKeys: [.localizedNameKey]).localizedName)
            ?? appURL.deletingPathExtension().lastPathComponent
        let icon = IconCacheService.shared.icon(forFileURL: appURL)
        return .action(appName, image: icon) {
            let configuration = NSWorkspace.OpenConfiguration()
            NSWorkspace.shared.open(
                [url],
                withApplicationAt: appURL,
                configuration: configuration,
                completionHandler: nil
            )
        }
    }
}

func shareApplicationActions(for url: URL) -> [ContextAction] {
    let services = NSSharingService.sharingServices(forItems: [url])
    guard !services.isEmpty else {
        return [.action(L("No Sharing Options")) {}]
    }

    return services.map { service in
        .action(service.title, image: service.image) {
            service.perform(withItems: [url])
        }
    }
}

final class FilePreviewMenuItemView: NSView, NSDraggingSource {
    private static let viewSize = CGSize(width: 240, height: 160)
    private static let dragThresholdSquared: CGFloat = 16

    private let imageView: NSImageView
    private let url: URL
    private var mouseDownLocation: NSPoint?

    init(url: URL) {
        self.url = url
        let frame = NSRect(origin: .zero, size: Self.viewSize)
        let inset = NSRect(
            x: 12,
            y: 8,
            width: frame.width - 24,
            height: frame.height - 16
        )

        let imageView = NSImageView(frame: inset)
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.imageAlignment = .alignCenter
        imageView.image = IconCacheService.shared.previewIcon(forFileURL: url)
        imageView.autoresizingMask = [.width, .height]
        self.imageView = imageView

        super.init(frame: frame)
        addSubview(imageView)
        loadPreview(for: url)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownLocation = event.locationInWindow
    }

    override func mouseDragged(with event: NSEvent) {
        guard let downLocation = mouseDownLocation else { return }
        let dx = event.locationInWindow.x - downLocation.x
        let dy = event.locationInWindow.y - downLocation.y
        guard (dx * dx + dy * dy) >= Self.dragThresholdSquared else { return }
        mouseDownLocation = nil

        let draggingItem = NSDraggingItem(pasteboardWriter: url as NSURL)
        let dragImage = imageView.image ?? IconCacheService.shared.icon(forFileURL: url)
        draggingItem.setDraggingFrame(imageView.frame, contents: dragImage)

        beginDraggingSession(with: [draggingItem], event: event, source: self)
        enclosingMenuItem?.menu?.cancelTracking()
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        [.copy, .link, .generic]
    }

    private func loadPreview(for url: URL) {
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: Self.viewSize,
            scale: scale,
            representationTypes: .all
        )

        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] thumbnail, _ in
            guard let nsImage = thumbnail?.nsImage else { return }
            let cgImage = thumbnail?.cgImage
            let size = nsImage.size
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let cgImage {
                    self.imageView.image = NSImage(cgImage: cgImage, size: size)
                }
            }
        }
    }
}

