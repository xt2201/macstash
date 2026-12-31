import AppKit
@preconcurrency import ApplicationServices
import UserNotifications
import MacStashCore

@MainActor
public final class SystemPermissionService: ObservableObject {
    public static let shared = SystemPermissionService()

    @Published public private(set) var isAccessibilityGranted: Bool = false
    @Published public private(set) var isInputMonitoringGranted: Bool = false
    @Published public private(set) var isNotificationGranted: Bool = false
    @Published public private(set) var isLaunchAtLoginEnabled: Bool = false

    private init() {
        checkAllPermissions()
        setupActiveObserver()
    }

    private func setupActiveObserver() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.checkAllPermissions()
            }
        }
    }

    public func checkAllPermissions() {
        checkAccessibility()
        checkInputMonitoring()
        checkNotificationPermission()
        checkLaunchAtLogin()
        AppLogger.settings.info("Permissions status: Accessibility=\(self.isAccessibilityGranted), InputMonitoring=\(self.isInputMonitoringGranted), Notification=\(self.isNotificationGranted)")
    }

    public func checkAccessibility() {
        isAccessibilityGranted = AXIsProcessTrusted()
    }

    /// Returns the localized macOS System Settings pane name covering Accessibility / Device Control.
    /// macOS 27 renamed "Accessibility" to "Device Control and Data Access".
    public var accessibilitySystemSettingDisplayName: String {
        let isVi = LocalizationService.shared.effectiveLanguage == "vi"
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27 {
            return isVi
                ? "Kiểm soát thiết bị và Quyền truy cập dữ liệu"
                : "Device Control and Data Access"
        }
        return isVi
            ? "Trợ năng (hoặc Kiểm soát thiết bị trên macOS 27+)"
            : "Accessibility (or Device Control on macOS 27+)"
    }

    public func requestAccessibilityPermission() {
        let promptKey = kAXTrustedCheckOptionPrompt.takeUnretainedValue()
        let options = [promptKey: true] as CFDictionary
        isAccessibilityGranted = AXIsProcessTrustedWithOptions(options)
    }

    public func openAccessibilitySettings() {
        requestAccessibilityPermission()
        guard !isAccessibilityGranted else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    public func checkInputMonitoring() {
        if #available(macOS 10.15, *) {
            isInputMonitoringGranted = CGPreflightListenEventAccess()
        } else {
            isInputMonitoringGranted = true
        }
    }

    public func requestInputMonitoringPermission() {
        if #available(macOS 10.15, *) {
            _ = CGRequestListenEventAccess()
            isInputMonitoringGranted = CGPreflightListenEventAccess()
        } else {
            isInputMonitoringGranted = true
        }
    }

    public func openInputMonitoringSettings() {
        requestInputMonitoringPermission()
        guard !isInputMonitoringGranted else { return }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    public func checkNotificationPermission() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let isGranted = (settings.authorizationStatus == .authorized)
            Task { @MainActor [weak self] in
                self?.isNotificationGranted = isGranted
            }
        }
    }

    public func requestNotificationPermission() {
        guard Bundle.main.bundleURL.pathExtension == "app" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, error in
            Task { @MainActor [weak self] in
                self?.isNotificationGranted = granted
                if let err = error {
                    AppLogger.settings.error("Notification authorization request failed: \(err.localizedDescription)")
                } else {
                    AppLogger.settings.info("Notification authorization granted: \(granted)")
                }
            }
        }
    }

    public func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    public func checkLaunchAtLogin() {
        isLaunchAtLoginEnabled = LaunchAtLoginService.shared.isEnabled
    }

    public func setLaunchAtLogin(_ enabled: Bool) -> Bool {
        let success = LaunchAtLoginService.shared.setEnabled(enabled)
        checkLaunchAtLogin()
        return success
    }
}
