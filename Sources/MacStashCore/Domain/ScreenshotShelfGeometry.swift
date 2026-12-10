import Foundation
import CoreGraphics

public enum ScreenshotShelfGeometry {
    public static func clampedShelfOrigin(
        anchorPoint: CGPoint,
        panelSize: CGSize,
        visibleFrame: CGRect,
        margin: CGFloat = 12.0
    ) -> CGPoint {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - margin)
        let preferredX = anchorPoint.x - (panelSize.width * 0.5)
        let clampedX = min(max(preferredX, minX), maxX)

        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - panelSize.height - margin)

        let belowCursorY = anchorPoint.y - panelSize.height - 16.0
        let preferredY: CGFloat
        if belowCursorY >= minY {
            preferredY = belowCursorY
        } else {
            let aboveCursorY = anchorPoint.y + 16.0
            preferredY = aboveCursorY <= maxY ? aboveCursorY : belowCursorY
        }

        let clampedY = min(max(preferredY, minY), maxY)
        return CGPoint(x: clampedX, y: clampedY)
    }

    public static func previewFrame(
        relativeTo shelfFrame: CGRect,
        previewSize: CGSize,
        visibleFrame: CGRect,
        gap: CGFloat = 10.0,
        margin: CGFloat = 12.0
    ) -> CGRect {
        let minX = visibleFrame.minX + margin
        let maxX = max(minX, visibleFrame.maxX - previewSize.width - margin)
        let centeredX = shelfFrame.midX - (previewSize.width * 0.5)
        let clampedX = min(max(centeredX, minX), maxX)

        let minY = visibleFrame.minY + margin
        let maxY = max(minY, visibleFrame.maxY - previewSize.height - margin)

        let aboveY = shelfFrame.maxY + gap
        let belowY = shelfFrame.minY - gap - previewSize.height

        let chosenY: CGFloat
        if aboveY <= maxY {
            chosenY = aboveY
        } else if belowY >= minY {
            chosenY = belowY
        } else {
            chosenY = maxY
        }

        return CGRect(
            x: clampedX,
            y: min(max(chosenY, minY), maxY),
            width: previewSize.width,
            height: previewSize.height
        )
    }

    public static func edgePeekFrame(
        edge: EdgePosition,
        panelSize: CGSize,
        visibleFrame: CGRect,
        inset: CGFloat = 14.0
    ) -> CGRect {
        let minX = visibleFrame.minX + inset
        let maxX = max(minX, visibleFrame.maxX - panelSize.width - inset)
        let x: CGFloat = (edge == .left) ? minX : maxX

        let minY = visibleFrame.minY + inset
        let maxY = max(minY, visibleFrame.maxY - panelSize.height - inset)
        let preferredY = visibleFrame.minY + 84.0
        let y = min(max(preferredY, minY), maxY)

        return CGRect(x: x, y: y, width: panelSize.width, height: panelSize.height)
    }
}
