import Foundation
import CoreGraphics

public enum ScreenshotMediaKind: String, Codable, Equatable, Hashable, Sendable {
    case image
    case video
}

public struct ScreenshotMediaItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let url: URL
    public let fileName: String
    public let kind: ScreenshotMediaKind
    public let fileSizeBytes: Int64
    public let createdAt: Date
    public let modifiedAt: Date
    public var durationSeconds: Double?
    public var pixelWidth: Int?
    public var pixelHeight: Int?

    public init(
        url: URL,
        fileName: String? = nil,
        kind: ScreenshotMediaKind,
        fileSizeBytes: Int64 = 0,
        createdAt: Date = Date(),
        modifiedAt: Date = Date(),
        durationSeconds: Double? = nil,
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil
    ) {
        self.id = url.path
        self.url = url
        self.fileName = fileName ?? url.lastPathComponent
        self.kind = kind
        self.fileSizeBytes = fileSizeBytes
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
        self.durationSeconds = durationSeconds
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

public enum ScreenshotFilterMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case images
    case videos
    case pinned

    public var id: String { rawValue }
}

public enum ScreenshotShelfLayoutMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case filmstrip
    case grid

    public var id: String { rawValue }
}

public enum ScreenshotFolderSource: Equatable, Sendable {
    case systemScreencapture(String)
    case custom(String)

    public var path: String {
        switch self {
        case .systemScreencapture(let p), .custom(let p):
            return p
        }
    }

    public var isSystemDefault: Bool {
        if case .systemScreencapture = self { return true }
        return false
    }
}

public struct ScreenshotShelfConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var useSystemScreencaptureFolder: Bool
    public var customFolderPath: String?
    public var customFolderBookmarkBase64: String?
    public var autoPeekOnNewCapture: Bool
    public var autoPeekDurationSeconds: TimeInterval
    public var autoPeekEdge: EdgePosition
    public var maxItems: Int
    public var layoutMode: ScreenshotShelfLayoutMode
    public var pinnedFilePaths: [String]
    public var hoverPreviewEnabled: Bool

    public init(
        isEnabled: Bool = Defaults.ScreenshotShelf.defaultEnabled,
        useSystemScreencaptureFolder: Bool = true,
        customFolderPath: String? = nil,
        customFolderBookmarkBase64: String? = nil,
        autoPeekOnNewCapture: Bool = true,
        autoPeekDurationSeconds: TimeInterval = Defaults.ScreenshotShelf.autoPeekDurationSeconds,
        autoPeekEdge: EdgePosition = .right,
        maxItems: Int = Defaults.ScreenshotShelf.defaultMaxItems,
        layoutMode: ScreenshotShelfLayoutMode = .filmstrip,
        pinnedFilePaths: [String] = [],
        hoverPreviewEnabled: Bool = true
    ) {
        self.isEnabled = isEnabled
        self.useSystemScreencaptureFolder = useSystemScreencaptureFolder
        self.customFolderPath = customFolderPath
        self.customFolderBookmarkBase64 = customFolderBookmarkBase64
        self.autoPeekOnNewCapture = autoPeekOnNewCapture
        self.autoPeekDurationSeconds = max(2.0, min(15.0, autoPeekDurationSeconds))
        self.autoPeekEdge = (autoPeekEdge == .left) ? .left : .right
        self.maxItems = max(12, min(100, maxItems))
        self.layoutMode = layoutMode
        self.pinnedFilePaths = pinnedFilePaths
        self.hoverPreviewEnabled = hoverPreviewEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let def = ScreenshotShelfConfig()
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? def.isEnabled
        let useSystem = try container.decodeIfPresent(Bool.self, forKey: .useSystemScreencaptureFolder) ?? def.useSystemScreencaptureFolder
        let customPath = try container.decodeIfPresent(String.self, forKey: .customFolderPath)
        let bookmark = try container.decodeIfPresent(String.self, forKey: .customFolderBookmarkBase64)
        let autoPeek = try container.decodeIfPresent(Bool.self, forKey: .autoPeekOnNewCapture) ?? def.autoPeekOnNewCapture
        let peekDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .autoPeekDurationSeconds) ?? def.autoPeekDurationSeconds
        let peekEdge = try container.decodeIfPresent(EdgePosition.self, forKey: .autoPeekEdge) ?? def.autoPeekEdge
        let maxItems = try container.decodeIfPresent(Int.self, forKey: .maxItems) ?? def.maxItems
        let layoutMode = try container.decodeIfPresent(ScreenshotShelfLayoutMode.self, forKey: .layoutMode) ?? def.layoutMode
        let pinnedPaths = try container.decodeIfPresent([String].self, forKey: .pinnedFilePaths) ?? def.pinnedFilePaths
        let hoverPreview = try container.decodeIfPresent(Bool.self, forKey: .hoverPreviewEnabled) ?? def.hoverPreviewEnabled

        self.init(
            isEnabled: isEnabled,
            useSystemScreencaptureFolder: useSystem,
            customFolderPath: customPath,
            customFolderBookmarkBase64: bookmark,
            autoPeekOnNewCapture: autoPeek,
            autoPeekDurationSeconds: peekDuration,
            autoPeekEdge: peekEdge,
            maxItems: maxItems,
            layoutMode: layoutMode,
            pinnedFilePaths: pinnedPaths,
            hoverPreviewEnabled: hoverPreview
        )
    }
}
