import Foundation
import CoreServices
import Darwin
import MacStashCore

/// Watches a screenshot destination folder using CoreServices `FSEventStream` with file-level
/// granularity (`kFSEventStreamCreateFlagFileEvents`) so macOS Sequoia's atomic screenshot
/// renames are caught reliably with negligible CPU overhead. Falls back to `DispatchSource`
/// if an FSEventStream cannot be created.
public final class ScreenshotFolderWatcher: @unchecked Sendable {
    public enum StartResult: Equatable, Sendable {
        case watching
        case permissionDenied
        case folderMissing
        case failed(Int32)
    }

    private let queue = DispatchQueue(label: "com.macstash.screenshot-watcher", qos: .utility)
    private var streamRef: FSEventStreamRef?
    private var fallbackSource: DispatchSourceFileSystemObject?
    private var debounceWorkItem: DispatchWorkItem?
    private var watchedPath: String?
    private var onChangeCallback: (@Sendable () -> Void)?

    public init() {}

    deinit {
        stop()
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

            // Probe readability once upfront so TCC permission denials are surfaced cleanly
            let testFD = open(url.path, O_EVTONLY)
            if testFD < 0 {
                let err = errno
                if err == EACCES || err == EPERM {
                    result = .permissionDenied
                } else if err == ENOENT {
                    result = .folderMissing
                } else {
                    result = .failed(err)
                }
                AppLogger.screenshotShelf.warning("Watcher failed to access \(url.path, privacy: .public) errno=\(err)")
                return
            }
            close(testFD)

            watchedPath = url.path
            onChangeCallback = onChange

            if startFSEventsLocked(path: url.path) {
                result = .watching
                AppLogger.screenshotShelf.debug("FSEvents watcher started for \(url.path, privacy: .public)")
                return
            }

            // Fallback to DispatchSource vnode watcher if FSEventStream creation failed
            result = startDispatchSourceLocked(path: url.path, onChange: onChange)
        }
        return result
    }

    public func stop() {
        queue.sync {
            stopLocked()
        }
    }

    private func startFSEventsLocked(path: String) -> Bool {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagNoDefer
        )

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            fsEventsCallback,
            &context,
            [path as CFString] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.12,
            flags
        ) else {
            AppLogger.screenshotShelf.warning("FSEventStreamCreate failed for \(path, privacy: .public); falling back to DispatchSource")
            return false
        }

        FSEventStreamSetDispatchQueue(stream, queue)
        if !FSEventStreamStart(stream) {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return false
        }

        streamRef = stream
        return true
    }

    private func startDispatchSourceLocked(path: String, onChange: @escaping @Sendable () -> Void) -> StartResult {
        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else {
            let err = errno
            return (err == EACCES || err == EPERM) ? .permissionDenied : .failed(err)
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
        fallbackSource = newSource
        newSource.resume()
        return .watching
    }

    fileprivate func handleFSEvents(paths: [String], flags: [FSEventStreamEventFlags]) {
        guard let onChange = onChangeCallback else { return }

        var shouldRefresh = false
        for (idx, fullPath) in paths.enumerated() {
            let flag = idx < flags.count ? flags[idx] : 0
            // Ignore root-level rescan flags only if non-empty
            if (flag & FSEventStreamEventFlags(kFSEventStreamEventFlagMustScanSubDirs)) != 0
                || (flag & FSEventStreamEventFlags(kFSEventStreamEventFlagRootChanged)) != 0 {
                shouldRefresh = true
                break
            }

            let fileName = (fullPath as NSString).lastPathComponent
            if ScreenshotOCRPolicy.isTransientFileName(fileName) {
                continue
            }

            let interestingMask = FSEventStreamEventFlags(
                kFSEventStreamEventFlagItemCreated
                    | kFSEventStreamEventFlagItemRenamed
                    | kFSEventStreamEventFlagItemModified
                    | kFSEventStreamEventFlagItemRemoved
            )
            if (flag & interestingMask) != 0 && ScreenshotShelfFilterPolicy.mediaKind(forFileName: fileName) != nil {
                shouldRefresh = true
                break
            }
        }

        if shouldRefresh {
            scheduleDebouncedCallback(onChange)
        }
    }

    private func stopLocked() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil

        if let stream = streamRef {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            streamRef = nil
        }

        fallbackSource?.cancel()
        fallbackSource = nil
        watchedPath = nil
        onChangeCallback = nil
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

private func fsEventsCallback(
    streamRef: ConstFSEventStreamRef,
    clientCallBackInfo: UnsafeMutableRawPointer?,
    numEvents: Int,
    eventPaths: UnsafeMutableRawPointer,
    eventFlags: UnsafePointer<FSEventStreamEventFlags>,
    eventIds: UnsafePointer<FSEventStreamEventId>
) {
    guard let info = clientCallBackInfo else { return }
    let watcher = Unmanaged<ScreenshotFolderWatcher>.fromOpaque(info).takeUnretainedValue()

    let cfArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
    var paths: [String] = []
    var flags: [FSEventStreamEventFlags] = []
    paths.reserveCapacity(numEvents)
    flags.reserveCapacity(numEvents)

    for i in 0..<numEvents {
        if let rawPtr = CFArrayGetValueAtIndex(cfArray, i) {
            let cfStr = Unmanaged<CFString>.fromOpaque(rawPtr).takeUnretainedValue()
            paths.append(cfStr as String)
            flags.append(eventFlags[i])
        }
    }

    watcher.handleFSEvents(paths: paths, flags: flags)
}
