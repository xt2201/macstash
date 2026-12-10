import SwiftUI
import MacStashCore

/// Real-time 7-band audio spectrum equalizer rendered via GPU-backed SwiftUI `Canvas`.
/// Subscribes directly to `AudioSpectrumStore` so 60Hz updates never invalidate parent media cards.
public struct DancingVisualizerView: View {
    public let isPlaying: Bool
    public let volumeFraction: Float
    public let levelsOverride: [CGFloat]?
    public let primaryTint: Color
    public let secondaryTint: Color
    public let barWidth: CGFloat
    public let barSpacing: CGFloat
    public let maxHeight: CGFloat
    public let minHeight: CGFloat

    @ObservedObject private var spectrumStore = AudioSpectrumStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let barCount = AudioSpectrumEngine.bandCount
    private let reduceMotionFallback: [CGFloat] = [0.72, 0.58, 0.44, 0.36, 0.24, 0.14, 0.06]

    private var totalWidth: CGFloat {
        CGFloat(barCount) * barWidth + CGFloat(max(0, barCount - 1)) * barSpacing
    }

    public init(
        isPlaying: Bool,
        volumeFraction: Float = 0.8,
        levels: [CGFloat]? = nil,
        primaryTint: Color = NowPlayingManager.defaultPrimaryTint,
        secondaryTint: Color = NowPlayingManager.defaultSecondaryTint,
        barWidth: CGFloat = 2.4,
        barSpacing: CGFloat = 2.1,
        maxHeight: CGFloat = 22.0,
        minHeight: CGFloat = 2.4
    ) {
        self.isPlaying = isPlaying
        self.volumeFraction = volumeFraction
        self.levelsOverride = levels
        self.primaryTint = primaryTint
        self.secondaryTint = secondaryTint
        self.barWidth = barWidth
        self.barSpacing = barSpacing
        self.maxHeight = maxHeight
        self.minHeight = minHeight
    }

    public var body: some View {
        let activeLevels = resolvedLevels()
        Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            let count = barCount
            let midY = size.height * 0.5
            let contentWidth = CGFloat(count) * barWidth + CGFloat(max(0, count - 1)) * barSpacing
            let originX = max(0.0, (size.width - contentWidth) * 0.5)
            let cornerRadius = barWidth * 0.5

            let shading: GraphicsContext.Shading = if isPlaying {
                .linearGradient(
                    Gradient(colors: [primaryTint, secondaryTint]),
                    startPoint: CGPoint(x: 0.0, y: size.height),
                    endPoint: CGPoint(x: 0.0, y: 0.0)
                )
            } else {
                .color(primaryTint.opacity(0.38))
            }

            for index in 0..<count {
                let normalized = isPlaying ? max(0.0, min(1.0, activeLevels[index])) : 0.0
                let barHeight = max(minHeight, min(maxHeight, minHeight + normalized * (maxHeight - minHeight)))
                let x = originX + CGFloat(index) * (barWidth + barSpacing)
                let y = midY - barHeight * 0.5
                let rect = CGRect(x: x, y: y, width: barWidth, height: barHeight)
                let path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
                context.fill(path, with: shading)
            }
        }
        .frame(width: totalWidth, height: maxHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LocalizationService.shared.localized("corners.edgeVisualizerLabel"))
        .accessibilityValue(isPlaying ? LocalizationService.shared.localized("corners.media.play") : LocalizationService.shared.localized("corners.media.pause"))
    }

    private func resolvedLevels() -> [CGFloat] {
        if let override = levelsOverride, !override.isEmpty {
            if override.count == barCount {
                return override
            }
            return (0..<barCount).map { i in
                i < override.count ? override[i] : 0.0
            }
        }
        if isPlaying && reduceMotion {
            return reduceMotionFallback
        }
        let storeLevels = spectrumStore.levels
        if storeLevels.count == barCount {
            return storeLevels
        }
        return [CGFloat](repeating: 0.0, count: barCount)
    }
}
