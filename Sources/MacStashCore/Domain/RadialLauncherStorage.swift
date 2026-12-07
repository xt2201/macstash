import Foundation

/// Atomic JSON persistence for `RadialLauncherConfig` with corrupt-file quarantine.
public final class RadialLauncherStorage: @unchecked Sendable {
    private let fileURL: URL
    private let lock = NSLock()

    public init(fileURL: URL? = nil) {
        if let customURL = fileURL {
            self.fileURL = customURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
            let dir = appSupport.appendingPathComponent("MacStash", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("radial_launcher.json")
        }
    }

    public var hasSavedConfig: Bool {
        lock.lock()
        defer { lock.unlock() }
        return FileManager.default.fileExists(atPath: fileURL.path)
    }

    public func load() -> RadialLauncherConfig {
        lock.lock()
        defer { lock.unlock() }

        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return RadialLauncherConfig()
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            return try decoder.decode(RadialLauncherConfig.self, from: data)
        } catch {
            AppLogger.settings.error("Failed to load radial_launcher.json: \(error.localizedDescription, privacy: .public)")
            quarantineCorruptFile()
            return RadialLauncherConfig()
        }
    }

    public func save(_ config: RadialLauncherConfig) {
        lock.lock()
        defer { lock.unlock() }

        do {
            let dir = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(config)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            AppLogger.settings.error("Failed to save radial_launcher.json: \(error.localizedDescription, privacy: .public)")
        }
    }

    public func exportJSONData(from config: RadialLauncherConfig) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(config)
    }

    public func importJSONData(_ data: Data) throws -> RadialLauncherConfig {
        let decoder = JSONDecoder()
        return try decoder.decode(RadialLauncherConfig.self, from: data)
    }

    private func quarantineCorruptFile() {
        let timestamp = Int(Date().timeIntervalSince1970)
        let backupURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent("radial_launcher.corrupted.\(timestamp).json")
        do {
            if FileManager.default.fileExists(atPath: backupURL.path) {
                try FileManager.default.removeItem(at: backupURL)
            }
            try FileManager.default.moveItem(at: fileURL, to: backupURL)
        } catch {
            AppLogger.settings.warning("Failed to quarantine corrupt radial_launcher.json: \(error.localizedDescription, privacy: .public)")
        }
    }
}
