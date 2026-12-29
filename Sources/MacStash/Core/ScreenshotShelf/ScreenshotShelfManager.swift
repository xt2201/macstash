import Foundation
import AppKit
import SwiftUI
import MacStashCore

@MainActor
public final class ScreenshotShelfManager: ObservableObject {
    public static let shared = ScreenshotShelfManager()

    public enum AccessState: Equatable {
        case idle
        case ready
        case permissionDenied(URL)
        case folderMissing(URL)
    }

    public enum QuickCaptureMode {
        case area
        case window
        case record
    }

    public enum OCRItemStatus: Equatable {
        case processing
        case succeeded(charCount: Int, preview: String)
        case empty
        case failed
    }

    public struct ShelfToast: Equatable {
        public enum Style: Equatable {
            case processing
            case success
            case warning
            case error
        }

        public let message: String
        public let style: Style

        public init(message: String, style: Style) {
            self.message = message
            self.style = style
        }
    }

    @Published public private(set) var items: [ScreenshotMediaItem] = []
    @Published public var selectedIDs: Set<String> = []
    @Published public var focusedIndex: Int? = nil
    @Published public var filterMode: ScreenshotFilterMode = .all
    @Published public var layoutMode: ScreenshotShelfLayoutMode = .filmstrip
    @Published public private(set) var accessState: AccessState = .idle
    @Published public var isPresented: Bool = false
    @Published public var isPinnedOpen: Bool = false
    @Published public var hoveredItem: ScreenshotMediaItem? = nil
    @Published public var activePeekItem: ScreenshotMediaItem? = nil
    @Published public internal(set) var toast: ShelfToast? = nil
    @Published public internal(set) var ocrStatuses: [String: OCRItemStatus] = [:]
    @Published public internal(set) var copiedItemIDs: Set<String> = []
    @Published public var isDraggingOut: Bool = false
    @Published public private(set) var resolvedFolderPath: String = ""
    @Published public private(set) var systemDetectedPath: String = ""
    @Published public private(set) var isUsingSystemFolder: Bool = true

    public var onNewCaptureDetected: (@MainActor (ScreenshotMediaItem) -> Void)?
    public var onOCRCompleted: (@MainActor (String) -> Void)?

    private let watcher = ScreenshotFolderWatcher()
    private var activeSecurityScopedURL: URL?
    var currentConfig: ScreenshotShelfConfig = ScreenshotShelfConfig()
    private var featureEnabled: Bool = true
    private var knownFilePaths: Set<String> = []
    private var hasCompletedBaselineScan: Bool = false
    var toastClearWorkItem: DispatchWorkItem?
    var ocrResetWorkItems: [String: DispatchWorkItem] = [:]
    var copyResetWorkItems: [String: DispatchWorkItem] = [:]
    private var scanGeneration: Int = 0

    private init() {}

    public var filteredItems: [ScreenshotMediaItem] {
        ScreenshotShelfFilterPolicy.filterAndSort(
            items: items,
            mode: filterMode,
            pinnedPaths: currentConfig.pinnedFilePaths,
            maxItems: currentConfig.maxItems
        )
    }

    public func isPinned(_ item: ScreenshotMediaItem) -> Bool {
        currentConfig.pinnedFilePaths.contains(item.id)
    }

    public func isOCRProcessing(_ itemID: String) -> Bool {
        ocrStatuses[itemID] == .processing
    }

    public var isAnyOCRProcessing: Bool {
        ocrStatuses.values.contains { $0 == .processing }
    }

    public func applySettings(isEnabled: Bool, config: ScreenshotShelfConfig) {
        let folderChanged = currentConfig.useSystemScreencaptureFolder != config.useSystemScreencaptureFolder
            || currentConfig.customFolderPath != config.customFolderPath
            || currentConfig.customFolderBookmarkBase64 != config.customFolderBookmarkBase64
        let peekChanged = currentConfig.autoPeekOnNewCapture != config.autoPeekOnNewCapture
        let enabledChanged = featureEnabled != isEnabled || currentConfig.isEnabled != config.isEnabled

        featureEnabled = isEnabled
        currentConfig = config
        if layoutMode != config.layoutMode && !isPresented {
            layoutMode = config.layoutMode
        }

        refreshFolderDisplayState()

        if !isEnabled || !config.isEnabled {
            watcher.stop()
            releaseSecurityScopedAccess()
            return
        }

        if folderChanged || peekChanged || enabledChanged {
            hasCompletedBaselineScan = false
            knownFilePaths.removeAll()
            if isPresented || config.autoPeekOnNewCapture {
                startWatchingAndRefresh(triggerAutoPeek: false)
            } else {
                watcher.stop()
            }
        }
    }

