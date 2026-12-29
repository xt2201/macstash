import Foundation
import AppKit
import MacStashCore

extension ScreenshotShelfManager {
    // MARK: - Selection & Navigation

    public func resolvedActionItems(primaryItem: ScreenshotMediaItem?) -> [ScreenshotMediaItem] {
        if let primary = primaryItem {
            if selectedIDs.contains(primary.id) && selectedIDs.count > 1 {
                return filteredItems.filter { selectedIDs.contains($0.id) }
            }
            return [primary]
        }
        if !selectedIDs.isEmpty {
            let selected = filteredItems.filter { selectedIDs.contains($0.id) }
            if !selected.isEmpty { return selected }
        }
        if let idx = focusedIndex, filteredItems.indices.contains(idx) {
            return [filteredItems[idx]]
        }
        return []
    }

    public func selectSingle(_ item: ScreenshotMediaItem) {
        selectedIDs = [item.id]
        focusedIndex = filteredItems.firstIndex(where: { $0.id == item.id })
    }

    public func toggleSelection(_ item: ScreenshotMediaItem) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
        focusedIndex = filteredItems.firstIndex(where: { $0.id == item.id })
    }

    public func selectRange(to item: ScreenshotMediaItem) {
        let list = filteredItems
        guard let targetIdx = list.firstIndex(where: { $0.id == item.id }) else { return }
        let anchor = focusedIndex ?? 0
        let low = max(0, min(anchor, targetIdx))
        let high = min(list.count - 1, max(anchor, targetIdx))
        for idx in low...high {
            selectedIDs.insert(list[idx].id)
        }
        focusedIndex = targetIdx
    }

    // MARK: - User Actions

    public func copyItems(_ targetItems: [ScreenshotMediaItem]) {
        guard !targetItems.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()

        if targetItems.count == 1, let single = targetItems.first, single.kind == .image,
           let nsImage = NSImage(contentsOf: single.url) {
            let item = NSPasteboardItem()
            item.setString(single.url.absoluteString, forType: .fileURL)
            if single.url.pathExtension.lowercased() == "png",
               let pngData = try? Data(contentsOf: single.url) {
                item.setData(pngData, forType: .png)
            } else if let tiffData = nsImage.tiffRepresentation,
                      let rep = NSBitmapImageRep(data: tiffData),
                      let pngData = rep.representation(using: .png, properties: [:]) {
                item.setData(pngData, forType: .png)
            }
            if let tiffData = nsImage.tiffRepresentation {
                item.setData(tiffData, forType: .tiff)
            }
            pasteboard.writeObjects([item])
            showToast(localized("shelf.toast.copied"), style: .success)
        } else {
            let urls = targetItems.map { $0.url as NSURL }
            pasteboard.writeObjects(urls)
            if targetItems.count == 1 {
                showToast(localized("shelf.toast.copied"), style: .success)
            } else {
                showToast(String(format: localized("shelf.toast.copiedMultiple"), targetItems.count), style: .success)
            }
        }
        markCopiedFeedback(for: targetItems.map(\.id))
        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
    }

    public func copyFilePath(_ item: ScreenshotMediaItem) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(item.url.path, forType: .string)
        showToast(localized("shelf.toast.copiedPath"), style: .success)
        markCopiedFeedback(for: [item.id])
        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
    }

    public func runOCR(for item: ScreenshotMediaItem) {
        guard item.kind == .image else { return }
        guard ocrStatuses[item.id] != .processing else { return }

        ocrResetWorkItems[item.id]?.cancel()
        ocrResetWorkItems.removeValue(forKey: item.id)
        ocrStatuses[item.id] = .processing
        showToast(localized("shelf.toast.ocrProcessing"), style: .processing, autoDismiss: false)
        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)

        let itemID = item.id
        let url = item.url
        Task { [weak self] in
            do {
                let text = try await ScreenshotOCRService.shared.recognizeText(from: url)
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                await MainActor.run {
                    guard let self else { return }
                    if trimmed.isEmpty {
                        self.ocrStatuses[itemID] = .empty
                        self.showToast(self.localized("shelf.toast.ocrEmpty"), style: .warning, duration: 2.6)
                    } else {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(trimmed, forType: .string)
                        let snippet = Self.compactOCRPreview(trimmed, maxLength: 32)
                        self.ocrStatuses[itemID] = .succeeded(charCount: trimmed.count, preview: snippet)
                        self.showToast(
                            String(format: self.localized("shelf.toast.ocrSuccessSnippet"), trimmed.count, snippet),
                            style: .success,
                            duration: 3.2
                        )
                        HapticManager.shared.performBoundaryClick(intensity: AppState.shared.effectiveHapticIntensity)
                    }
                    self.onOCRCompleted?(itemID)
                    self.scheduleOCRStatusReset(for: itemID, after: 2.8)
                }
            } catch {
                AppLogger.screenshotShelf.warning("OCR failed for \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                await MainActor.run {
                    guard let self else { return }
                    self.ocrStatuses[itemID] = .failed
                    self.showToast(self.localized("shelf.toast.ocrFailed"), style: .error, duration: 2.6)
                    self.onOCRCompleted?(itemID)
                    self.scheduleOCRStatusReset(for: itemID, after: 2.6)
                }
            }
        }
    }

    public func togglePin(for item: ScreenshotMediaItem) {
        var pins = AppState.shared.settings.screenshotShelfConfig.pinnedFilePaths
        if let idx = pins.firstIndex(of: item.id) {
            pins.remove(at: idx)
        } else {
            pins.insert(item.id, at: 0)
        }
        AppState.shared.settings.screenshotShelfConfig.pinnedFilePaths = pins
        currentConfig.pinnedFilePaths = pins
        HapticManager.shared.performDetentTick(intensity: AppState.shared.effectiveHapticIntensity)
    }

    public func trashItems(_ targetItems: [ScreenshotMediaItem]) {
        guard !targetItems.isEmpty else { return }
        var trashedCount = 0
        for item in targetItems {
            do {
                try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                trashedCount += 1
            } catch {
                AppLogger.screenshotShelf.warning("Failed to trash \(item.fileName, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        if trashedCount > 0 {
            let trashedIDs = Set(targetItems.map(\.id))
            selectedIDs.subtract(trashedIDs)
            if let activePeek = activePeekItem, trashedIDs.contains(activePeek.id) {
                activePeekItem = nil
            }
            showToast(localized("shelf.toast.trashed"), style: .success)
            HapticManager.shared.performBoundaryClick(intensity: AppState.shared.effectiveHapticIntensity)
            refresh(triggerAutoPeek: false)
        }
    }

    public func revealInFinder(_ targetItems: [ScreenshotMediaItem]) {
        guard !targetItems.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(targetItems.map(\.url))
    }

    public func openActiveFolderInFinder() {
        guard !resolvedFolderPath.isEmpty else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: resolvedFolderPath, isDirectory: true))
    }

    public func openItem(_ item: ScreenshotMediaItem) {
        NSWorkspace.shared.open(item.url)
    }

    public func shareItems(_ targetItems: [ScreenshotMediaItem], from view: NSView?) {
        guard !targetItems.isEmpty, let view else { return }
        let picker = NSSharingServicePicker(items: targetItems.map(\.url))
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    public func chooseCustomFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        if !resolvedFolderPath.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: resolvedFolderPath, isDirectory: true)
        }
        if panel.runModal() == .OK, let url = panel.url {
            var bookmarkBase64: String?
            do {
                let data = try url.bookmarkData(options: [.withSecurityScope])
                bookmarkBase64 = data.base64EncodedString()
            } catch {
                AppLogger.screenshotShelf.warning("Could not create folder bookmark: \(error.localizedDescription, privacy: .public)")
            }
            var cfg = AppState.shared.settings.screenshotShelfConfig
            cfg.useSystemScreencaptureFolder = false
            cfg.customFolderPath = url.path
            cfg.customFolderBookmarkBase64 = bookmarkBase64
            AppState.shared.settings.screenshotShelfConfig = cfg
        }
    }

    public func resetToSystemFolder() {
        var cfg = AppState.shared.settings.screenshotShelfConfig
        cfg.useSystemScreencaptureFolder = true
        AppState.shared.settings.screenshotShelfConfig = cfg
    }

    public func openFilesAndFoldersPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders") {
            NSWorkspace.shared.open(url)
        }
    }

    public func triggerQuickCapture(mode: QuickCaptureMode) {
        let folder = resolvedFolderPath.isEmpty
            ? ScreenshotFolderResolver.resolveSystemScreencapturePath(suiteLocation: nil)
            : resolvedFolderPath

        switch mode {
        case .record:
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.screenshot.launcher") {
                NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration())
            } else {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
                process.arguments = ["-b", "com.apple.screenshot.launcher"]
                do {
                    try process.run()
                } catch {
                    AppLogger.screenshotShelf.warning("Failed to open Screenshot utility: \(error.localizedDescription, privacy: .public)")
                }
            }
        case .area, .window:
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
            let fileName = "Screenshot \(formatter.string(from: Date())).png"
            let destPath = URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent(fileName).path

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = (mode == .window) ? ["-iW", destPath] : ["-i", destPath]
            do {
                try process.run()
            } catch {
                AppLogger.screenshotShelf.warning("Failed to run screencapture: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    public func showToast(
        _ message: String,
        style: ShelfToast.Style = .success,
        autoDismiss: Bool = true,
        duration: TimeInterval = 2.4
    ) {
        toastClearWorkItem?.cancel()
        toast = ShelfToast(message: message, style: style)
        guard autoDismiss else {
            toastClearWorkItem = nil
            return
        }
        let item = DispatchWorkItem { [weak self] in
            self?.toast = nil
        }
        toastClearWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    private func markCopiedFeedback(for itemIDs: [String]) {
        for id in itemIDs {
            copyResetWorkItems[id]?.cancel()
            copiedItemIDs.insert(id)
            let work = DispatchWorkItem { [weak self] in
                self?.copiedItemIDs.remove(id)
                self?.copyResetWorkItems.removeValue(forKey: id)
            }
            copyResetWorkItems[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: work)
        }
    }

    private func scheduleOCRStatusReset(for itemID: String, after delay: TimeInterval) {
        ocrResetWorkItems[itemID]?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.ocrStatuses.removeValue(forKey: itemID)
            self?.ocrResetWorkItems.removeValue(forKey: itemID)
        }
        ocrResetWorkItems[itemID] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private static func compactOCRPreview(_ text: String, maxLength: Int) -> String {
        let singleLine = text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard singleLine.count > maxLength else { return singleLine }
        let idx = singleLine.index(singleLine.startIndex, offsetBy: maxLength)
        return String(singleLine[..<idx]) + "..."
    }

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }
}
