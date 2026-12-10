import Foundation

public enum ScreenshotFolderResolver {
    public static func readSystemScreencaptureLocation() -> String? {
        UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")
    }

    public static func resolveSystemScreencapturePath(
        suiteLocation: String?,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> String {
        let normalizedHome = normalizePath(homeDirectory)
        let defaultDesktop = normalizedHome + "/Desktop"

        guard let raw = suiteLocation?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return defaultDesktop
        }

        return expandTilde(in: raw, homeDirectory: normalizedHome)
    }

    public static func resolveActiveFolder(
        config: ScreenshotShelfConfig,
        systemLocation: String?,
        homeDirectory: String = FileManager.default.homeDirectoryForCurrentUser.path
    ) -> ScreenshotFolderSource {
        let normalizedHome = normalizePath(homeDirectory)
        if !config.useSystemScreencaptureFolder,
           let custom = config.customFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return .custom(expandTilde(in: custom, homeDirectory: normalizedHome))
        }

        let systemPath = resolveSystemScreencapturePath(
            suiteLocation: systemLocation,
            homeDirectory: normalizedHome
        )
        return .systemScreencapture(systemPath)
    }

    private static func expandTilde(in rawPath: String, homeDirectory: String) -> String {
        if rawPath == "~" {
            return homeDirectory
        }
        if rawPath.hasPrefix("~/") {
            let suffix = String(rawPath.dropFirst(2))
            return normalizePath(homeDirectory + "/" + suffix)
        }
        return normalizePath(rawPath)
    }

    private static func normalizePath(_ path: String) -> String {
        let standardized = (path as NSString).standardizingPath
        if standardized.count > 1 && standardized.hasSuffix("/") {
            return String(standardized.dropLast())
        }
        return standardized
    }
}
