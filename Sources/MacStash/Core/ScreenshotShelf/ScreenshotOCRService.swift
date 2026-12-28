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

public actor ScreenshotOCRService {
    public static let shared = ScreenshotOCRService()

    private var cachedRecognitionLanguages: [String]?

    public init() {}

    public func recognizeText(from url: URL) async throws -> String {
        let start = ProcessInfo.processInfo.systemUptime
        let cgImage = try Self.loadOCRImage(at: url)

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = false

        let langs = resolveCachedLanguages(for: request)
        if !langs.isEmpty {
            request.recognitionLanguages = langs
        }

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try handler.perform([request])

        let observations = request.results ?? []
        let lines = observations.compactMap { $0.topCandidates(1).first?.string }
        let elapsedMs = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
        AppLogger.screenshotShelf.debug(
            "OCR completed in \(elapsedMs)ms (\(observations.count) blocks) for \(url.lastPathComponent, privacy: .public)"
        )
        return lines.joined(separator: "\n")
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

    private static func loadOCRImage(at url: URL) throws -> CGImage {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            throw ScreenshotOCRError.unreadableImage
        }

        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (props?[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let height = (props?[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        let maxDim = max(width, height)

        if maxDim > ScreenshotOCRPolicy.maxInputPixelDimension {
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: false,
                kCGImageSourceThumbnailMaxPixelSize: ScreenshotOCRPolicy.maxInputPixelDimension
            ]
            if let downsampled = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
                return downsampled
            }
        }

        guard let fullImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotOCRError.unreadableImage
        }
        return fullImage
    }
}