    public func startIfAutoPeekEnabled() {
        let settings = AppState.shared.settings
        featureEnabled = settings.isScreenshotShelfEnabled
        currentConfig = settings.screenshotShelfConfig
        layoutMode = currentConfig.layoutMode
        refreshFolderDisplayState()

        guard featureEnabled, currentConfig.isEnabled, currentConfig.autoPeekOnNewCapture else {
            return
        }
        startWatchingAndRefresh(triggerAutoPeek: false)
    }

    public func refreshFolderDisplayState() {
        let sysLocation = ScreenshotFolderResolver.readSystemScreencaptureLocation()
        systemDetectedPath = ScreenshotFolderResolver.resolveSystemScreencapturePath(suiteLocation: sysLocation)
        let source = ScreenshotFolderResolver.resolveActiveFolder(config: currentConfig, systemLocation: sysLocation)
        resolvedFolderPath = source.path
        isUsingSystemFolder = source.isSystemDefault
    }

    public func prepareForPresentation() {
        layoutMode = currentConfig.layoutMode
        refreshFolderDisplayState()
        startWatchingAndRefresh(triggerAutoPeek: false)
    }

    public func refresh(triggerAutoPeek: Bool = false) {
        startWatchingAndRefresh(triggerAutoPeek: triggerAutoPeek)
    }

    public func shutdown() {
        watcher.stop()
        releaseSecurityScopedAccess()
        toastClearWorkItem?.cancel()
        ocrResetWorkItems.values.forEach { $0.cancel() }
        ocrResetWorkItems.removeAll()
        copyResetWorkItems.values.forEach { $0.cancel() }
        copyResetWorkItems.removeAll()
        Task {
            await ScreenshotThumbnailCache.shared.purgeMemoryCache()
        }
    }

    private func startWatchingAndRefresh(triggerAutoPeek: Bool) {
        let targetURL = resolveTargetFolderURL()
        resolvedFolderPath = targetURL.path

        let watchResult = watcher.start(watching: targetURL) { [weak self] in
            Task { @MainActor [weak self] in
                self?.scanDirectory(at: targetURL, triggerAutoPeek: true)
            }
        }

        switch watchResult {
        case .watching:
            scanDirectory(at: targetURL, triggerAutoPeek: triggerAutoPeek)
        case .permissionDenied:
            accessState = .permissionDenied(targetURL)
            items = []
        case .folderMissing:
            accessState = .folderMissing(targetURL)
            items = []
        case .failed:
            scanDirectory(at: targetURL, triggerAutoPeek: triggerAutoPeek)
        }
    }

