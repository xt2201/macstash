import AppKit
import SwiftUI
import MacStashCore

/// An NSView hosting wrapper that implements precise outer-corner dwell detection,
/// pass-through mouse handling, and formal overlay state machine transitions.
public final class PassThroughHostingView<Content: View>: NSHostingView<Content> {
    public let corner: CornerPosition
    public let displayID: CGDirectDisplayID
    public let screenFrame: NSRect
    private let appState: AppState

    private var stateMachine: OverlayStateMachine
    private var scrollAccumulator = ScrollDeltaAccumulator()
    private var scrubEngine = PrecisionScrubEngine()
    private var dwellTimer: Timer?
    private var hideTimer: Timer?

    public init(
        rootView: Content,
        corner: CornerPosition,
        displayID: CGDirectDisplayID,
        screenFrame: NSRect,
        appState: AppState
    ) {
        self.corner = corner
        self.displayID = displayID
        self.screenFrame = screenFrame
        self.appState = appState
        self.stateMachine = OverlayStateMachine(
            dwellDelaySeconds: appState.cornerDwellDelay,
            hideDelaySeconds: appState.settings.cornerHideDelaySeconds
        )
        super.init(rootView: rootView)
        sizingOptions = []
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @available(*, unavailable)
    required init(rootView: Content) {
        fatalError("init(rootView:) has not been implemented")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    public override func rightMouseDown(with event: NSEvent) {
        guard appState.isEnabled,
              appState.isCornerDialsEnabled,
              appState.activeCorner == corner,
              appState.activeDisplayID == displayID else {
            super.rightMouseDown(with: event)
            return
        }

        let action = appState.action(for: corner)
        guard action != .none else {
            super.rightMouseDown(with: event)
            return
        }

        let mouseLoc = NSEvent.mouseLocation
        if CornerQuickHubPolicy.isPointInCenterBadge(
            point: mouseLoc,
            corner: corner,
            screenFrame: screenFrame,
            dialSize: appState.settings.dialRadiusPoints,
            hitPadding: 10.0
        ) {
            ScreenManager.shared.handleCenterHubSecondaryClick(action: action, corner: corner, displayID: displayID)
            return
        }

        super.rightMouseDown(with: event)
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        guard appState.isEnabled && appState.isCornerDialsEnabled else {
            return nil
        }

        // Only accept hit testing when this specific dial is actively expanded
        guard appState.activeCorner == corner && appState.activeDisplayID == displayID else {
            return nil
        }

        let localPoint = superview != nil ? convert(point, from: superview) : point
        let vertex = localCornerVertex(in: bounds, corner: corner)
        let dist = hypot(localPoint.x - vertex.x, localPoint.y - vertex.y)
        let dialRadius = appState.settings.dialRadiusPoints

        if dist <= dialRadius + 20 {
            return super.hitTest(point)
        }

        return nil
    }

    public override func scrollWheel(with event: NSEvent) {
        guard appState.isEnabled,
              appState.isCornerDialsEnabled,
              appState.scrollAdjustmentEnabled else {
            super.scrollWheel(with: event)
            return
        }

        guard appState.activeCorner == corner && appState.activeDisplayID == displayID else {
            super.scrollWheel(with: event)
            return
        }

        ScreenManager.shared.keepDialActive()

        // Filter out momentum events to prevent values from runaway changes after lifting fingers
        if event.hasPreciseScrollingDeltas && !event.momentumPhase.isEmpty {
            return
        }

        let action = appState.action(for: corner)
        guard action != .none else {
            super.scrollWheel(with: event)
            return
        }

        if action == .timer && appState.isPomodoroRunning {
            return
        }

        if event.phase == .began {
            scrubEngine.reset()
        }

        if action == .mediaPlayback && (event.phase == .ended || event.phase == .cancelled) {
            NowPlayingManager.shared.commitInteractiveScrub()
            scrollAccumulator.reset()
            scrubEngine.reset()
            return
        }

        if event.phase == .ended || event.phase == .cancelled {
            scrollAccumulator.reset()
            scrubEngine.reset()
            appState.saveSettings()
            return
        }

        if action == .mediaPlayback {
            guard let step = scrubEngine.processAudioScroll(
                rawDeltaX: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX),
                rawDeltaY: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY),
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                uptime: event.timestamp,
                duration: NowPlayingManager.shared.duration,
                axisPreference: .auto
            ) else {
                return
            }
            NowPlayingManager.shared.updateInteractiveScrub(
                deltaSeconds: step.deltaSeconds,
                hapticStepSeconds: step.recommendedHapticStepSeconds
            )
            return
        }

        if action == .volume || action == .brightness || action == .keyboardBrightness {
            let baseSensitivity = action == .brightness
                ? BrightnessPolicy.scrollSensitivity(forStepFraction: appState.settings.brightnessStepFraction)
                : 0.005
            guard let delta = scrubEngine.processContinuousControlScroll(
                rawDeltaX: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX),
                rawDeltaY: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY),
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                uptime: event.timestamp,
                baseSensitivity: baseSensitivity
            ) else {
                return
            }
            let current = appState.getValue(for: action, displayID: displayID)
            appState.setValue(for: action, value: max(0.0, min(1.0, current + delta)), displayID: displayID)
            return
        }

        let rawDeltaX = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : (event.deltaX * 10.0)
        let rawDeltaY = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : (event.deltaY * 10.0)

        let vector = ScrollInputPolicy.normalize(
            rawDeltaX: Double(rawDeltaX),
            rawDeltaY: Double(rawDeltaY),
            isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice
        )

        guard vector.totalMotion > 0.001 else { return }

        // Unified natural swipe physics across all 4 corner dials:
        // 0% is aligned at the bottom/lower perimeter, 100% rises to the top/upper edge.
        // Swiping fingers UP (+y) or RIGHT (+x) turns UP the value.
        // Swiping fingers DOWN (-y) or LEFT (-x) turns DOWN the value.
        let effectiveStep: Double = vector.y + vector.x
        let current = appState.getValue(for: action, displayID: displayID)
        guard let newValue = scrollAccumulator.apply(
            action: action,
            currentValue: current,
            rawDelta: effectiveStep,
            brightnessStepFraction: appState.settings.brightnessStepFraction
        ) else {
            return
        }

        appState.setValue(for: action, value: newValue, displayID: displayID)
    }

    public func reset(reason: ResetReason) {
        dwellTimer?.invalidate()
        dwellTimer = nil
        hideTimer?.invalidate()
        hideTimer = nil
        _ = stateMachine.handle(event: .reset(reason: reason))
    }

    private func localCornerVertex(in rect: NSRect, corner: CornerPosition) -> NSPoint {
        let minYIsTop = isFlipped
        switch corner {
        case .topLeft:
            return NSPoint(x: rect.minX, y: minYIsTop ? rect.minY : rect.maxY)
        case .topRight:
            return NSPoint(x: rect.maxX, y: minYIsTop ? rect.minY : rect.maxY)
        case .bottomLeft:
            return NSPoint(x: rect.minX, y: minYIsTop ? rect.maxY : rect.minY)
        case .bottomRight:
            return NSPoint(x: rect.maxX, y: minYIsTop ? rect.maxY : rect.minY)
        }
    }
}
