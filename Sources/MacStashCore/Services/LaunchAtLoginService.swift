import Foundation
import ServiceManagement

/// Single source of truth for managing the app's Launch at Login registration
/// via `SMAppService.mainApp`.
@MainActor
public final class LaunchAtLoginService {
    public static let shared = LaunchAtLoginService()

    private init() {}

    public var isEnabled: Bool {
        if #available(macOS 13.0, *) {
            return SMAppService.mainApp.status == .enabled
        }
        return false
    }

    @discardableResult
    public func setEnabled(_ enabled: Bool) -> Bool {
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    if SMAppService.mainApp.status != .enabled {
                        try SMAppService.mainApp.register()
                    }
                } else if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
                return true
            } catch {
                AppLogger.settings.error("Failed to update launch at login: \(error.localizedDescription)")
                return false
            }
        }
        return false
    }
}
