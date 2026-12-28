import SwiftUI
import AppKit
import MacStashCore

/// Shared Liquid Glass horizontal audio scrubber bar bound directly to `NowPlayingManager.shared`.
/// Uses `ScrubberInteractionOverlay` for modal AppKit mouse tracking across NSPopover and non-activating panels.
public struct MediaScrubberBarView: View {
    @ObservedObject private var nowPlaying = NowPlayingManager.shared

    public let idleTrackHeight: CGFloat
    public let activeTrackHeight: CGFloat
    public let idleThumbSize: CGFloat
    public let activeThumbSize: CGFloat
    public let hitHeight: CGFloat
    public let showFloatingTooltip: Bool
    public let showTimestamps: Bool
    public let timestampWidth: CGFloat
    public let timestampFontSize: CGFloat
    public let helpText: String

    @State private var isScrubbing: Bool = false
    @State private var scrubFraction: Double = 0.0
    @State private var isHovered: Bool = false

    public init(
        idleTrackHeight: CGFloat = 3.5,
        activeTrackHeight: CGFloat = 5.0,
        idleThumbSize: CGFloat = 6.0,
        activeThumbSize: CGFloat = 10.0,
        hitHeight: CGFloat = 16.0,
        showFloatingTooltip: Bool = false,
        showTimestamps: Bool = true,
        timestampWidth: CGFloat = 30.0,
        timestampFontSize: CGFloat = 9.0,
        helpText: String = ""
    ) {
        self.idleTrackHeight = idleTrackHeight
        self.activeTrackHeight = activeTrackHeight
        self.idleThumbSize = idleThumbSize
        self.activeThumbSize = activeThumbSize
        self.hitHeight = hitHeight
        self.showFloatingTooltip = showFloatingTooltip
        self.showTimestamps = showTimestamps
        self.timestampWidth = timestampWidth
        self.timestampFontSize = timestampFontSize
        self.helpText = helpText
    }

    private func activeProgress(at uptime: TimeInterval) -> Double {
        if isScrubbing {
            return scrubFraction
        }
        if nowPlaying.isInteractiveScrubbing && nowPlaying.duration > 0.0 {
            return max(0.0, min(1.0, nowPlaying.liveScrubTime / nowPlaying.duration))
        }
        return nowPlaying.liveProgressFraction(at: uptime)
    }

    private func displayedElapsedText(at uptime: TimeInterval) -> String {
        if isScrubbing && nowPlaying.duration > 0.0 {
            return nowPlaying.formatTime(scrubFraction * nowPlaying.duration)
        }
        if nowPlaying.isInteractiveScrubbing {
            return nowPlaying.formatTime(nowPlaying.liveScrubTime)
        }
        return nowPlaying.formatTime(nowPlaying.liveElapsedTime(at: uptime))
    }

