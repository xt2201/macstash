import Foundation
import CoreGraphics

/// Pure geometric layout and polar hit-testing engine for the Radial App Launcher wheel.
/// Uses SwiftUI/screen-relative top-down offsets where -pi/2 is 12 o'clock and angles increase clockwise.
public enum RadialWheelGeometry {
    /// Center angle in radians for slot `index` out of `count` slots, starting at 12 o'clock (-pi/2) clockwise.
    public static func slotAngle(index: Int, count: Int) -> Double {
        guard count > 0 else { return -.pi / 2.0 }
        let step = (2.0 * .pi) / Double(count)
        return (-.pi / 2.0) + (Double(index) * step)
    }

    /// Returns the (x, y) offset from wheel center for slot `index` at `ringRadius`.
    public static func slotCenter(index: Int, count: Int, ringRadius: CGFloat) -> CGPoint {
        let angle = slotAngle(index: index, count: count)
        return CGPoint(
            x: ringRadius * CGFloat(cos(angle)),
            y: ringRadius * CGFloat(sin(angle))
        )
    }

    /// Returns the angular wedge bounds (start, end) in radians for slot `index`.
    public static func wedgeAngles(index: Int, count: Int) -> (start: Double, end: Double) {
        guard count > 0 else { return (0, 2.0 * .pi) }
        let center = slotAngle(index: index, count: count)
        let halfStep = .pi / Double(count)
        return (center - halfStep, center + halfStep)
    }

    /// Maps a cursor offset from the wheel center (SwiftUI y-down coordinates) to a slot index.
    /// Returns `nil` when `count <= 0` or the cursor lies inside `deadZoneRadius`.
    /// Outer radial flicks beyond the wheel rim still resolve cleanly via polar ray-casting.
    public static func selectedSlotIndex(
        cursorOffset: CGPoint,
        count: Int,
        deadZoneRadius: CGFloat
    ) -> Int? {
        guard count > 0 else { return nil }
        let distance = hypot(cursorOffset.x, cursorOffset.y)
        guard distance >= deadZoneRadius else { return nil }
        if count == 1 { return 0 }

        // Angle relative to 12 o'clock (-pi/2), normalized to [0, 2*pi) clockwise.
        let rawAngle = atan2(Double(cursorOffset.y), Double(cursorOffset.x))
        let shifted = rawAngle + (.pi / 2.0)
        let step = (2.0 * .pi) / Double(count)
        let normalized = (shifted + step / 2.0).truncatingRemainder(dividingBy: 2.0 * .pi)
        let positiveAngle = normalized < 0 ? normalized + (2.0 * .pi) : normalized
        let index = Int(floor(positiveAngle / step)) % count
        return max(0, min(count - 1, index))
    }

    /// Clamps the wheel's AppKit bottom-left panel origin within `visibleFrame` with `margin`.
    public static func clampedWheelOrigin(
        anchorCenter: CGPoint,
        wheelDiameter: CGFloat,
        visibleFrame: CGRect,
        margin: CGFloat = 12.0
    ) -> CGPoint {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - wheelDiameter - margin)
        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - wheelDiameter - margin)

        let rawX = anchorCenter.x - (wheelDiameter / 2.0)
        let rawY = anchorCenter.y - (wheelDiameter / 2.0)
        return CGPoint(
            x: min(maxX, max(minX, rawX)),
            y: min(maxY, max(minY, rawY))
        )
    }

    /// Computes the minimum center-to-center or edge-to-edge clearance between adjacent slots.
    public static func minimumSlotClearance(
        count: Int,
        ringRadius: CGFloat,
        iconSize: CGFloat
    ) -> CGFloat {
        guard count > 1 else { return ringRadius * 2.0 - iconSize }
        let chord = 2.0 * ringRadius * CGFloat(sin(.pi / Double(count)))
        return chord - iconSize
    }

    /// Matches a pressed A-Z key against items: explicit `customShortcutKey` first, then `displayName` prefix.
    public static func matchLetterKey(_ key: String, items: [RadialLauncherItem]) -> Int? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard trimmed.count == 1 else { return nil }

        if let explicitIndex = items.firstIndex(where: {
            ($0.customShortcutKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmed
        }) {
            return explicitIndex
        }

        return items.firstIndex(where: {
            $0.displayName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix(trimmed)
        })
    }
}
