import Foundation
import CoreGraphics

/// Computes smooth macOS-style cosine parabolic magnification across dock tiles.
public struct DockMagnificationEngine: Sendable {
    public init() {}

    /// Returns the scale factor (`1.0 ... maxMagnification`) for a tile centered at `tileCenter`.
    public func scaleFactor(
        tileCenter: CGFloat,
        cursorAxisPosition: CGFloat?,
        baseTileSize: CGFloat,
        maxMagnification: Double,
        influenceRadiusTiles: Double = 2.4
    ) -> CGFloat {
        guard let cursor = cursorAxisPosition,
              maxMagnification > 1.001,
              baseTileSize > 0 else {
            return 1.0
        }

        let maxRadius = max(baseTileSize, baseTileSize * CGFloat(influenceRadiusTiles))
        let distance = abs(cursor - tileCenter)
        guard distance < maxRadius else {
            return 1.0
        }

        let normalized = distance / maxRadius
        // Smooth raised-cosine curve: 1.0 at center, 0.0 at maxRadius with zero slope at boundaries
        let weight = 0.5 * (1.0 + cos(.pi * normalized))
        let delta = CGFloat(maxMagnification - 1.0) * weight
        return 1.0 + delta
    }

    /// Computes vertical lift offset (in points) for magnified icons anchored along an edge.
    public func liftOffset(scale: CGFloat, baseTileSize: CGFloat) -> CGFloat {
        guard scale > 1.0 else { return 0 }
        return (scale - 1.0) * baseTileSize * 0.42
    }
}

/// Pure geometric gating for whether a pointer inside the dock's hosting
/// view lies within the interactive dock chrome fringe.
///
/// At rest (`isTracking == false`), pointers in the empty magnification
/// headroom above/beside the chrome are ignored so icons do not pop early.
/// Once magnification is active (`isTracking == true`), the cross-axis
/// region expands by `activeCrossAxisHeadroom` so moving onto the upper
/// half of a magnified icon never collapses it out from under the cursor.
/// Along-axis bounds prevent empty transparent wings on fit-content docks
/// from running pointer polling across the entire screen edge.
public enum DockMagnificationFringePolicy {
    public static func containsPointer(
        _ point: CGPoint,
        hostingSize: CGSize,
        chromeSize: CGSize,
        placement: DockPlacement,
        alongAxisLeadingInset: CGFloat = 0,
        alongAxisTrailingInset: CGFloat = 0,
        activeAlongAxisGrowth: CGFloat = 0,
        activeAlongAxisOffset: CGFloat = 0,
        activeCrossAxisHeadroom: CGFloat = 0,
        isTracking: Bool,
        alongAxisMargin: CGFloat = 12
    ) -> Bool {
        guard chromeSize.width > 0, chromeSize.height > 0 else {
            return true
        }

        let headroom = isTracking ? max(0, activeCrossAxisHeadroom) : 0
        let inCrossAxis: Bool
        switch placement {
        case .fixedBottom, .floating:
            inCrossAxis = point.y >= hostingSize.height - (chromeSize.height + headroom)
        case .fixedTop:
            inCrossAxis = point.y <= chromeSize.height + headroom
        case .fixedLeft:
            inCrossAxis = point.x <= chromeSize.width + headroom
        case .fixedRight:
            inCrossAxis = point.x >= hostingSize.width - (chromeSize.width + headroom)
        }
        guard inCrossAxis else { return false }

        let totalAxisLength = placement.isVertical ? hostingSize.height : hostingSize.width
        let paddedSpan = max(0, totalAxisLength - alongAxisLeadingInset - alongAxisTrailingInset)
        guard paddedSpan > 0 else { return true }

        let baseChromeAxis = placement.isVertical ? chromeSize.height : chromeSize.width
        let growth = isTracking ? max(0, activeAlongAxisGrowth) : 0
        let effectiveChromeAxis = min(paddedSpan, baseChromeAxis + growth)
        let center = alongAxisLeadingInset + paddedSpan / 2 + (isTracking ? activeAlongAxisOffset : 0)
        let halfSpan = effectiveChromeAxis / 2 + max(0, alongAxisMargin)
        let axisCoordinate = placement.isVertical ? point.y : point.x

        return axisCoordinate >= center - halfSpan && axisCoordinate <= center + halfSpan
    }
}