    public var body: some View {
        let isActive = isScrubbing || nowPlaying.isInteractiveScrubbing
        let isEngaged = isActive || isHovered
        let shouldAnimateClock = nowPlaying.isPlaying && !isActive && nowPlaying.duration > 0.0

        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !shouldAnimateClock)) { _ in
            let uptime = ProcessInfo.processInfo.systemUptime
            let progress = activeProgress(at: uptime)
            let elapsedLabel = displayedElapsedText(at: uptime)

            Group {
                if showTimestamps {
                    HStack(spacing: 6) {
                        Text(elapsedLabel)
                            .font(.system(size: timestampFontSize, weight: isActive ? .heavy : .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(isActive ? nowPlaying.artworkTint : .secondary)
                            .frame(width: timestampWidth, alignment: .leading)

                        trackBody(isActive: isActive, isEngaged: isEngaged, activeProgress: progress, displayedElapsedText: elapsedLabel)

                        Text(nowPlaying.duration > 0.0 ? nowPlaying.formattedDuration : "--:--")
                            .font(.system(size: timestampFontSize, weight: .medium, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                            .frame(width: timestampWidth, alignment: .trailing)
                    }
                } else {
                    trackBody(isActive: isActive, isEngaged: isEngaged, activeProgress: progress, displayedElapsedText: elapsedLabel)
                }
            }
        }
        .help(helpText)
    }

    @ViewBuilder
    private func trackBody(isActive: Bool, isEngaged: Bool, activeProgress: Double, displayedElapsedText: String) -> some View {
        GeometryReader { geo in
            let w = max(1.0, geo.size.width)
            let h = geo.size.height
            let thumbSize = isEngaged ? activeThumbSize : idleThumbSize
            let thumbRadius = thumbSize * 0.5
            let usableW = max(1.0, w - thumbSize)
            let thumbCenterX = thumbRadius + usableW * CGFloat(activeProgress)
            let fillWidth = max(thumbRadius, thumbCenterX)
            let barHeight = isEngaged ? activeTrackHeight : idleTrackHeight

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.14))
                    .frame(width: w, height: barHeight)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [nowPlaying.artworkTint, nowPlaying.artworkSecondaryTint],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillWidth, height: barHeight)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(
                        Circle()
                            .stroke(nowPlaying.artworkTint.opacity(isActive ? 0.90 : 0.0), lineWidth: 1.5)
                    )
                    .shadow(
                        color: isActive ? nowPlaying.artworkTint.opacity(0.65) : Color.black.opacity(0.32),
                        radius: isActive ? 4 : 2,
                        y: 0.5
                    )
                    .scaleEffect(isActive ? 1.15 : 1.0)
                    .animation(.spring(response: 0.16, dampingFraction: 0.78), value: isEngaged)
                    .position(x: thumbCenterX, y: h * 0.5)

                if showFloatingTooltip && isActive {
                    Text(displayedElapsedText)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(nowPlaying.artworkTint))
                        .shadow(color: Color.black.opacity(0.28), radius: 3, y: 1)
                        .position(x: min(max(18, thumbCenterX), max(18, w - 18)), y: -10)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            .frame(width: w, height: h, alignment: .leading)
            .overlay(
                ScrubberInteractionOverlay(
                    isEnabled: nowPlaying.duration > 0.0,
                    currentProgress: activeProgress,
                    duration: nowPlaying.duration,
                    thumbRadius: thumbRadius,
                    onHoverChanged: { isHovered = $0 },
                    onScrubChanged: { fraction in
                        guard nowPlaying.duration > 0.0 else { return }
                        isScrubbing = true
                        scrubFraction = fraction
                        nowPlaying.previewInteractiveScrub(toFraction: fraction)
                    },
                    onScrubEnded: { fraction in
                        scrubFraction = fraction
                        isScrubbing = false
                        if nowPlaying.duration > 0.0 {
                            nowPlaying.previewInteractiveScrub(toFraction: fraction)
                            nowPlaying.commitInteractiveScrub()
                        }
                    }
                )
            )
        }
        .frame(height: max(hitHeight, 20.0))
    }
}

/// AppKit mouse-tracking overlay for horizontal audio scrubbers inside NSPopover and non-activating panels.
/// Uses `window?.trackEvents` instead of SwiftUI `DragGesture` so single clicks and continuous drags
/// work reliably without losing capture when cursor moves vertically off the slim bar or over non-key panels,
/// and supports two-finger horizontal trackpad swipes without blocking vertical session switching.
public struct ScrubberInteractionOverlay: NSViewRepresentable {
    public let isEnabled: Bool
    public let currentProgress: Double
    public let duration: Double
    public let thumbRadius: CGFloat
    public let onHoverChanged: @MainActor (Bool) -> Void
    public let onScrubChanged: @MainActor (Double) -> Void
    public let onScrubEnded: @MainActor (Double) -> Void

    public init(
        isEnabled: Bool,
        currentProgress: Double = 0.0,
        duration: Double = 0.0,
        thumbRadius: CGFloat = 4.0,
        onHoverChanged: @escaping @MainActor (Bool) -> Void,
        onScrubChanged: @escaping @MainActor (Double) -> Void,
        onScrubEnded: @escaping @MainActor (Double) -> Void
    ) {
        self.isEnabled = isEnabled
        self.currentProgress = currentProgress
        self.duration = duration
        self.thumbRadius = thumbRadius
        self.onHoverChanged = onHoverChanged
        self.onScrubChanged = onScrubChanged
        self.onScrubEnded = onScrubEnded
    }

    public func makeNSView(context: Context) -> ScrubberTrackNSView {
        let view = ScrubberTrackNSView()
        sync(view)
        return view
    }

    public func updateNSView(_ nsView: ScrubberTrackNSView, context: Context) {
        sync(nsView)
    }

    private func sync(_ view: ScrubberTrackNSView) {
        let enabledChanged = view.isScrubbingEnabled != isEnabled
        view.isScrubbingEnabled = isEnabled
        view.trackDuration = duration
        if !view.isHorizontalSwipeActive {
            view.currentProgress = currentProgress
        }
        view.thumbRadius = thumbRadius
        view.onHoverChanged = onHoverChanged
        view.onScrubChanged = onScrubChanged
        view.onScrubEnded = onScrubEnded
        if enabledChanged {
            view.window?.invalidateCursorRects(for: view)
        }
    }

