import AppKit
import SwiftUI
import MacStashCore

@MainActor
public final class ScreenshotShelfPanelController {
    public static let shared = ScreenshotShelfPanelController()

    let manager = ScreenshotShelfManager.shared
    let appState = AppState.shared

    private var shelfPanel: MacStashInteractivePanel?
    private var previewPanel: MacStashInteractivePanel?
    private var edgePeekPanel: MacStashInteractivePanel?

    private var hoverPreviewWorkItem: DispatchWorkItem?
    private var previewHideWorkItem: DispatchWorkItem?
    private var pendingHoverItem: ScreenshotMediaItem?
    private var isPreviewPanelHovered: Bool = false
    private var edgePeekTimer: Timer?
    private var edgePeekDeadlineUptime: TimeInterval = 0
    private var edgePeekRemainingOnPause: TimeInterval = 0
    private var isEdgePeekHovered: Bool = false

    private init() {
        manager.onNewCaptureDetected = { [weak self] item in
            self?.showEdgePeek(item: item)
        }
        manager.onOCRCompleted = { [weak self] itemID in
            self?.extendEdgePeekIfShowing(for: itemID)
        }
    }

    public var isPresented: Bool {
        manager.isPresented
    }

    public func toggleAtCursor() {
        if manager.isPresented {
            dismissShelf(force: true)
        } else {
            showAtCursor()
        }
    }

    public func showAtCursor() {
        guard appState.settings.isScreenshotShelfEnabled,
              appState.settings.screenshotShelfConfig.isEnabled else {
            return
        }

        dismissEdgePeek()
        manager.prepareForPresentation()

        let mouse = NSEvent.mouseLocation
        let screen = screenContaining(point: mouse)
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = currentShelfSize()
        let origin = ScreenshotShelfGeometry.clampedShelfOrigin(
            anchorPoint: mouse,
            panelSize: size,
            visibleFrame: vis
        )
        let rect = NSRect(origin: origin, size: size)

        ensureShelfPanel(initialRect: rect)
        shelfPanel?.alphaValue = 1.0
        shelfPanel?.ignoresMouseEvents = false
        shelfPanel?.setFrame(rect, display: true)
        shelfPanel?.orderFrontRegardless()

        manager.isPresented = true
        if manager.focusedIndex == nil && !manager.filteredItems.isEmpty {
            manager.focusedIndex = 0
        }
        HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
    }

    public func dismissShelf(force: Bool = false) {
        if manager.isPinnedOpen && !force {
            return
        }
        cancelHoverPreview()
        hidePreviewPanel()
        shelfPanel?.orderOut(nil)
        shelfPanel?.ignoresMouseEvents = true
        shelfPanel?.alphaValue = 1.0
        manager.isPresented = false
        manager.isPinnedOpen = false
        manager.isDraggingOut = false
        manager.hoveredItem = nil
    }

    public func showEdgePeek(item: ScreenshotMediaItem) {
        guard appState.settings.isScreenshotShelfEnabled,
              appState.settings.screenshotShelfConfig.isEnabled,
              appState.settings.screenshotShelfConfig.autoPeekOnNewCapture,
              !manager.isPresented else {
            return
        }

        let mouse = NSEvent.mouseLocation
        let screen = screenContaining(point: mouse) ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = CGSize(
            width: Defaults.ScreenshotShelf.edgePeekWidthPoints,
            height: Defaults.ScreenshotShelf.edgePeekHeightPoints
        )
        let rect = ScreenshotShelfGeometry.edgePeekFrame(
            edge: appState.settings.screenshotShelfConfig.autoPeekEdge,
            panelSize: size,
            visibleFrame: vis
        )

        manager.activePeekItem = item
        ensureEdgePeekPanel(initialRect: rect)
        edgePeekPanel?.alphaValue = 1.0
        edgePeekPanel?.ignoresMouseEvents = false
        edgePeekPanel?.setFrame(rect, display: true)
        edgePeekPanel?.orderFrontRegardless()

        isEdgePeekHovered = false
        startEdgePeekTimer(duration: appState.settings.screenshotShelfConfig.autoPeekDurationSeconds)
    }

    public func dismissEdgePeek() {
        stopEdgePeekTimer()
        edgePeekPanel?.orderOut(nil)
        edgePeekPanel?.ignoresMouseEvents = true
        manager.activePeekItem = nil
        isEdgePeekHovered = false
    }

    public func containsScreenPoint(_ point: NSPoint) -> Bool {
        if let shelfFrame = shelfPanel?.frame, shelfPanel?.isVisible == true,
           CornerGeometry.rectContains(shelfFrame, point) {
            return true
        }
        if let previewFrame = previewPanel?.frame, previewPanel?.isVisible == true,
           CornerGeometry.rectContains(previewFrame, point) {
            return true
        }
        return false
    }

