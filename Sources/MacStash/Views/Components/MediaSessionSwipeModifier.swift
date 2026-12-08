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

        public override func scrollWheel(with event: NSEvent) {
            guard isSwipeEnabled else {
                super.scrollWheel(with: event)
                return
            }

            if event.phase == .began || event.phase == .mayBegin {
                accumulatedDeltaY = 0.0
                didTriggerThisGesture = false
            }

            if event.phase == .ended || event.phase == .cancelled {
                accumulatedDeltaY = 0.0
                didTriggerThisGesture = false
                return
            }

            guard !didTriggerThisGesture else { return }

            let rawY = event.hasPreciseScrollingDeltas ? Double(event.scrollingDeltaY) : Double(event.deltaY * 10.0)
            let rawX = event.hasPreciseScrollingDeltas ? Double(event.scrollingDeltaX) : Double(event.deltaX * 10.0)
            guard abs(rawY) >= abs(rawX) else {
                super.scrollWheel(with: event)
                return
            }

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
                Task { @MainActor [weak self] in
                    if goNext {
                        self?.onSwipeNext?()
                    } else {
                        self?.onSwipePrevious?()
                    }
                }
            }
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
