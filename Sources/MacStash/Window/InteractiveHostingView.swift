import AppKit
import SwiftUI

/// Reusable NSHostingView subclass that automatically accepts first-mouse events.
/// This prevents clicks on floating panels from being consumed or discarded as window-activation clicks.
public final class InteractiveHostingView<Content: View>: NSHostingView<Content> {
    public var circularHitTestRadius: CGFloat?

    public required init(rootView: Content) {
        super.init(rootView: rootView)
        self.sizingOptions = []
    }

    @available(*, unavailable)
    @MainActor @preconcurrency public dynamic required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    public override func hitTest(_ point: NSPoint) -> NSView? {
        if let radius = circularHitTestRadius {
            let localPoint = superview != nil ? convert(point, from: superview) : point
            let center = NSPoint(x: bounds.midX, y: bounds.midY)
            let dist = hypot(localPoint.x - center.x, localPoint.y - center.y)
            guard dist <= radius else { return nil }
        }
        return super.hitTest(point)
    }
}
