import SwiftUI
import AppKit

/// AppKit mouse-tracking overlay for horizontal audio scrubbers inside NSPopover and non-activating panels.
/// Uses `window?.trackEvents` instead of SwiftUI `DragGesture` so single clicks and continuous drags
/// work reliably without losing capture when cursor moves vertically off the slim bar or over non-key panels.
public struct ScrubberInteractionOverlay: NSViewRepresentable {
    public let isEnabled: Bool
    public let thumbRadius: CGFloat
    public let onHoverChanged: @MainActor (Bool) -> Void
    public let onScrubChanged: @MainActor (Double) -> Void
    public let onScrubEnded: @MainActor (Double) -> Void

    public init(
        isEnabled: Bool,
        thumbRadius: CGFloat = 4.0,
        onHoverChanged: @escaping @MainActor (Bool) -> Void,
        onScrubChanged: @escaping @MainActor (Double) -> Void,
        onScrubEnded: @escaping @MainActor (Double) -> Void
    ) {
        self.isEnabled = isEnabled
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
        view.isScrubbingEnabled = isEnabled
        view.thumbRadius = thumbRadius
        view.onHoverChanged = onHoverChanged
        view.onScrubChanged = onScrubChanged
        view.onScrubEnded = onScrubEnded
    }

    public final class ScrubberTrackNSView: NSView {
        var isScrubbingEnabled: Bool = true
        var thumbRadius: CGFloat = 4.0
        var onHoverChanged: (@MainActor (Bool) -> Void)?
        var onScrubChanged: (@MainActor (Double) -> Void)?
        var onScrubEnded: (@MainActor (Double) -> Void)?

        private var trackingArea: NSTrackingArea?

        public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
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