    private func resolveTargetFolderURL() -> URL {
        refreshFolderDisplayState()
        if !currentConfig.useSystemScreencaptureFolder,
           let base64 = currentConfig.customFolderBookmarkBase64,
           let data = Data(base64Encoded: base64) {
            var isStale = false
            do {
                let url = try URL(
                    resolvingBookmarkData: data,
                    options: [.withSecurityScope],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
                if activeSecurityScopedURL?.path != url.path {
                    releaseSecurityScopedAccess()
                    if url.startAccessingSecurityScopedResource() {
                        activeSecurityScopedURL = url
                    }
                }
                if isStale, let refreshed = try? url.bookmarkData(options: [.withSecurityScope]) {
                    AppState.shared.settings.screenshotShelfConfig.customFolderBookmarkBase64 = refreshed.base64EncodedString()
                }
                return url
            } catch {
                AppLogger.screenshotShelf.warning("Failed to resolve folder bookmark: \(error.localizedDescription, privacy: .public)")
            }
        } else {
            releaseSecurityScopedAccess()
        }
        return URL(fileURLWithPath: resolvedFolderPath, isDirectory: true)
    }

    private func releaseSecurityScopedAccess() {
        if let url = activeSecurityScopedURL {
            url.stopAccessingSecurityScopedResource()
            activeSecurityScopedURL = nil
        }
    }

    private func scanDirectory(at folderURL: URL, triggerAutoPeek: Bool) {
        scanGeneration += 1
        let expectedGen = scanGeneration
        let maxScanLimit = max(60, currentConfig.maxItems * 2)

        Task.detached(priority: .userInitiated) {
            let scanResult = Self.performDirectoryScan(at: folderURL, limit: maxScanLimit)
            await MainActor.run { [weak self] in
                guard let self, self.scanGeneration == expectedGen else { return }
                self.applyScanResult(scanResult, folderURL: folderURL, triggerAutoPeek: triggerAutoPeek)
            }
        }
    }

    private nonisolated static func performDirectoryScan(
        at folderURL: URL,
        limit: Int
    ) -> Result<[ScreenshotMediaItem], Error> {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folderURL.path, isDirectory: &isDir), isDir.boolValue else {
            return .failure(NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError))
        }

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isHiddenKey,
            .fileSizeKey,
            .creationDateKey,
            .contentModificationDateKey
        ]

        do {
            let urls = try FileManager.default.contentsOfDirectory(
                at: folderURL,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            )

            var parsed: [ScreenshotMediaItem] = []
            parsed.reserveCapacity(min(urls.count, limit))

            for fileURL in urls {
                let fileName = fileURL.lastPathComponent
                if ScreenshotOCRPolicy.isTransientFileName(fileName) {
                    continue
                }
                guard let kind = ScreenshotShelfFilterPolicy.mediaKind(forFileName: fileName) else {
                    continue
                }
                let values = try? fileURL.resourceValues(forKeys: Set(keys))
                if values?.isHidden == true { continue }
                if let isRegular = values?.isRegularFile, !isRegular { continue }

                let size = Int64(values?.fileSize ?? 0)
                if size <= 0 { continue }

                let created = values?.creationDate ?? values?.contentModificationDate ?? Date.distantPast
                let modified = values?.contentModificationDate ?? created

                parsed.append(
                    ScreenshotMediaItem(
                        url: fileURL,
                        fileName: fileURL.lastPathComponent,
                        kind: kind,
                        fileSizeBytes: size,
                        createdAt: created,
                        modifiedAt: modified
                    )
                )
            }

            parsed.sort { $0.modifiedAt > $1.modifiedAt }
            if parsed.count > limit {
                parsed = Array(parsed.prefix(limit))
            }
            return .success(parsed)
        } catch {
            return .failure(error)
        }
    }

    private func applyScanResult(
        _ result: Result<[ScreenshotMediaItem], Error>,
        folderURL: URL,
        triggerAutoPeek: Bool
    ) {
        switch result {
        case .success(let scanned):
            accessState = .ready
            let previousPaths = knownFilePaths
            let hadBaseline = hasCompletedBaselineScan
            knownFilePaths = Set(scanned.map(\.id))
            hasCompletedBaselineScan = true

            let existingMeta = Dictionary(uniqueKeysWithValues: items.map { ($0.id, ($0.durationSeconds, $0.pixelWidth, $0.pixelHeight)) })
            items = scanned.map { item in
                var updated = item
                if let meta = existingMeta[item.id] {
                    updated.durationSeconds = meta.0
                    updated.pixelWidth = meta.1
                    updated.pixelHeight = meta.2
                }
                return updated
            }

            let validIDs = Set(items.map(\.id))
            selectedIDs = selectedIDs.intersection(validIDs)
            if let focused = focusedIndex, focused >= filteredItems.count {
                focusedIndex = filteredItems.isEmpty ? nil : (filteredItems.count - 1)
            }

            if triggerAutoPeek && hadBaseline && currentConfig.autoPeekOnNewCapture && !isPresented {
                let cutoff = Date().addingTimeInterval(-15.0)
                let newestAdded = scanned.first { item in
                    !previousPaths.contains(item.id) && max(item.createdAt, item.modifiedAt) >= cutoff
                }
                if let newest = newestAdded {
                    activePeekItem = newest
                    onNewCaptureDetected?(newest)
                }
            }

        case .failure(let error):
            let nsErr = error as NSError
            if nsErr.domain == NSCocoaErrorDomain && nsErr.code == NSFileReadNoPermissionError {
                accessState = .permissionDenied(folderURL)
            } else if nsErr.domain == NSPOSIXErrorDomain && (nsErr.code == Int(EPERM) || nsErr.code == Int(EACCES)) {
                accessState = .permissionDenied(folderURL)
            } else if nsErr.domain == NSCocoaErrorDomain && nsErr.code == NSFileReadNoSuchFileError {
                accessState = .folderMissing(folderURL)
            } else {
                AppLogger.screenshotShelf.warning("Directory scan failed: \(error.localizedDescription, privacy: .public)")
            }
            items = []
        }
    }

    public func updateMetadata(for itemID: String, duration: Double?, width: Int?, height: Int?) {
        guard let idx = items.firstIndex(where: { $0.id == itemID }) else { return }
        if items[idx].durationSeconds == duration && items[idx].pixelWidth == width && items[idx].pixelHeight == height {
            return
        }
        items[idx].durationSeconds = duration
        items[idx].pixelWidth = width
        items[idx].pixelHeight = height
    }
}
