import SwiftUI
import AppKit
import MacStashCore

/// Color-coded capsule slider for Menu Bar hardware channels (Volume, Brightness, Keyboard).
/// Supports instant click-to-jump, modal AppKit drag tracking, and smooth two-finger horizontal trackpad swipes.
public struct TactileHardwareSlider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Binding public var value: Double
    public var gradientColors: [Color]
    public var isDimmed: Bool
    public var accessibilityLabel: String

    @State private var isDragging: Bool = false
    @State private var isSwiping: Bool = false
    @State private var isHovered: Bool = false

    public init(
        value: Binding<Double>,
        gradientColors: [Color],
        isDimmed: Bool = false,
        accessibilityLabel: String = ""
    ) {
        self._value = value
        self.gradientColors = gradientColors
        self.isDimmed = isDimmed
        self.accessibilityLabel = accessibilityLabel
    }

    private var clampedValue: Double {
        max(0.0, min(1.0, value))
    }

    private var primaryTint: Color {
        gradientColors.first ?? .accentColor
    }

    public var body: some View {
        let isEngaged = isDragging || isSwiping || isHovered

        GeometryReader { geo in
            let w = max(1.0, geo.size.width)
            let h = geo.size.height
            let thumbSize: CGFloat = isEngaged ? 13.5 : 12.0
            let thumbRadius = thumbSize * 0.5
            let usableW = max(1.0, w - thumbSize)
            let thumbCenterX = thumbRadius + usableW * CGFloat(clampedValue)
            let fillWidth = max(thumbRadius, thumbCenterX)
            let trackHeight: CGFloat = isEngaged ? 8.0 : 6.5

            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(DSSurface.controlWell(for: colorScheme))
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(DSBorder.subtle(for: colorScheme), lineWidth: 0.5)
                    )
                    .frame(width: w, height: trackHeight)

                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isDimmed ? [Color.secondary.opacity(0.45), Color.secondary.opacity(0.28)] : gradientColors,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(isDimmed ? 0.0 : 0.22), Color.clear],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    )
                    .frame(width: fillWidth, height: trackHeight)

                Circle()
                    .fill(Color.white)
                    .frame(width: thumbSize, height: thumbSize)
                    .overlay(
                        Circle()
                            .strokeBorder(primaryTint.opacity(isEngaged ? 0.65 : 0.14), lineWidth: isEngaged ? 0.85 : 0.6)
                    )
                    .shadow(
                        color: (isDragging || isSwiping) ? primaryTint.opacity(0.38) : Color.black.opacity(0.22),
                        radius: (isDragging || isSwiping) ? 4.5 : 2.0,
                        y: 1
                    )
                    .scaleEffect((isDragging || isSwiping) ? 1.12 : (isHovered ? 1.04 : 1.0))
                    .animation(.spring(response: 0.16, dampingFraction: 0.78), value: isEngaged)
                    .position(x: thumbCenterX, y: h * 0.5)
            }
            .frame(width: w, height: h, alignment: .leading)
            .contentShape(Rectangle())
            .overlay(
                TactileSliderInteractionOverlay(
                    value: clampedValue,
                    thumbRadius: thumbRadius,
                    onHoverChanged: { isHovered = $0 },
                    onDragChanged: { newVal in
                        isDragging = true
                        updateValueWithDetent(newVal)
                    },
                    onDragEnded: { newVal in
                        updateValueWithDetent(newVal)
                        isDragging = false
                    },
                    onSwipeChanged: { newVal in
                        isSwiping = true
                        updateValueWithDetent(newVal)
                    },
                    onSwipeEnded: {
                        isSwiping = false
                    }
                )
            )
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue("\(Int(round(clampedValue * 100)))%")
    }

    private func updateValueWithDetent(_ newVal: Double) {
        let clamped = max(0.0, min(1.0, newVal))
        let oldNotch = Int(round(clampedValue * 20.0))
        let newNotch = Int(round(clamped * 20.0))
        if newNotch != oldNotch {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
        }
        value = clamped
    }
}

/// AppKit interaction overlay providing modal click-drag tracking and two-finger horizontal swipe
/// adjustment without fighting parent `ScrollView` or `NSPopover` focus rules.
private struct TactileSliderInteractionOverlay: NSViewRepresentable {
    let value: Double
    let thumbRadius: CGFloat
    let onHoverChanged: @MainActor (Bool) -> Void
    let onDragChanged: @MainActor (Double) -> Void
    let onDragEnded: @MainActor (Double) -> Void
    let onSwipeChanged: @MainActor (Double) -> Void
    let onSwipeEnded: @MainActor () -> Void

