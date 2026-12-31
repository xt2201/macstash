import AppKit
import SwiftUI
import MacStashCore

@MainActor
public final class TrackpadPadHUDController {
    private var panel: MacStashInteractivePanel?
    private var hostingView: NSHostingView<TrackpadPadHUDView>?
    private var hideWorkItem: DispatchWorkItem?

    public init() {}

    public func show(coordinator: TrackpadPadCoordinator, appState: AppState) {
        hideWorkItem?.cancel()
        hideWorkItem = nil

        let size = NSSize(
            width: Defaults.TrackpadPad.hudWidthPoints + 28,
            height: Defaults.TrackpadPad.hudHeightPoints + 28
        )
        let targetFrame = computeFrame(size: size)

        if let existing = panel {
            existing.setFrame(targetFrame, display: false)
            existing.orderFrontRegardless()
            existing.alphaValue = 1.0
            return
        }

        let newPanel = MacStashInteractivePanel(
            contentRect: targetFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.allowsKeyWindow = false
        newPanel.ignoresMouseEvents = true
        newPanel.level = .statusBar
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        newPanel.hasShadow = false
        newPanel.alphaValue = 0.0

        let rootView = TrackpadPadHUDView(coordinator: coordinator, appState: appState)
        let hosting = NSHostingView(rootView: rootView)
        hosting.sizingOptions = []
        hosting.frame = NSRect(origin: .zero, size: size)
        newPanel.contentView = hosting

        self.panel = newPanel
        self.hostingView = hosting

        newPanel.orderFrontRegardless()
        let reduceMotion = appState.settings.respectReduceMotion
            && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            newPanel.alphaValue = 1.0
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                newPanel.animator().alphaValue = 1.0
            }
        }
    }

    public func hide(animated: Bool) {
        guard let panel else { return }
        hideWorkItem?.cancel()

        if !animated {
            panel.alphaValue = 0.0
            panel.orderOut(nil)
            return
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        }

        let work = DispatchWorkItem { [weak self] in
            self?.panel?.orderOut(nil)
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.13, execute: work)
    }

    private func computeFrame(size: NSSize) -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? NSScreen.screens.first
        let vis = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = vis.midX - size.width * 0.5
        let y = vis.minY + Defaults.TrackpadPad.hudBottomMarginPoints
        let clampedX = max(vis.minX + 12, min(x, vis.maxX - size.width - 12))
        let clampedY = max(vis.minY + 12, min(y, vis.maxY - size.height - 12))
        return NSRect(x: clampedX, y: clampedY, width: size.width, height: size.height)
    }
}