    public final class ScrubberTrackNSView: NSView {
        var isScrubbingEnabled: Bool = true
        var currentProgress: Double = 0.0
        var trackDuration: Double = 0.0
        var thumbRadius: CGFloat = 4.0
        var onHoverChanged: (@MainActor (Bool) -> Void)?
        var onScrubChanged: (@MainActor (Double) -> Void)?
        var onScrubEnded: (@MainActor (Double) -> Void)?

        var isHorizontalSwipeActive: Bool = false
        private var trackingArea: NSTrackingArea?
        private var swipeEndWorkItem: DispatchWorkItem?
        private var scrubEngine = PrecisionScrubEngine()
        nonisolated(unsafe) private var scrollMonitor: Any?

        deinit {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
        }

        public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }

        public override func resetCursorRects() {
            super.resetCursorRects()
            if isScrubbingEnabled {
                addCursorRect(bounds, cursor: .pointingHand)
            }
        }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
            guard window != nil else { return }

            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self else { return event }
                return self.handleScrollMonitorEvent(event)
            }
        }

        public override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        public override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            onHoverChanged?(true)
        }

        public override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            onHoverChanged?(false)
        }

        private func fraction(for event: NSEvent) -> Double {
            let localPoint = convert(event.locationInWindow, from: nil)
            let usableWidth = max(1.0, bounds.width - thumbRadius * 2.0)
            let raw = (localPoint.x - thumbRadius) / usableWidth
            return max(0.0, min(1.0, raw))
        }

        private func handleScrollMonitorEvent(_ event: NSEvent) -> NSEvent? {
            guard isScrubbingEnabled,
                  !isHiddenOrHasHiddenAncestor,
                  let win = self.window,
                  event.window === win else {
                return event
            }

            let localPoint = convert(event.locationInWindow, from: nil)
            guard bounds.contains(localPoint) else {
                if isHorizontalSwipeActive && (event.phase == .ended || event.phase == .cancelled) {
                    commitHorizontalSwipe()
                }
                return event
            }

            if event.phase == .ended || event.phase == .cancelled {
                if isHorizontalSwipeActive {
                    commitHorizontalSwipe()
                    return nil
                }
                return event
            }

            if event.phase == .began {
                scrubEngine.reset()
            }

            if event.hasPreciseScrollingDeltas && !event.momentumPhase.isEmpty {
                return isHorizontalSwipeActive ? nil : event
            }

            guard trackDuration > 0.0,
                  let step = scrubEngine.processAudioScroll(
                    rawDeltaX: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX),
                    rawDeltaY: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY),
                    isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                    hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                    uptime: event.timestamp,
                    duration: trackDuration,
                    axisPreference: .horizontalOnly
                  ) else {
                return event
            }

            let updated = max(0.0, min(1.0, currentProgress + (step.deltaSeconds / trackDuration)))
            isHorizontalSwipeActive = true
            currentProgress = updated
            onScrubChanged?(updated)

            swipeEndWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    self?.commitHorizontalSwipe()
                }
            }
            swipeEndWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: item)
            return nil
        }

        @MainActor
        private func commitHorizontalSwipe() {
            swipeEndWorkItem?.cancel()
            swipeEndWorkItem = nil
            scrubEngine.reset()
            guard isHorizontalSwipeActive else { return }
            isHorizontalSwipeActive = false
            onScrubEnded?(currentProgress)
        }

        public override func mouseDown(with event: NSEvent) {
            guard isScrubbingEnabled else {
                super.mouseDown(with: event)
                return
            }

            let initialFraction = fraction(for: event)
            onScrubChanged?(initialFraction)

            guard let window = self.window else {
                onScrubEnded?(initialFraction)
                return
            }

            var latestFraction = initialFraction
            window.trackEvents(
                matching: [.leftMouseDragged, .leftMouseUp],
                timeout: .greatestFiniteMagnitude,
                mode: .eventTracking
            ) { [weak self] trackedEvent, stop in
                guard let self = self else {
                    stop.pointee = true
                    return
                }
                guard let trackedEvent = trackedEvent else {
                    stop.pointee = true
                    self.onScrubEnded?(latestFraction)
                    return
                }
                latestFraction = self.fraction(for: trackedEvent)
                if trackedEvent.type == .leftMouseDragged {
                    self.onScrubChanged?(latestFraction)
                } else if trackedEvent.type == .leftMouseUp {
                    self.onScrubEnded?(latestFraction)
                    stop.pointee = true
                }
            }
        }
    }
}
