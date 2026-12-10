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

    public init() {}

    public func recognizeText(from url: URL) async throws -> String {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw ScreenshotOCRError.unreadableImage
        }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = request.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: lines.joined(separator: "\n"))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}
