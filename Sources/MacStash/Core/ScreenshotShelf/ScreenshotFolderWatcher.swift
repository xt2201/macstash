import Foundation
import Darwin
import MacStashCore

public final class ScreenshotFolderWatcher: @unchecked Sendable {
    public enum StartResult: Equatable, Sendable {
        case watching
        case permissionDenied
        case folderMissing
        case failed(Int32)
    }

    private let queue = DispatchQueue(label: "com.macstash.screenshot-watcher", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var debounceWorkItem: DispatchWorkItem?
    private var watchedPath: String?

    public init() {}

    deinit {
        let currentSource = source
        let currentWork = debounceWorkItem
        currentWork?.cancel()
        currentSource?.cancel()
    }

    @discardableResult
    public func start(watching url: URL, onChange: @escaping @Sendable () -> Void) -> StartResult {
        var result: StartResult = .watching
        queue.sync {
            stopLocked()

            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
                result = .folderMissing
                return
            }

            let fd = open(url.path, O_EVTONLY)
            if fd < 0 {
                let err = errno
                if err == EACCES || err == EPERM {
                    result = .permissionDenied
                } else if err == ENOENT {
                    result = .folderMissing
                } else {
                    result = .failed(err)
                }
                AppLogger.screenshotShelf.warning("Watcher failed to open \(url.path, privacy: .public) with errno \(err)")
                return
            }

            let newSource = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd,
                eventMask: [.write, .rename, .delete, .extend],
                queue: queue
            )
            newSource.setEventHandler { [weak self] in
                self?.scheduleDebouncedCallback(onChange)
            }
            newSource.setCancelHandler {
                close(fd)
            }
            source = newSource
            watchedPath = url.path
            newSource.resume()
            result = .watching
        }
        return result
    }

    public func stop() {
        queue.sync {
            stopLocked()
        }
    }

    private func stopLocked() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        source?.cancel()
        source = nil
        watchedPath = nil
    }

    private func scheduleDebouncedCallback(_ onChange: @escaping @Sendable () -> Void) {
        debounceWorkItem?.cancel()
        let item = DispatchWorkItem {
            onChange()
        }
        debounceWorkItem = item
        queue.asyncAfter(deadline: .now() + Defaults.ScreenshotShelf.watcherDebounceSeconds, execute: item)
    }
}