    // MARK: - Panel Construction & Layout

    private func currentShelfSize() -> CGSize {
        let h = (manager.layoutMode == .grid)
            ? Defaults.ScreenshotShelf.gridHeightPoints
            : Defaults.ScreenshotShelf.filmstripHeightPoints
        return CGSize(width: Defaults.ScreenshotShelf.filmstripWidthPoints, height: h)
    }

    private func ensureShelfPanel(initialRect: NSRect) {
        if shelfPanel != nil { return }
        let panel = MacStashInteractivePanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowsKeyWindow = false

        let rootView = ScreenshotShelfView(
            appState: appState,
            manager: manager,
            onClose: { [weak self] in
                self?.dismissShelf(force: true)
            },
            onLayoutChanged: { [weak self] _ in
                self?.resizeShelfPanelInPlace()
            },
            onHoverItemChanged: { [weak self] item, hovering in
                self?.handleItemHoverChanged(item: item, hovering: hovering)
            },
            onDragBegan: { [weak self] in
                self?.manager.isDraggingOut = true
                self?.cancelHoverPreview()
                self?.hidePreviewPanel()
            },
            onDragMoved: { [weak self] screenPoint in
                self?.handleDragMoved(screenPoint: screenPoint)
            },
            onDragEnded: { [weak self] completed in
                self?.handleDragEnded(didComplete: completed, fromEdgePeek: false)
            }
        )
        panel.contentView = InteractiveHostingView(rootView: rootView)
        shelfPanel = panel
    }

    private func resizeShelfPanelInPlace() {
        guard let panel = shelfPanel else { return }
        let oldFrame = panel.frame
        let newSize = currentShelfSize()
        let screen = screenContaining(point: CGPoint(x: oldFrame.midX, y: oldFrame.midY)) ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = ScreenshotShelfGeometry.clampedShelfOrigin(
            anchorPoint: CGPoint(x: oldFrame.midX, y: oldFrame.maxY + 16),
            panelSize: newSize,
            visibleFrame: vis
        )
        panel.setFrame(NSRect(origin: origin, size: newSize), display: true, animate: true)
    }

    private func ensurePreviewPanel(initialRect: NSRect) {
        if previewPanel != nil { return }
        let panel = MacStashInteractivePanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowsKeyWindow = false
        let view = PreviewPanelRootWrapper(appState: appState, manager: manager)
        panel.contentView = InteractiveHostingView(rootView: view)
        previewPanel = panel
    }

    private func ensureEdgePeekPanel(initialRect: NSRect) {
        if edgePeekPanel != nil { return }
        let panel = MacStashInteractivePanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.allowsKeyWindow = false
        let rootView = ScreenshotEdgePeekView(
            appState: appState,
            manager: manager,
            onHoverChanged: { [weak self] hovering in
                self?.setEdgePeekHovered(hovering)
            },
            onOpenFullShelf: { [weak self] in
                self?.dismissEdgePeek()
                self?.showAtCursor()
            },
            onDismiss: { [weak self] in
                self?.dismissEdgePeek()
            },
            onDragBegan: { [weak self] in
                self?.setEdgePeekHovered(true)
            },
            onDragEnded: { [weak self] completed in
                self?.handleDragEnded(didComplete: completed, fromEdgePeek: true)
            }
        )
        panel.contentView = InteractiveHostingView(rootView: rootView)
        edgePeekPanel = panel
    }

    // MARK: - Hover Preview & Drag Visual Helpers

    public func setPreviewPanelHovered(_ hovering: Bool) {
        isPreviewPanelHovered = hovering
        if hovering {
            previewHideWorkItem?.cancel()
            previewHideWorkItem = nil
        } else {
            schedulePreviewHide(delay: 0.22)
        }
    }

