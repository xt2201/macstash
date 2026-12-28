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

public enum ScreenshotOCRPolicy {
    public static let maxInputPixelDimension: Int = 3840
    public static let maxRecognitionLanguages: Int = 3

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
