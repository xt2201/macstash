import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

/// Captures two-finger vertical trackpad swipes / mouse wheel scrolls on a media card header
/// to switch cleanly between concurrent audio sessions (1 switch per gesture).
public struct VerticalSwipePagerBackground: NSViewRepresentable {
    public let isEnabled: Bool
    public let onSwipeNext: @MainActor () -> Void
    public let onSwipePrevious: @MainActor () -> Void

    public init(
        isEnabled: Bool,
        onSwipeNext: @escaping @MainActor () -> Void,
        onSwipePrevious: @escaping @MainActor () -> Void
    ) {
        self.isEnabled = isEnabled
        self.onSwipeNext = onSwipeNext
        self.onSwipePrevious = onSwipePrevious
    }

    public func makeNSView(context: Context) -> SwipeScrollNSView {
        let view = SwipeScrollNSView()
        view.isSwipeEnabled = isEnabled
        view.onSwipeNext = onSwipeNext
        view.onSwipePrevious = onSwipePrevious
        return view
    }

    public func updateNSView(_ nsView: SwipeScrollNSView, context: Context) {
        nsView.isSwipeEnabled = isEnabled
        nsView.onSwipeNext = onSwipeNext
        nsView.onSwipePrevious = onSwipePrevious
    }

    public final class SwipeScrollNSView: NSView {
        var isSwipeEnabled: Bool = false
        var onSwipeNext: (@MainActor () -> Void)?
        var onSwipePrevious: (@MainActor () -> Void)?

        private var accumulatedDeltaY: Double = 0.0
        private var didTriggerThisGesture: Bool = false
        private var lastTriggerUptime: TimeInterval = 0.0
        nonisolated(unsafe) private var scrollMonitor: Any?

        deinit {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
        }

        // Remain invisible to mouse clicks, buttons, tooltips, and scrubbers
        public override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        public override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeScrollMonitor()
            guard window != nil else { return }

            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                guard let self = self else { return event }
                return self.handleScrollMonitorEvent(event)
            }
        }

        private func removeScrollMonitor() {
            if let monitor = scrollMonitor {
                NSEvent.removeMonitor(monitor)
                scrollMonitor = nil
            }
        }

        private func handleScrollMonitorEvent(_ event: NSEvent) -> NSEvent? {
            guard isSwipeEnabled,
                  !isHiddenOrHasHiddenAncestor,
                  let win = self.window,
                  event.window === win else {
                return event
            }

            let localPoint = convert(event.locationInWindow, from: nil)
            guard bounds.contains(localPoint) else {
                return event
            }

            if event.phase == .began || event.phase == .mayBegin {
                accumulatedDeltaY = 0.0
                didTriggerThisGesture = false
            }

            if event.phase == .ended || event.phase == .cancelled {
                let consumed = didTriggerThisGesture
                accumulatedDeltaY = 0.0
                didTriggerThisGesture = false
                return consumed ? nil : event
            }

            if event.hasPreciseScrollingDeltas && !event.momentumPhase.isEmpty {
                return didTriggerThisGesture ? nil : event
            }

            let rawY = event.hasPreciseScrollingDeltas ? Double(event.scrollingDeltaY) : Double(event.deltaY * 10.0)
            let rawX = event.hasPreciseScrollingDeltas ? Double(event.scrollingDeltaX) : Double(event.deltaX * 10.0)
            guard abs(rawY) >= abs(rawX), abs(rawY) > 0.01 else {
                return didTriggerThisGesture ? nil : event
            }

            guard !didTriggerThisGesture else { return nil }

            let normalized = ScrollInputPolicy.normalize(
                rawDeltaX: rawX,
                rawDeltaY: rawY,
                isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice
            )
            accumulatedDeltaY += normalized.y

            let now = ProcessInfo.processInfo.systemUptime
            let threshold = 22.0
            if abs(accumulatedDeltaY) >= threshold, (now - lastTriggerUptime) >= 0.28 {
                didTriggerThisGesture = true
                lastTriggerUptime = now
                let goNext = accumulatedDeltaY > 0
                accumulatedDeltaY = 0.0
                if goNext {
                    onSwipeNext?()
                } else {
                    onSwipePrevious?()
                }
            }
            return nil
        }
    }
}

/// Compact vertical page indicator dots rendered when multiple audio sessions are active.
public struct MediaSessionDotsIndicator: View {
    public let sessions: [NowPlayingSession]
    public let selectedID: String?
    public let tint: Color
    public let onSelect: (String, Int) -> Void

    public init(
        sessions: [NowPlayingSession],
        selectedID: String?,
        tint: Color,
        onSelect: @escaping (String, Int) -> Void
    ) {
        self.sessions = sessions
        self.selectedID = selectedID
        self.tint = tint
        self.onSelect = onSelect
    }

    public var body: some View {
        if sessions.count > 1 {
            let currentIdx = sessions.firstIndex(where: { $0.id == selectedID }) ?? 0
            VStack(spacing: 3) {
                ForEach(Array(sessions.prefix(5).enumerated()), id: \.element.id) { idx, session in
                    let isSelected = idx == currentIdx
                    Button {
                        onSelect(session.id, idx >= currentIdx ? 1 : -1)
                    } label: {
                        Capsule(style: .continuous)
                            .fill(isSelected ? tint : Color.primary.opacity(0.24))
                            .frame(width: 4, height: isSelected ? 10 : 4)
                            .animation(DSMotion.snappy(), value: isSelected)
                    }
                    .buttonStyle(.plain)
                    .help(session.appName.isEmpty ? session.title : "\(session.appName): \(session.title)")
                }
            }
            .padding(.vertical, 2)
        }
    }
}
