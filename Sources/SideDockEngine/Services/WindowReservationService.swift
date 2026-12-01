//
//  WindowReservationService.swift
//  MacStash
//
//  Watches for app windows that get maximized to a screen's visibleFrame
//  and shrinks them via the Accessibility API to leave room for MacStash.
//  The macOS 26 system Dock no longer reserves screen space, so apps think
//  visibleFrame is theirs to fill. This service makes MacStash behave as if
//  it reserved space — only when the user opts into resizeWindow mode.
//
//  Activation gates: maximizedWindowBehavior == .resizeWindow AND
//  accessibility permission granted. The service piggybacks on
//  WindowRegistry's AX observers (which already track every app's window
//  resizes) rather than spinning up a parallel observer set.
//

import AppKit
import Combine
import Foundation

final class WindowReservationService {
    static let shared = WindowReservationService()

    private let preferences = SideDockPreferences.shared
    private let permissions = PermissionsService.shared
    private let registry = WindowRegistry.shared

    private var cancellables: Set<AnyCancellable> = []
    private var registrySubscription: AnyCancellable?
    private var windowCooldowns: [WindowID: Date] = [:]
    /// AX-space frame we last asked each window to take, checked on the
    /// next scan to see whether the resize landed.
    private var pendingTargets: [WindowID: CGRect] = [:]
    /// AX-space frame a window settled at after a resize that didn't land.
    /// The window is left alone while it stays there, so an app that refuses
    /// to move isn't shrunk again on every pass.
    private var stuckFrames: [WindowID: CGRect] = [:]
    private let cooldownInterval: TimeInterval = 0.25
    private let matchTolerance: CGFloat = 1
    private let edgeTolerance: CGFloat = 2

    private enum DockSide { case top, bottom, left, right }

    private init() {}

