import Foundation

public enum TrackpadZone: Equatable, Hashable, Sendable {
    case topButton(index: Int)
    case leftSlider
    case rightSlider
    case bottomBar
    case centerCanvas
    case deadZone
}

/// Shared single-source-of-truth zone geometry used by both hit-testing and HUD rendering.
/// Coordinate space is normalized `[0, 1]^2` with origin `(0, 0)` at bottom-left.
public struct TrackpadZoneLayout: Equatable, Codable, Sendable {
    public var topStripHeight: Double
    public var leftSliderWidth: Double
    public var rightSliderWidth: Double
    public var bottomBarHeight: Double
    public var edgeDeadZone: Double
    public var zoneHysteresis: Double

    public init(
        topStripHeight: Double = Defaults.TrackpadPad.topStripHeight,
        leftSliderWidth: Double = Defaults.TrackpadPad.leftSliderWidth,
        rightSliderWidth: Double = Defaults.TrackpadPad.rightSliderWidth,
        bottomBarHeight: Double = Defaults.TrackpadPad.bottomBarHeight,
        edgeDeadZone: Double = Defaults.TrackpadPad.edgeDeadZone,
        zoneHysteresis: Double = Defaults.TrackpadPad.zoneHysteresis
    ) {
        self.topStripHeight = max(0.10, min(0.30, topStripHeight))
        self.leftSliderWidth = max(0.08, min(0.28, leftSliderWidth))
        self.rightSliderWidth = max(0.08, min(0.28, rightSliderWidth))
        self.bottomBarHeight = max(0.08, min(0.28, bottomBarHeight))
        self.edgeDeadZone = max(0.0, min(0.08, edgeDeadZone))
        self.zoneHysteresis = max(0.0, min(0.08, zoneHysteresis))
    }

    public var usableMinX: Double { edgeDeadZone }
    public var usableMaxX: Double { 1.0 - edgeDeadZone }
    public var usableMinY: Double { edgeDeadZone }
    public var usableMaxY: Double { 1.0 - edgeDeadZone }

    public var topStripRect: TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: usableMinX,
            minY: max(bottomBarHeight + 0.1, 1.0 - topStripHeight),
            maxX: usableMaxX,
            maxY: usableMaxY
        )
    }

    public var bottomBarRect: TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: usableMinX,
            minY: usableMinY,
            maxX: usableMaxX,
            maxY: min(1.0 - topStripHeight - 0.1, bottomBarHeight)
        )
    }

    public var leftSliderRect: TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: usableMinX,
            minY: bottomBarRect.maxY,
            maxX: usableMinX + leftSliderWidth,
            maxY: topStripRect.minY
        )
    }

    public var rightSliderRect: TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: usableMaxX - rightSliderWidth,
            minY: bottomBarRect.maxY,
            maxX: usableMaxX,
            maxY: topStripRect.minY
        )
    }

    public var centerCanvasRect: TrackpadNormalizedRect {
        TrackpadNormalizedRect(
            minX: leftSliderRect.maxX,
            minY: bottomBarRect.maxY,
            maxX: rightSliderRect.minX,
            maxY: topStripRect.minY
        )
    }

    public func topButtonRect(index: Int, count: Int) -> TrackpadNormalizedRect {
        let clampedCount = max(1, count)
        let clampedIndex = max(0, min(clampedCount - 1, index))
        let strip = topStripRect
        let gap = 0.012
        let totalGap = gap * Double(max(0, clampedCount - 1))
        let slotWidth = max(0.01, (strip.width - totalGap) / Double(clampedCount))
        let minX = strip.minX + Double(clampedIndex) * (slotWidth + gap)
        return TrackpadNormalizedRect(
            minX: minX,
            minY: strip.minY,
            maxX: min(strip.maxX, minX + slotWidth),
            maxY: strip.maxY
        )
    }

    public func zone(
        at point: TrackpadPoint,
        buttonCount: Int,
        lockedZone: TrackpadZone? = nil
    ) -> TrackpadZone {
        guard point.isFinite else { return .deadZone }

        // Keep locked sliders/buttons sticky within hysteresis to eliminate edge jitter
        if let locked = lockedZone {
            switch locked {
            case .leftSlider:
                if leftSliderRect.expandedBy(dx: zoneHysteresis, dy: zoneHysteresis).contains(point) {
                    return .leftSlider
                }
            case .rightSlider:
                if rightSliderRect.expandedBy(dx: zoneHysteresis, dy: zoneHysteresis).contains(point) {
                    return .rightSlider
                }
            case .bottomBar:
                if bottomBarRect.expandedBy(dx: zoneHysteresis, dy: zoneHysteresis).contains(point) {
                    return .bottomBar
                }
            case .topButton(let idx):
                let safeCount = max(1, buttonCount)
                if idx >= 0, idx < safeCount,
                   topButtonRect(index: idx, count: safeCount).expandedBy(dx: zoneHysteresis, dy: zoneHysteresis).contains(point) {
                    return .topButton(index: idx)
                }
            case .centerCanvas, .deadZone:
                break
            }
        }

        if point.x < usableMinX || point.x > usableMaxX || point.y < usableMinY || point.y > usableMaxY {
            return .deadZone
        }

        if topStripRect.contains(point) {
            let safeCount = max(1, buttonCount)
            for idx in 0..<safeCount {
                let rect = topButtonRect(index: idx, count: safeCount)
                if rect.contains(point) {
                    return .topButton(index: idx)
                }
            }
            let relativeX = (point.x - topStripRect.minX) / max(0.001, topStripRect.width)
            let fallbackIdx = max(0, min(safeCount - 1, Int(relativeX * Double(safeCount))))
            return .topButton(index: fallbackIdx)
        }

        if bottomBarRect.contains(point) {
            return .bottomBar
        }

        if leftSliderRect.contains(point) {
            return .leftSlider
        }

        if rightSliderRect.contains(point) {
            return .rightSlider
        }

        return .centerCanvas
    }

    public func normalizedVerticalValue(forY y: Double) -> Double {
        let minY = leftSliderRect.minY
        let maxY = leftSliderRect.maxY
        let span = max(0.001, maxY - minY)
        return max(0.0, min(1.0, (y - minY) / span))
    }

    public func normalizedHorizontalValue(forX x: Double) -> Double {
        let minX = bottomBarRect.minX
        let maxX = bottomBarRect.maxX
        let span = max(0.001, maxX - minX)
        return max(0.0, min(1.0, (x - minX) / span))
    }
}
