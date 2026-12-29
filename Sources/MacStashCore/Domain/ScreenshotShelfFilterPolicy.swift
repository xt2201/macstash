import Foundation

public enum ScreenshotShelfFilterPolicy {
    public static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "webp", "tiff", "tif", "gif"
    ]

    public static let videoExtensions: Set<String> = [
        "mov", "mp4", "m4v", "webm"
    ]

    private static let ignoredExtensions: Set<String> = [
        "icloud", "tmp", "part", "download", "crdownload"
    ]

    public static func mediaKind(forFileName fileName: String) -> ScreenshotMediaKind? {
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix(".") else {
            return nil
        }

        let ext = (trimmed as NSString).pathExtension.lowercased()
        guard !ext.isEmpty, !ignoredExtensions.contains(ext) else {
            return nil
        }

        if imageExtensions.contains(ext) {
            return .image
        }
        if videoExtensions.contains(ext) {
            return .video
        }
        return nil
    }

    public static func filterAndSort(
        items: [ScreenshotMediaItem],
        mode: ScreenshotFilterMode,
        pinnedPaths: [String],
        maxItems: Int
    ) -> [ScreenshotMediaItem] {
        var pinRank: [String: Int] = [:]
        for (idx, path) in pinnedPaths.enumerated() where pinRank[path] == nil {
            pinRank[path] = idx
        }

        let filtered: [ScreenshotMediaItem]
        switch mode {
        case .all:
            filtered = items
        case .images:
            filtered = items.filter { $0.kind == .image }
        case .videos:
            filtered = items.filter { $0.kind == .video }
        case .pinned:
            filtered = items.filter { pinRank[$0.id] != nil }
        }

        let sorted = filtered.sorted { lhs, rhs in
            let lRank = pinRank[lhs.id]
            let rRank = pinRank[rhs.id]
            switch (lRank, rRank) {
            case let (l?, r?):
                return l < r
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            case (nil, nil):
                if lhs.modifiedAt != rhs.modifiedAt {
                    return lhs.modifiedAt > rhs.modifiedAt
                }
                if lhs.createdAt != rhs.createdAt {
                    return lhs.createdAt > rhs.createdAt
                }
                return lhs.fileName.localizedCaseInsensitiveCompare(rhs.fileName) == .orderedAscending
            }
        }

        return Array(sorted.prefix(max(1, maxItems)))
    }

    public static func formatDuration(_ seconds: Double) -> String {
        let clamped = max(0, Int(seconds.rounded(.down)))
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    public static func formatFileSize(_ bytes: Int64) -> String {
        let safeBytes = max(0, bytes)
        if safeBytes < 1024 {
            return "\(safeBytes) B"
        }
        let kb = Double(safeBytes) / 1024.0
        if kb < 1024.0 {
            return String(format: "%.0f KB", kb)
        }
        let mb = kb / 1024.0
        if mb < 1024.0 {
            return String(format: "%.1f MB", mb)
        }
        let gb = mb / 1024.0
        return String(format: "%.2f GB", gb)
    }
}

public struct OCRTextBlock: Equatable, Sendable {
    public let text: String
    public let minX: Double
    public let midY: Double
    public let height: Double

    public init(text: String, minX: Double, midY: Double, height: Double) {
        self.text = text
        self.minX = minX
        self.midY = midY
        self.height = height
    }
}

public enum ScreenshotOCRPolicy {
    public static let maxInputPixelDimension: Int = 3840
    public static let maxRecognitionLanguages: Int = 3

    /// Filters out hidden dotfiles and transient atomic-write staging names created by macOS Sequoia
    /// screencapture, Chromium downloads, or Finder copies.
    public static func isTransientFileName(_ fileName: String) -> Bool {
        let trimmed = fileName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if trimmed.hasPrefix(".") || trimmed.hasPrefix("~$") {
            return true
        }
        let ext = (trimmed as NSString).pathExtension.lowercased()
        let transientExts: Set<String> = ["tmp", "temp", "part", "partial", "download", "crdownload", "icloud"]
        return transientExts.contains(ext)
    }

    /// Groups normalized Vision OCR observations (origin at bottom-left, y upward) into visual
    /// horizontal rows and sorts each row left-to-right, rows top-to-bottom.
    public static func sortInReadingOrder(_ blocks: [OCRTextBlock]) -> [String] {
        let nonEmpty = blocks.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard nonEmpty.count > 1 else {
            return nonEmpty.map { $0.text }
        }

        let sortedByY = nonEmpty.sorted { $0.midY > $1.midY }
        var rows: [[OCRTextBlock]] = []

        for block in sortedByY {
            if let lastRowIdx = rows.indices.last {
                let row = rows[lastRowIdx]
                let rowMidY = row.reduce(0.0) { $0 + $1.midY } / Double(row.count)
                let avgHeight = row.reduce(0.0) { $0 + max(0.008, $1.height) } / Double(row.count)
                let tolerance = max(avgHeight, max(0.008, block.height)) * 0.55
                if abs(block.midY - rowMidY) <= tolerance {
                    rows[lastRowIdx].append(block)
                    continue
                }
            }
            rows.append([block])
        }

        return rows.map { row in
            row.sorted { $0.minX < $1.minX }
                .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
                .joined(separator: " ")
        }
    }

    /// Constrains Apple Vision OCR to explicit languages instead of scanning all ~25 scripts,
    /// avoiding multi-second full-script language detection stalls while preserving EN + VI accuracy.
    public static func resolveRecognitionLanguages(
        preferredLanguages: [String] = Locale.preferredLanguages,
        supportedLanguages: [String]
    ) -> [String] {
        guard !supportedLanguages.isEmpty else { return [] }

        var result: [String] = []
        let supportedLookup = Dictionary(
            supportedLanguages.map { ($0.lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )

        func appendIfSupported(_ candidate: String) {
            guard result.count < maxRecognitionLanguages else { return }
            let lowered = candidate.lowercased()
            if let exact = supportedLookup[lowered] {
                if !result.contains(exact) { result.append(exact) }
                return
            }
            let prefix = String(lowered.split(separator: "-").first ?? Substring(lowered))
            if let prefixMatch = supportedLanguages.first(where: {
                $0.lowercased() == prefix || $0.lowercased().hasPrefix(prefix + "-")
            }), !result.contains(prefixMatch) {
                result.append(prefixMatch)
            }
        }

        appendIfSupported("en-US")
        appendIfSupported("vi-VN")
        for lang in preferredLanguages {
            appendIfSupported(lang)
        }

        return result
    }
}
