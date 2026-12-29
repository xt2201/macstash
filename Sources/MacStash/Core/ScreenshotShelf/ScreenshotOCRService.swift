import Foundation
import ImageIO
import Vision
import MacStashCore

public enum ScreenshotOCRError: Error, LocalizedError {
    case unreadableImage

    public var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "Unable to decode image for OCR."
        }
    }
}

public struct ScreenshotOCRResult: Sendable, Equatable {
    public let text: String
    public let blockCount: Int
    public let elapsedMs: Int
    public let fromCache: Bool
}

public actor ScreenshotOCRService {
    public static let shared = ScreenshotOCRService()

    private var cachedRecognitionLanguages: [String]?
    private var resultCache: [String: String] = [:]
    private let maxCacheEntries = 60

    public init() {}

    public func cachedText(for url: URL) -> String? {
        guard let key = Self.cacheKey(for: url) else { return nil }
        return resultCache[key]
    }

    public func recognizeText(from url: URL) async throws -> String {
        try await recognizeDetailed(from: url).text
    }

    public func recognizeDetailed(from url: URL) async throws -> ScreenshotOCRResult {
        let start = ProcessInfo.processInfo.systemUptime
        let cacheKey = Self.cacheKey(for: url)

        if let key = cacheKey, let hit = resultCache[key] {
            return ScreenshotOCRResult(text: hit, blockCount: hit.split(separator: "\n").count, elapsedMs: 0, fromCache: true)
        }

        let (cgImage, orientation) = try Self.loadOCRImage(at: url)

        let request = VNRecognizeTextRequest()
        if #available(macOS 13.0, *) {
            request.revision = VNRecognizeTextRequestRevision3
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = false

        let langs = resolveCachedLanguages(for: request)
        if !langs.isEmpty {
            request.recognitionLanguages = langs
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        try handler.perform([request])

        let observations = request.results ?? []
        let blocks: [OCRTextBlock] = observations.compactMap { obs in
            guard let top = obs.topCandidates(1).first else { return nil }
            let box = obs.boundingBox
            return OCRTextBlock(
                text: top.string,
                minX: Double(box.minX),
                midY: Double(box.midY),
                height: Double(box.height)
            )
        }

        let sortedLines = ScreenshotOCRPolicy.sortInReadingOrder(blocks)
        let joined = sortedLines.joined(separator: "\n")
        let elapsedMs = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)

        if let key = cacheKey {
            if resultCache.count >= maxCacheEntries, let firstKey = resultCache.keys.first {
                resultCache.removeValue(forKey: firstKey)
            }
            resultCache[key] = joined
        }

        AppLogger.screenshotShelf.debug(
            "OCR (Rev3) completed in \(elapsedMs)ms (\(observations.count) blocks -> \(sortedLines.count) lines) for \(url.lastPathComponent, privacy: .public)"
        )
        return ScreenshotOCRResult(text: joined, blockCount: observations.count, elapsedMs: elapsedMs, fromCache: false)
    }

    private func resolveCachedLanguages(for request: VNRecognizeTextRequest) -> [String] {
        if let cached = cachedRecognitionLanguages {
            return cached
        }
        do {
            let supported = try request.supportedRecognitionLanguages()
            let resolved = ScreenshotOCRPolicy.resolveRecognitionLanguages(supportedLanguages: supported)
            cachedRecognitionLanguages = resolved
            return resolved
        } catch {
            AppLogger.screenshotShelf.debug("Failed to query OCR supported languages: \(error.localizedDescription, privacy: .public)")
            return ["en-US", "vi-VN"]
        }
    }

    private static func cacheKey(for url: URL) -> String? {
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]) else {
            return nil
        }
        let mtime = Int64((values.contentModificationDate ?? .distantPast).timeIntervalSince1970 * 1000)
        let size = values.fileSize ?? 0
        return "\(url.path)|\(mtime)|\(size)"
    }

    private static func loadOCRImage(at url: URL) throws -> (CGImage, CGImagePropertyOrientation) {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            throw ScreenshotOCRError.unreadableImage
        }

        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let rawOrientation = (props?[kCGImagePropertyOrientation] as? NSNumber)?.uint32Value ?? 1
        let orientation = CGImagePropertyOrientation(rawValue: rawOrientation) ?? .up
        let maxDim = max(width, height)

        if maxDim > ScreenshotOCRPolicy.maxInputPixelDimension {
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: false,
                kCGImageSourceThumbnailMaxPixelSize: ScreenshotOCRPolicy.maxInputPixelDimension
            ]
            if let downsampled = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
                // Transform already applied when creating thumbnail
                return (downsampled, .up)
            }
        }

        guard let fullImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotOCRError.unreadableImage
        }
        return (fullImage, orientation)
    }
}
