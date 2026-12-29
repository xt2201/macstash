import AppKit
import SwiftUI
import MacStashCore

/// Dedicated floating panel controller for Corner Dial Quick Hubs (Audio/Bluetooth, Display/Blackout,
/// Pomodoro, Keep Awake, Keyboard Backlight). Uses a non-activating Liquid Glass panel anchored cleanly
/// outside the active corner dial with generation-guarded fade transitions and live size updates.
@MainActor
public final class CornerQuickHubController {
    public static let shared = CornerQuickHubController()

    private var panel: MacStashInteractivePanel?
    private var hostingView: NSHostingView<AnyView>?
    private var currentCorner: CornerPosition?
    private var currentDisplayID: CGDirectDisplayID = 0
    private var currentKind: CornerQuickHubKind?
    private var currentScreen: NSScreen?
    private var escapeMonitor: Any?
    private var presentationGeneration: Int = 0

    public var isPresented: Bool {
        guard let panel = panel else { return false }
        return panel.isVisible && currentKind != nil
    }

    public var panelFrame: NSRect? {
        guard isPresented else { return nil }
        return panel?.frame
    }

    private init() {}

    public func toggle(
        kind: CornerQuickHubKind,
        corner: CornerPosition,
        displayID: CGDirectDisplayID,
        screen: NSScreen,
        appState: AppState
    ) {
        if isPresented && currentKind == kind && currentCorner == corner && currentDisplayID == displayID {
            dismiss()
            appState.haptics.performDetentTick(intensity: appState.effectiveHapticIntensity)
        } else {
            present(kind: kind, corner: corner, displayID: displayID, screen: screen, appState: appState)
        }
    }

    public func present(
        kind: CornerQuickHubKind,
        corner: CornerPosition,
        displayID: CGDirectDisplayID,
        screen: NSScreen,
        appState: AppState
    ) {
        presentationGeneration += 1
        let gen = presentationGeneration

        currentKind = kind
        currentCorner = corner
        currentDisplayID = displayID
        currentScreen = screen
        appState.activeQuickHub = kind
        appState.activeQuickHubCorner = corner
        appState.activeQuickHubDisplayID = displayID

        let hubView = AnyView(
            CornerQuickHubView(
                appState: appState,
                hubKind: kind,
                displayID: displayID,
                onClose: { [weak self] in
                    self?.dismiss()
                }
            )
            .padding(16) // Room for dual ambient shadow without clipping
        )

        let p: MacStashInteractivePanel
        if let existing = panel {
            p = existing
        } else {
            p = MacStashInteractivePanel(
                contentRect: NSRect(x: 0, y: 0, width: 314, height: 320),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.hasShadow = false
            p.backgroundColor = .clear
            p.isOpaque = false
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            self.panel = p
        }

        let hosting = NSHostingView(rootView: hubView)
        hosting.sizingOptions = [.intrinsicContentSize]
        p.contentView = hosting
        self.hostingView = hosting

        applyFittedFrame(animate: false)

        let reduceMotion = appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        p.ignoresMouseEvents = false

        if reduceMotion {
            p.alphaValue = 1.0
            p.orderFrontRegardless()
        } else {
            p.alphaValue = 0.0
            p.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                p.animator().alphaValue = 1.0
            }
        }

        installEscapeMonitor()
        appState.haptics.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
        appState.sound.playAccent(enabled: appState.isSoundEnabled)

        // Re-measure cleanly on next tick in case async state populated content during appear
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self, self.presentationGeneration == gen, self.isPresented else { return }
            self.applyFittedFrame(animate: true)
        }
    }

    /// Recomputes and animates the panel frame whenever dynamic sections expand/collapse (e.g. Virtual drivers, Bluetooth chips).
    public func refreshLayout() {
        guard isPresented else { return }
        DispatchQueue.main.async { [weak self] in
            self?.applyFittedFrame(animate: true)
        }
    }

    private func applyFittedFrame(animate: Bool) {
        guard let p = panel,
              let hosting = hostingView,
              let corner = currentCorner,
              let screen = currentScreen ?? NSScreen.main else { return }

        hosting.layoutSubtreeIfNeeded()
        let fitted = hosting.fittingSize
        let panelSize = CGSize(
            width: max(314, fitted.width),
            height: max(180, min(520, fitted.height))
        )

        let targetFrame = CornerQuickHubPolicy.panelFrame(
            corner: corner,
            dialSize: AppState.shared.settings.dialRadiusPoints,
            panelSize: panelSize,
            screenFrame: screen.frame,
            visibleFrame: screen.visibleFrame,
            edgeMargin: 10.0,
            dialGap: 10.0
        )

        if abs(p.frame.width - targetFrame.width) > 1.0
            || abs(p.frame.height - targetFrame.height) > 1.0
            || abs(p.frame.minX - targetFrame.minX) > 1.0
            || abs(p.frame.minY - targetFrame.minY) > 1.0 {
            p.setFrame(targetFrame, display: true, animate: animate)
        }
    }

    public func dismiss() {
        presentationGeneration += 1
        let gen = presentationGeneration

        removeEscapeMonitor()
        currentKind = nil
        currentCorner = nil
        currentDisplayID = 0
        currentScreen = nil
        AppState.shared.activeQuickHub = nil
        AppState.shared.activeQuickHubCorner = nil
        AppState.shared.activeQuickHubDisplayID = 0

        guard let p = panel, p.isVisible else { return }
        let reduceMotion = AppState.shared.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        p.ignoresMouseEvents = true
        if reduceMotion {
            p.orderOut(nil)
            p.alphaValue = 1.0
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                p.animator().alphaValue = 0.0
            }, completionHandler: { [weak self, weak p] in
                Task { @MainActor in
                    guard let self, self.presentationGeneration == gen else { return }
                    p?.orderOut(nil)
                    p?.alphaValue = 1.0
                }
            })
        }
    }

    public func containsPoint(_ point: CGPoint, padding: CGFloat = 12.0) -> Bool {
        guard isPresented, let frame = panel?.frame else { return false }
        return frame.insetBy(dx: -padding, dy: -padding).contains(point)
    }

    private func installEscapeMonitor() {
        guard escapeMonitor == nil else { return }
        escapeMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                Task { @MainActor [weak self] in
                    self?.dismiss()
                }
            }
        }
    }

    private func removeEscapeMonitor() {
        if let monitor = escapeMonitor {
            NSEvent.removeMonitor(monitor)
            escapeMonitor = nil
        }
    }
}
