import Foundation
import MacStashCore

/// Manages the lifecycle and stdio framing of the `/usr/bin/perl` `now-playing.pl` bridge process
/// loading `libMacStashNowPlaying.dylib` inside a platform binary for macOS 15+ MediaRemote access.
@MainActor
final class NowPlayingHelperBridge {
    private var helperProcess: Process?
    private var stdinPipe: Pipe?
    private var stdoutPipe: Pipe?
    private var stdoutBuffer = Data()
    private var restartWorkItem: DispatchWorkItem?
    private var isShuttingDown = false
    private var consecutiveRestartFailures = 0
    private static let maxConsecutiveRestarts = 5
    private let writeQueue = DispatchQueue(label: "com.macstash.nowplaying.stdin", qos: .userInitiated)

    var onJSONLine: ((Data) -> Void)?
    var onFallbackNeeded: (() -> Void)?

    var isRunning: Bool {
        helperProcess?.isRunning == true
    }

    func resolveHelperPaths() -> (scriptPath: String, dylibPath: String)? {
        let fm = FileManager.default

        var scriptCandidates: [String] = []
        if let bundledScript = Bundle.main.path(forResource: "now-playing", ofType: "pl") {
            scriptCandidates.append(bundledScript)
        }
        if let resURL = Bundle.main.resourceURL {
            scriptCandidates.append(resURL.appendingPathComponent("now-playing.pl").path)
            scriptCandidates.append(resURL.appendingPathComponent("MacStash_MacStash.bundle/now-playing.pl").path)
            scriptCandidates.append(resURL.appendingPathComponent("MacStash_MacStash.bundle/Contents/Resources/now-playing.pl").path)
        }
        if let execURL = Bundle.main.executableURL {
            let contentsURL = execURL.deletingLastPathComponent().deletingLastPathComponent()
            scriptCandidates.append(contentsURL.appendingPathComponent("Resources/now-playing.pl").path)
        }
        scriptCandidates.append("/Applications/Stash.app/Contents/Resources/now-playing.pl")
        scriptCandidates.append(fm.currentDirectoryPath + "/Sources/MacStash/Resources/now-playing.pl")

        var dylibCandidates: [String] = []
        if let fwPath = Bundle.main.privateFrameworksPath {
            dylibCandidates.append((fwPath as NSString).appendingPathComponent("libMacStashNowPlaying.dylib"))
        }
        if let execURL = Bundle.main.executableURL {
            let contentsURL = execURL.deletingLastPathComponent().deletingLastPathComponent()
            dylibCandidates.append(contentsURL.appendingPathComponent("Frameworks/libMacStashNowPlaying.dylib").path)
            dylibCandidates.append(execURL.deletingLastPathComponent().appendingPathComponent("libMacStashNowPlaying.dylib").path)
        }
        dylibCandidates.append("/Applications/Stash.app/Contents/Frameworks/libMacStashNowPlaying.dylib")
        dylibCandidates.append(fm.currentDirectoryPath + "/.build/release/libMacStashNowPlaying.dylib")
        dylibCandidates.append(fm.currentDirectoryPath + "/.build/debug/libMacStashNowPlaying.dylib")
        dylibCandidates.append(fm.currentDirectoryPath + "/.build/arm64-apple-macosx/release/libMacStashNowPlaying.dylib")

        guard let scriptPath = scriptCandidates.first(where: { fm.isReadableFile(atPath: $0) }),
              let dylibPath = dylibCandidates.first(where: { fm.isReadableFile(atPath: $0) }) else {
            return nil
        }

        return (scriptPath, dylibPath)
    }

    func startIfPossible() {
        guard !isShuttingDown, helperProcess == nil else { return }
        guard let paths = resolveHelperPaths() else {
            AppLogger.audio.warning("NowPlaying helper paths not found; using fallback MediaRemote loader")
            onFallbackNeeded?()
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        proc.arguments = [paths.scriptPath, paths.dylibPath, "watch_all"]

        let inPipe = Pipe()
        let outPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice

        outPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            DispatchQueue.main.async { [weak self] in
                self?.consumeStdoutChunk(data)
            }
        }

        proc.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.stdoutPipe?.fileHandleForReading.readabilityHandler = nil
                self.helperProcess = nil
                self.stdinPipe = nil
                self.stdoutPipe = nil
                guard !self.isShuttingDown else { return }
                self.consecutiveRestartFailures += 1
                guard self.consecutiveRestartFailures <= Self.maxConsecutiveRestarts else {
                    AppLogger.audio.warning("NowPlaying Perl bridge exceeded max restarts; falling back to in-process MediaRemote")
                    self.onFallbackNeeded?()
                    return
                }
                let backoff = min(30.0, 1.5 * pow(2.0, Double(self.consecutiveRestartFailures - 1)))
                let item = DispatchWorkItem { [weak self] in
                    self?.startIfPossible()
                }
                self.restartWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + backoff, execute: item)
            }
        }

        do {
            try proc.run()
            self.helperProcess = proc
            self.stdinPipe = inPipe
            self.stdoutPipe = outPipe
            AppLogger.audio.info("Started NowPlaying Perl bridge with dylib at \(paths.dylibPath, privacy: .public)")
        } catch {
            AppLogger.audio.error("Failed to launch NowPlaying Perl bridge: \(error.localizedDescription, privacy: .public)")
            onFallbackNeeded?()
        }
    }

    func resetFailureCounter() {
        consecutiveRestartFailures = 0
    }

    func sendCommand(_ cmd: String) -> Bool {
        guard let proc = helperProcess, proc.isRunning, let pipe = stdinPipe else {
            return false
        }
        let line = cmd.hasSuffix("\n") ? cmd : (cmd + "\n")
        guard let data = line.data(using: .utf8) else { return false }
        let handle = pipe.fileHandleForWriting
        writeQueue.async {
            do {
                try handle.write(contentsOf: data)
            } catch {
                // Pipe closed during helper restart; terminationHandler handles recovery
            }
        }
        return true
    }

    func shutdown() {
        isShuttingDown = true
        restartWorkItem?.cancel()
        restartWorkItem = nil
        stdoutPipe?.fileHandleForReading.readabilityHandler = nil
        if let proc = helperProcess, proc.isRunning {
            proc.terminate()
        }
        helperProcess = nil
        stdinPipe = nil
        stdoutPipe = nil
    }

    private func consumeStdoutChunk(_ chunk: Data) {
        stdoutBuffer.append(chunk)
        while let newlineRange = stdoutBuffer.range(of: Data([0x0A])) {
            let lineData = stdoutBuffer.subdata(in: 0..<newlineRange.lowerBound)
            stdoutBuffer.removeSubrange(0..<newlineRange.upperBound)
            if !lineData.isEmpty {
                onJSONLine?(lineData)
            }
        }
    }
}
