import Foundation
import AppKit
import AVFoundation
import ImageIO
import QuickLookThumbnailing
import MacStashCore

public actor ScreenshotThumbnailCache {
    public static let shared = ScreenshotThumbnailCache()

    private final class CachedCGImage: @unchecked Sendable {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let cache: NSCache<NSString, CachedCGImage> = {
        let c = NSCache<NSString, CachedCGImage>()
        c.countLimit = Defaults.ScreenshotShelf.thumbnailCacheCountLimit
        c.totalCostLimit = Defaults.ScreenshotShelf.thumbnailCacheMemoryBytes
        return c
    }()

    private var metadataCache: [String: (duration: Double?, pixelWidth: Int?, pixelHeight: Int?)] = [:]
    private var activeJobs: Int = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {}

    public func purgeMemoryCache() {
        cache.removeAllObjects()
        metadataCache.removeAll()
    }

    public func cachedCGImage(for item: ScreenshotMediaItem, maxPixelSize: Int) -> CGImage? {
        let key = cacheKey(for: item, maxPixelSize: maxPixelSize)
        return cache.object(forKey: key as NSString)?.image
    }

    public func thumbnailCGImage(for item: ScreenshotMediaItem, maxPixelSize: Int) async -> CGImage? {
        let key = cacheKey(for: item, maxPixelSize: maxPixelSize)
        if let cached = cache.object(forKey: key as NSString)?.image {
            return cached
        }

        await acquireSlot()
        defer { releaseSlot() }

        if Task.isCancelled { return nil }
        if let cached = cache.object(forKey: key as NSString)?.image {
            return cached
        }

        let generated: CGImage?
        switch item.kind {
        case .image:
            generated = Self.decodeImageThumbnail(url: item.url, maxPixelSize: maxPixelSize)
        case .video:
            generated = await Self.decodeVideoThumbnail(url: item.url, maxPixelSize: maxPixelSize)
        }

        if let cgImage = generated {
            let cost = cgImage.bytesPerRow * cgImage.height
            cache.setObject(CachedCGImage(cgImage), forKey: key as NSString, cost: max(1, cost))
        }
        return generated
    }

    public func loadMetadata(for item: ScreenshotMediaItem) async -> (duration: Double?, pixelWidth: Int?, pixelHeight: Int?) {
        let metaKey = "\(item.id)|\(Int64(item.modifiedAt.timeIntervalSince1970))|\(item.fileSizeBytes)"
        if let cached = metadataCache[metaKey] {
            return cached
        }

        let result: (duration: Double?, pixelWidth: Int?, pixelHeight: Int?)
        switch item.kind {
        case .image:
            result = Self.readImageDimensions(url: item.url)
        case .video:
            result = await Self.readVideoMetadata(url: item.url)
        }

        metadataCache[metaKey] = result
        return result
    }

    private func cacheKey(for item: ScreenshotMediaItem, maxPixelSize: Int) -> String {
        "\(item.id)|\(Int64(item.modifiedAt.timeIntervalSince1970))|\(item.fileSizeBytes)|\(maxPixelSize)"
    }

    private func acquireSlot() async {
        if activeJobs < Defaults.ScreenshotShelf.thumbnailMaxConcurrentJobs {
            activeJobs += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
        activeJobs += 1
    }

    private func releaseSlot() {
        activeJobs = max(0, activeJobs - 1)
        if !waiters.isEmpty && activeJobs < Defaults.ScreenshotShelf.thumbnailMaxConcurrentJobs {
            let next = waiters.removeFirst()
            next.resume()
        }
    }

    private static func decodeImageThumbnail(url: URL, maxPixelSize: Int) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func decodeVideoThumbnail(url: URL, maxPixelSize: Int) async -> CGImage? {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity

        do {
            let targetTime = CMTime(seconds: 0.1, preferredTimescale: 600)
            let (cgImage, _) = try await generator.image(at: targetTime)
            return cgImage
        } catch {
            AppLogger.screenshotShelf.debug("AVAssetImageGenerator fallback for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }

        return await quickLookThumbnailCGImage(url: url, maxPixelSize: maxPixelSize)
    }

    private static func quickLookThumbnailCGImage(url: URL, maxPixelSize: Int) async -> CGImage? {
        let size = CGSize(width: maxPixelSize, height: maxPixelSize)
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: size,
            scale: 2.0,
            representationTypes: .thumbnail
        )
        return await withCheckedContinuation { continuation in
            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { rep, _ in
                continuation.resume(returning: rep?.cgImage)
            }
        }
    }

    private static func readImageDimensions(url: URL) -> (Double?, Int?, Int?) {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return (nil, nil, nil)
        }
        let width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue
        let height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue
        return (nil, width, height)
    }

    private static func readVideoMetadata(url: URL) async -> (Double?, Int?, Int?) {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: false])
        var durationSeconds: Double?
        var width: Int?
        var height: Int?

        do {
            let duration = try await asset.load(.duration)
            let secs = CMTimeGetSeconds(duration)
            if secs.isFinite && secs > 0 {
                durationSeconds = secs
            }
            let tracks = try await asset.loadTracks(withMediaType: .video)
            if let track = tracks.first {
                let naturalSize = try await track.load(.naturalSize)
                let transform = try await track.load(.preferredTransform)
                let transformed = naturalSize.applying(transform)
                width = Int(abs(transformed.width).rounded())
                height = Int(abs(transformed.height).rounded())
            }
        } catch {
            AppLogger.screenshotShelf.debug("Video metadata read failed for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }

        return (durationSeconds, width, height)
    }
}