    func makeNSView(context: Context) -> SliderInteractionNSView {
        let view = SliderInteractionNSView()
        sync(view)
        return view
    }

    func updateNSView(_ nsView: SliderInteractionNSView, context: Context) {
        sync(nsView)
    }

    private func sync(_ view: SliderInteractionNSView) {
        view.currentValue = value
        view.thumbRadius = thumbRadius
        view.onHoverChanged = onHoverChanged
        view.onDragChanged = onDragChanged
        view.onDragEnded = onDragEnded
        view.onSwipeChanged = onSwipeChanged
        view.onSwipeEnded = onSwipeEnded
    }

    final class SliderInteractionNSView: NSView {
        var currentValue: Double = 0.0
        var thumbRadius: CGFloat = 6.0
        var onHoverChanged: (@MainActor (Bool) -> Void)?
        var onDragChanged: (@MainActor (Double) -> Void)?
        var onDragEnded: (@MainActor (Double) -> Void)?
        var onSwipeChanged: (@MainActor (Double) -> Void)?
        var onSwipeEnded: (@MainActor () -> Void)?

        private var trackingArea: NSTrackingArea?
        private var isHorizontalSwipeActive: Bool = false
        private var swipeEndWorkItem: DispatchWorkItem?
        nonisolated(unsafe) private var scrollMonitor: Any?

        deinit {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .pointingHand)
        }

        override func viewDidMoveToWindow() {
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

        override func updateTrackingAreas() {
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

        override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            onHoverChanged?(false)
        }

        private func fraction(for event: NSEvent) -> Double {
            let localPoint = convert(event.locationInWindow, from: nil)
            let usableWidth = max(1.0, bounds.width - thumbRadius * 2.0)
            let raw = (localPoint.x - thumbRadius) / usableWidth
            return max(0.0, min(1.0, raw))
        }

        override func mouseDown(with event: NSEvent) {
            let initial = fraction(for: event)
            onDragChanged?(initial)

            guard let window = self.window else {
                onDragEnded?(initial)
                return
            }

            var latest = initial
            window.trackEvents(
                matching: [.leftMouseDragged, .leftMouseUp],
                timeout: .greatestFiniteMagnitude,
                mode: .eventTracking
            ) { [weak self] trackedEvent, stop in
                guard let self else {
                    stop.pointee = true
                    return
                }
                guard let trackedEvent else {
                    stop.pointee = true
                    self.onDragEnded?(latest)
                    return
                }
                latest = self.fraction(for: trackedEvent)
                if trackedEvent.type == .leftMouseDragged {
                    self.onDragChanged?(latest)
                } else if trackedEvent.type == .leftMouseUp {
                    self.onDragEnded?(latest)
                    stop.pointee = true
                }
            }
        }

        private func handleScrollMonitorEvent(_ event: NSEvent) -> NSEvent? {
            guard !isHiddenOrHasHiddenAncestor,
                  let win = self.window,
                  event.window === win else {
                return event
            }

            let localPoint = convert(event.locationInWindow, from: nil)
            guard bounds.contains(localPoint) else {
                if isHorizontalSwipeActive && (event.phase == .ended || event.phase == .cancelled) {
                    finishSwipeGesture()
                }
                return event
            }

            if event.phase == .ended || event.phase == .cancelled {
                if isHorizontalSwipeActive {
                    finishSwipeGesture()
                    return nil
                }
                return event
            }

            // Ignore momentum after lifting fingers so sliders never overshoot
            if event.hasPreciseScrollingDeltas && !event.momentumPhase.isEmpty {
                return isHorizontalSwipeActive ? nil : event
            }

            guard let updated = ScrollInputPolicy.adjustedHorizontalProgress(
                current: currentValue,
                rawDeltaX: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX),
                rawDeltaY: Double(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY),
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
                hasPreciseDeltas: event.hasPreciseScrollingDeltas,
                trackWidth: Double(bounds.width)
            ) else {
                return event
            }

            isHorizontalSwipeActive = true
            currentValue = updated
            onSwipeChanged?(updated)

            swipeEndWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    self?.finishSwipeGesture()
                }
            }
            swipeEndWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: item)
            return nil
        }

        @MainActor
        private func finishSwipeGesture() {
            swipeEndWorkItem?.cancel()
            swipeEndWorkItem = nil
            guard isHorizontalSwipeActive else { return }
            isHorizontalSwipeActive = false
            onSwipeEnded?()
        }
    }
}
