import Foundation

/// Fast local persistence for the floating glass scratchpad drawer.
public struct ScratchpadData: Codable, Equatable, Sendable {
    public var text: String
    public var lastModified: Date

    public init(text: String = "", lastModified: Date = Date()) {
        self.text = text
        self.lastModified = lastModified
    }
}

public final class ScratchpadStorage: @unchecked Sendable {
    private let userDefaults: UserDefaults
    private let storageKey = "macstash.scratchpad.data"

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func load() -> ScratchpadData {
        guard let data = userDefaults.data(forKey: storageKey) else {
            return ScratchpadData()
        }
        do {
            return try JSONDecoder().decode(ScratchpadData.self, from: data)
        } catch {
            AppLogger.settings.warning("Failed to decode scratchpad data: \(error.localizedDescription)")
            return ScratchpadData()
        }
    }

    public func save(_ data: ScratchpadData) {
        do {
            let encoded = try JSONEncoder().encode(data)
            userDefaults.set(encoded, forKey: storageKey)
        } catch {
            AppLogger.settings.warning("Failed to encode scratchpad data: \(error.localizedDescription)")
        }
    }

    public func clear() {
        userDefaults.removeObject(forKey: storageKey)
    }
}