    private func schedulePreviewHide(delay: TimeInterval) {
        previewHideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, !self.isPreviewPanelHovered else { return }
                self.hidePreviewPanel()
            }
        }
        previewHideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func handleItemHoverChanged(item: ScreenshotMediaItem, hovering: Bool) {
        guard appState.settings.screenshotShelfConfig.hoverPreviewEnabled,
              !manager.isDraggingOut else {
            return
        }
        if hovering {
            previewHideWorkItem?.cancel()
            previewHideWorkItem = nil
            pendingHoverItem = item
            hoverPreviewWorkItem?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.pendingHoverItem?.id == item.id, self.manager.isPresented else { return }
                self.showPreview(for: item)
            }
            hoverPreviewWorkItem = work
            DispatchQueue.main.asyncAfter(
                deadline: .now() + Defaults.ScreenshotShelf.hoverPreviewDelaySeconds,
                execute: work
            )
        } else if pendingHoverItem?.id == item.id {
            pendingHoverItem = nil
            cancelHoverPreview()
            schedulePreviewHide(delay: 0.20)
        }
    }

    func toggleSpacePreview() {
        if manager.hoveredItem != nil && previewPanel?.isVisible == true {
            hidePreviewPanel()
        } else if let item = focusedOrSelectedPrimaryItem() {
            showPreview(for: item)
        }
    }

    private func showPreview(for item: ScreenshotMediaItem) {
        guard let shelfFrame = shelfPanel?.frame else { return }
        let screen = screenContaining(point: CGPoint(x: shelfFrame.midX, y: shelfFrame.midY)) ?? NSScreen.main
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let size = CGSize(
            width: Defaults.ScreenshotShelf.previewWidthPoints,
            height: Defaults.ScreenshotShelf.previewHeightPoints
        )
        let rect = ScreenshotShelfGeometry.previewFrame(
            relativeTo: shelfFrame,
            previewSize: size,
            visibleFrame: vis
        )
        manager.hoveredItem = item
        ensurePreviewPanel(initialRect: rect)
        // Always interactive so users can click Copy / OCR / Open / Reveal on image & video previews
        previewPanel?.ignoresMouseEvents = false
        previewPanel?.setFrame(rect, display: true)
        previewPanel?.orderFrontRegardless()
    }

    private func hidePreviewPanel() {
        previewHideWorkItem?.cancel()
        previewHideWorkItem = nil
        isPreviewPanelHovered = false
        previewPanel?.orderOut(nil)
        previewPanel?.ignoresMouseEvents = true
        manager.hoveredItem = nil
    }

    private func cancelHoverPreview() {
        hoverPreviewWorkItem?.cancel()
        hoverPreviewWorkItem = nil
        pendingHoverItem = nil
    }

    private func handleDragMoved(screenPoint: NSPoint) {
        guard let shelfFrame = shelfPanel?.frame else { return }
        let isInside = CornerGeometry.rectContains(shelfFrame.insetBy(dx: -8, dy: -8), screenPoint)
        shelfPanel?.alphaValue = isInside ? 1.0 : 0.14
    }

    private func handleDragEnded(didComplete: Bool, fromEdgePeek: Bool) {
        manager.isDraggingOut = false
        shelfPanel?.alphaValue = 1.0
        if fromEdgePeek {
            if didComplete {
                dismissEdgePeek()
            } else {
                setEdgePeekHovered(false)
            }
        } else if didComplete && !manager.isPinnedOpen {
            dismissShelf()
        }
    }

    // MARK: - Auto-Peek Monotonic Timer

    private func startEdgePeekTimer(duration: TimeInterval) {
        stopEdgePeekTimer()
        let clamped = max(2.0, duration)
        edgePeekRemainingOnPause = clamped
        edgePeekDeadlineUptime = ProcessInfo.processInfo.systemUptime + clamped
        scheduleEdgePeekTick()
    }

    private func scheduleEdgePeekTick() {
        edgePeekTimer?.invalidate()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isEdgePeekHovered, !self.manager.isAnyOCRProcessing else { return }
                if ProcessInfo.processInfo.systemUptime >= self.edgePeekDeadlineUptime {
                    self.dismissEdgePeek()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        edgePeekTimer = timer
    }

    private func extendEdgePeekIfShowing(for itemID: String) {
        guard edgePeekPanel?.isVisible == true, manager.activePeekItem?.id == itemID else { return }
        let minDeadline = ProcessInfo.processInfo.systemUptime + 3.0
        if edgePeekDeadlineUptime < minDeadline {
            edgePeekDeadlineUptime = minDeadline
        }
        if isEdgePeekHovered && edgePeekRemainingOnPause < 3.0 {
            edgePeekRemainingOnPause = 3.0
        }
    }

    private func setEdgePeekHovered(_ hovered: Bool) {
        guard edgePeekPanel?.isVisible == true else { return }
        if hovered && !isEdgePeekHovered {
            isEdgePeekHovered = true
            edgePeekRemainingOnPause = max(1.5, edgePeekDeadlineUptime - ProcessInfo.processInfo.systemUptime)
        } else if !hovered && isEdgePeekHovered {
            isEdgePeekHovered = false
            edgePeekDeadlineUptime = ProcessInfo.processInfo.systemUptime + edgePeekRemainingOnPause
        }
    }

    private func stopEdgePeekTimer() {
        edgePeekTimer?.invalidate()
        edgePeekTimer = nil
    }

    // MARK: - Helpers

    private func screenContaining(point: NSPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main ?? NSScreen.screens.first
    }
}

private struct PreviewPanelRootWrapper: View {
    @ObservedObject var appState: AppState
    @ObservedObject var manager: ScreenshotShelfManager

    var body: some View {
        ScreenshotHoverPreviewView(appState: appState, manager: manager, item: manager.hoveredItem)
    }
}
