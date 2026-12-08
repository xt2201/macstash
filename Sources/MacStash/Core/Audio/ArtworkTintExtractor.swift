import AppKit
import SwiftUI

/// Extracts vibrant primary and secondary tint colors from album artwork via 12-bucket hue clustering.
public enum ArtworkTintExtractor {
    public static func extractDominantTint(
        from image: NSImage,
        defaultPrimary: Color,
        defaultSecondary: Color
    ) -> (primary: Color, secondary: Color) {
        let sampleSize = 24
        var pixelData = [UInt8](repeating: 0, count: sampleSize * sampleSize * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()

        guard let ctx = CGContext(
            data: &pixelData,
            width: sampleSize,
            height: sampleSize,
            bitsPerComponent: 8,
            bytesPerRow: sampleSize * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return (defaultPrimary, defaultSecondary)
        }

        var rect = NSRect(x: 0, y: 0, width: sampleSize, height: sampleSize)
        guard let cgImage = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return (defaultPrimary, defaultSecondary)
        }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

        let bucketCount = 12
        var bucketWeights = [Double](repeating: 0.0, count: bucketCount)
        var bucketHueSin = [Double](repeating: 0.0, count: bucketCount)
        var bucketHueCos = [Double](repeating: 0.0, count: bucketCount)
        var bucketSat = [Double](repeating: 0.0, count: bucketCount)
        var bucketBri = [Double](repeating: 0.0, count: bucketCount)

        var fallbackR = 0.0
        var fallbackG = 0.0
        var fallbackB = 0.0
        var fallbackWeight = 0.0

        for i in stride(from: 0, to: pixelData.count, by: 4) {
            let a = Double(pixelData[i + 3]) / 255.0
            guard a > 0.25 else { continue }

            let r = Double(pixelData[i]) / 255.0
            let g = Double(pixelData[i + 1]) / 255.0
            let b = Double(pixelData[i + 2]) / 255.0

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let delta = maxC - minC
            let brightness = maxC
            let saturation = maxC > 0.001 ? (delta / maxC) : 0.0

            if brightness > 0.12 && brightness < 0.96 {
                fallbackR += r
                fallbackG += g
                fallbackB += b
                fallbackWeight += 1.0
            }

            guard brightness > 0.15, saturation > 0.14 else { continue }
            if brightness > 0.94 && saturation < 0.25 { continue }

            var hue: Double = 0.0
            if delta > 0.0001 {
                if maxC == r {
                    hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0)
                } else if maxC == g {
                    hue = ((b - r) / delta) + 2.0
                } else {
                    hue = ((r - g) / delta) + 4.0
                }
                hue /= 6.0
                if hue < 0 { hue += 1.0 }
            }

            let weight = pow(saturation, 1.35) * pow(brightness, 0.85)
            let bucket = min(bucketCount - 1, max(0, Int(hue * Double(bucketCount))))
            let angle = hue * 2.0 * .pi

            bucketWeights[bucket] += weight
            bucketHueSin[bucket] += sin(angle) * weight
            bucketHueCos[bucket] += cos(angle) * weight
            bucketSat[bucket] += saturation * weight
            bucketBri[bucket] += brightness * weight
        }

        var bestBucket = 0
        var maxWeight = 0.0
        for b in 0..<bucketCount {
            if bucketWeights[b] > maxWeight {
                maxWeight = bucketWeights[b]
                bestBucket = b
            }
        }

        if maxWeight > 0.01 {
            let w = bucketWeights[bestBucket]
            var avgHue = atan2(bucketHueSin[bestBucket] / w, bucketHueCos[bestBucket] / w) / (2.0 * .pi)
            if avgHue < 0 { avgHue += 1.0 }

            let avgSat = bucketSat[bestBucket] / w
            let avgBri = bucketBri[bestBucket] / w

            let vibrantSat = max(0.68, min(1.0, avgSat * 1.25))
            let vibrantBri = max(0.88, min(1.0, avgBri * 1.18))

            let secondaryHue = (avgHue + 0.055).truncatingRemainder(dividingBy: 1.0)
            let secondarySat = max(0.55, min(0.95, vibrantSat * 0.88))
            let secondaryBri = min(1.0, vibrantBri * 1.08)

            let primaryNS = NSColor(hue: avgHue, saturation: vibrantSat, brightness: vibrantBri, alpha: 1.0)
            let secondaryNS = NSColor(hue: secondaryHue, saturation: secondarySat, brightness: secondaryBri, alpha: 1.0)
            return (Color(nsColor: primaryNS), Color(nsColor: secondaryNS))
        }

        if fallbackWeight > 0 {
            let r = fallbackR / fallbackWeight
            let g = fallbackG / fallbackWeight
            let b = fallbackB / fallbackWeight
            let ns = NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            ns.usingColorSpace(.sRGB)?.getHue(&h, saturation: &s, brightness: &v, alpha: &a)
            if s > 0.06 {
                let primaryNS = NSColor(hue: h, saturation: max(0.55, s * 1.4), brightness: max(0.85, v * 1.2), alpha: 1.0)
                let secondaryNS = NSColor(hue: fmod(h + 0.05, 1.0), saturation: max(0.45, s * 1.2), brightness: 0.98, alpha: 1.0)
                return (Color(nsColor: primaryNS), Color(nsColor: secondaryNS))
            }
        }

        return (defaultPrimary, defaultSecondary)
    }
}