    func start() {
        stop()

        observeChanges { [weak self] in
            let mode = SideDockPreferences.shared.maximizedWindowBehavior
            let status = PermissionsService.shared.accessibility
            self?.updateActivation(mode: mode, status: status)
        }
        .store(in: &cancellables)

        permissions.$accessibility
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                let mode = SideDockPreferences.shared.maximizedWindowBehavior
                self?.updateActivation(mode: mode, status: status)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.pendingTargets.removeAll()
                self.stuckFrames.removeAll()
                self.scan(windows: self.registry.windows)
            }
            .store(in: &cancellables)
    }

    func stop() {
        cancellables.removeAll()
        detach()
    }

    private func updateActivation(mode: MaximizedWindowBehavior, status: PermissionStatus) {
        let shouldBeActive = (mode == .resizeWindow) && (status == .granted)
        if shouldBeActive {
            attachIfNeeded()
        } else {
            detach()
        }
    }

    private func attachIfNeeded() {
        guard registrySubscription == nil else { return }
        registrySubscription = registry.$windows
            .receive(on: DispatchQueue.main)
            .sink { [weak self] windows in
                self?.scan(windows: windows)
            }
    }

    private func detach() {
        registrySubscription?.cancel()
        registrySubscription = nil
        windowCooldowns.removeAll()
        pendingTargets.removeAll()
        stuckFrames.removeAll()
    }

    private func scan(windows: [AppWindow]) {
        guard let mainWindow = NSApp.windows.compactMap({ $0 as? MainWindow }).first,
              let dockScreen = mainWindow.screen,
              let dockFrame = mainWindow.currentReservationFrame,
              let primaryScreenHeight = NSScreen.screens.first?.frame.height
        else { return }

        let visibleFrame = dockScreen.visibleFrame
        guard let dockSide = side(of: dockFrame, on: visibleFrame) else { return }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let now = Date()

        // Drop bookkeeping for windows that no longer exist.
        let liveIDs = Set(windows.map(\.id))
        pendingTargets = pendingTargets.filter { liveIDs.contains($0.key) }
        stuckFrames = stuckFrames.filter { liveIDs.contains($0.key) }
        windowCooldowns = windowCooldowns.filter { liveIDs.contains($0.key) && $0.value > now }

        for window in windows where window.processIdentifier != ownPID {
            if let until = windowCooldowns[window.id], now < until { continue }

            guard let axFrame = window.frame else { continue }

            // A window that didn't take our last resize stays untouched until
            // its frame changes (e.g. the user maximizes it again). Without
            // this, pushAway would work from the partial result and shrink
            // the window by MacStash's width on every pass.
            if let stuck = stuckFrames[window.id] {
                if rectsMatch(axFrame, stuck) { continue }
                stuckFrames[window.id] = nil
            }
            if let target = pendingTargets.removeValue(forKey: window.id),
               !rectsMatch(axFrame, target) {
                stuckFrames[window.id] = axFrame
                continue
            }
            // WindowRegistry returns AX-space frames (flipped Y, origin at the
            // top-left of the primary display). Convert to NSScreen space
            // before any geometry comparison.
            let nsFrame = flipY(axFrame, primaryHeight: primaryScreenHeight)

            // Only act on windows on the same screen as MacStash.
            guard let windowScreen = screenContaining(nsFrame), windowScreen == dockScreen else { continue }

            // Tile/maximize signature: window intersects MacStash AND is anchored
            // to ≥2 edges of the visible frame. This catches full maximize (4
            // flush edges), half tiles (3), and quarter tiles (2) without
            // resizing free-floating windows that happen to overlap MacStash.
            guard nsFrame.intersects(dockFrame) else { continue }
            guard flushEdgeCount(of: nsFrame, against: visibleFrame) >= 2 else { continue }

            // Push the window off MacStash's strip.
            let nsTarget = pushAway(nsFrame, from: dockFrame, on: dockSide)
            // Don't issue redundant resizes.
            guard !rectsMatch(nsFrame, nsTarget) else { continue }
            // Don't shrink a window that has nothing left in the relevant axis.
            guard nsTarget.width > 0, nsTarget.height > 0 else { continue }

            // AX setters take flipped-Y coordinates; convert before applying.
            let axTarget = flipY(nsTarget, primaryHeight: primaryScreenHeight)
            let succeeded = registry.resize(window, to: axTarget)
            if succeeded {
                windowCooldowns[window.id] = now.addingTimeInterval(cooldownInterval)
                pendingTargets[window.id] = axTarget
            }
        }
    }

    /// Flips a rect between AX (top-left origin, Y grows down) and NSScreen
    /// (bottom-left origin, Y grows up) coordinate spaces. The transform is
    /// its own inverse.
    private func flipY(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(
            x: rect.minX,
            y: primaryHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    private func screenContaining(_ frame: CGRect) -> NSScreen? {
        // Match by largest intersection so a window straddling a display
        // boundary picks the screen it mostly lives on.
        var best: (screen: NSScreen, area: CGFloat)?
        for screen in NSScreen.screens {
            let intersection = screen.frame.intersection(frame)
            let area = intersection.width * intersection.height
            if area > 0, area > (best?.area ?? 0) {
                best = (screen, area)
            }
        }
        return best?.screen
    }

    /// Identifies which edge of the visible frame MacStash is flush against.
    /// Returns nil when MacStash isn't anchored to any edge (corner-floating or
    /// inset by more than the edge tolerance), in which case there's no clean
    /// reservation strip to subtract.
    private func side(of dock: CGRect, on visible: CGRect) -> DockSide? {
        if abs(dock.minX - visible.minX) < edgeTolerance, dock.maxX < visible.maxX - edgeTolerance {
            return .left
        }
        if abs(dock.maxX - visible.maxX) < edgeTolerance, dock.minX > visible.minX + edgeTolerance {
            return .right
        }
        if abs(dock.minY - visible.minY) < edgeTolerance, dock.maxY < visible.maxY - edgeTolerance {
            return .bottom
        }
        if abs(dock.maxY - visible.maxY) < edgeTolerance, dock.minY > visible.minY + edgeTolerance {
            return .top
        }
        return nil
    }

    /// Counts how many of `frame`'s edges sit flush against `visible`. macOS
    /// tile and maximize states leave windows snapped to visible-frame edges,
    /// so this is a cheap classifier for "the user committed this window to a
    /// system-managed slot."
    private func flushEdgeCount(of frame: CGRect, against visible: CGRect) -> Int {
        var count = 0
        if abs(frame.minX - visible.minX) < edgeTolerance { count += 1 }
        if abs(frame.maxX - visible.maxX) < edgeTolerance { count += 1 }
        if abs(frame.minY - visible.minY) < edgeTolerance { count += 1 }
        if abs(frame.maxY - visible.maxY) < edgeTolerance { count += 1 }
        return count
    }

    /// Shrinks `frame` so it no longer overlaps MacStash, by advancing the side
    /// of the frame that touches MacStash's strip. Other edges are preserved so
    /// half/quarter tiles keep their cross-axis anchoring.
    private func pushAway(_ frame: CGRect, from dock: CGRect, on side: DockSide) -> CGRect {
        var result = frame
        switch side {
        case .left:
            let newMinX = max(frame.minX, dock.maxX)
            result.origin.x = newMinX
            result.size.width = max(0, frame.maxX - newMinX)
        case .right:
            let newMaxX = min(frame.maxX, dock.minX)
            result.size.width = max(0, newMaxX - frame.minX)
        case .bottom:
            let newMinY = max(frame.minY, dock.maxY)
            result.origin.y = newMinY
            result.size.height = max(0, frame.maxY - newMinY)
        case .top:
            let newMaxY = min(frame.maxY, dock.minY)
            result.size.height = max(0, newMaxY - frame.minY)
        }
        return result
    }

    private func rectsMatch(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) < matchTolerance
            && abs(a.minY - b.minY) < matchTolerance
            && abs(a.width - b.width) < matchTolerance
            && abs(a.height - b.height) < matchTolerance
    }
}
