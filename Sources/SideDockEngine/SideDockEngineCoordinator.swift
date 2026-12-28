import AppKit
import ApplicationServices
import ServiceManagement
import SwiftUI
import MacStashCore
import SideDockCore
import os.log

@MainActor
enum LaunchAtLoginService {
    static let shared = LaunchAtLoginBridge()
}

@MainActor
final class LaunchAtLoginBridge {
    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setEnabled(_ enabled: Bool) -> Bool {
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
            return false
        }
    }
}

@MainActor
public final class SideDockEngineCoordinator: ObservableObject {
    public static let shared = SideDockEngineCoordinator()
    private static let logger = Logger(subsystem: "com.macstash.app", category: "sidedock")

    private var mainWindowController: MainWindowController?
    private var mainWindow: MainWindow?
    private var standaloneSettingsWindow: NSWindow?
    private var hasStarted: Bool = false

    @Published public private(set) var isDockVisible: Bool = false

    public var onOpenSettingsRequested: (@MainActor () -> Void)?
    public var onSendMediaCommand: (@MainActor (SideDockMediaCommand) -> Void)?
    public var onSeekMediaTime: (@MainActor (Double) -> Void)?

    private init() {}

    public func start(initiallyVisible: Bool) {
        if !hasStarted {
            hasStarted = true
            AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 1.0)
            SystemDockVisibilityService.shared.recoverStaleSnapshotIfNeeded()

            _ = LaunchpadHotKeyService.shared
            _ = LaunchpadOverlayService.shared
            ExternalWidgetLoader.shared.discoverAndLoad()

            TileStore.shared.syncPreferencesFromSystemDockIfNeeded()
            DockSettingsService.shared.refresh(syncToSideDockPreferences: SideDockPreferences.shared.syncsSystemDockSettings)
            PermissionsService.shared.refresh()
        }

        setVisible(initiallyVisible)
        if !initiallyVisible {
            SystemDockVisibilityService.shared.restore()
        }
    }

    public func setVisible(_ visible: Bool) {
        isDockVisible = visible
        if visible {
            if mainWindowController == nil {
                let win = MainWindow(
                    contentRect: NSRect(x: 196, y: 240, width: 480, height: 270),
                    styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                    backing: .buffered,
                    defer: false
                )
                win.contentView = MainWindowContainerView(frame: NSRect(x: 0, y: 0, width: 480, height: 270))
                win.awakeFromNib()
                mainWindow = win
                mainWindowController = MainWindowController(window: win)
            }
            mainWindowController?.showWindow(nil)
            WindowReservationService.shared.start()
            DockBadgeService.shared.start()
            ProfileTriggerEngine.shared.start()
            SystemStatusService.shared.start()
            BatteriesService.shared.start()
            SideDockPreferences.shared.applySystemDockVisibilityPreference()
        } else {
            mainWindow?.orderOut(nil)
            WindowReservationService.shared.stop()
            DockBadgeService.shared.stop()
            ProfileTriggerEngine.shared.stop()
            SystemStatusService.shared.stop()
            BatteriesService.shared.stop()
            SystemDockVisibilityService.shared.restore()
        }
    }

    public func toggleVisible() {
        setVisible(!isDockVisible)
    }

    public func shutdown() {
        WindowReservationService.shared.stop()
        DockBadgeService.shared.stop()
        ProfileTriggerEngine.shared.stop()
        SystemStatusService.shared.stop()
        BatteriesService.shared.stop()
        SystemDockVisibilityService.shared.restore()
    }

    public func toggleLaunchpad() {
        LaunchpadOverlayService.shared.toggle()
    }

    public func toggleWindowSwitcher() {
        WindowSwitcherService.shared.handleHotKeyPress(direction: 1)
    }

    public func enterEditMode() {
        DockEditModeService.shared.enter()
    }

    public func selectProfile(at index: Int) {
        let profiles = ProfileService.shared.profiles
        guard index >= 0 && index < profiles.count else { return }
        ProfileService.shared.setActiveProfile(id: profiles[index].id)
    }

    public var profileCount: Int {
        ProfileService.shared.profiles.count
    }

    public var activeProfileName: String? {
        ProfileService.shared.activeProfile?.name
    }

    public func updateNowPlaying(
        title: String,
        artist: String,
        album: String,
        appBundleID: String,
        appName: String,
        isPlaying: Bool,
        duration: Double,
        elapsedTime: Double,
        artworkImage: NSImage?
    ) {
        MediaPlaybackService.shared.applyExternalState(
            title: title,
            artist: artist,
            album: album,
            bundleIdentifier: appBundleID,
            appName: appName,
            isPlaying: isPlaying,
            duration: duration,
            elapsedTime: elapsedTime,
            artworkImage: artworkImage
        )
    }

    public func makeEmbeddedSettingsView() -> AnyView {
        AnyView(EmbeddedSideDockSettingsView())
    }

    public func openDedicatedSettingsWindow() {
        if let onOpenSettingsRequested {
            onOpenSettingsRequested()
        }
    }

    public func openPermissionsPane() {
        SettingsNavigator.shared.pendingPaneID = "permissions"
    }

    public func openSettingsPane(id: String) {
        SettingsNavigator.shared.pendingPaneID = id
    }

    public func makePermissionsInlineBanner() -> AnyView {
        AnyView(SideDockPermissionsBanner())
    }

    public func resetLayoutToDefaults() {
        _ = TileStore.shared.resetPinnedItemsToSystemDock()
    }
}

private struct SideDockPermissionsBanner: View {
    @ObservedObject private var service = PermissionsService.shared

    private var widgetPermissions: [Permission] {
        [.calendar, .reminders, .location]
    }

    private var missingCount: Int {
        Permission.allCases.filter { service.status(for: $0) != .granted }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: missingCount == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .foregroundColor(missingCount == 0 ? .green : .orange)
                Text(MacStashCore.LocalizationService.shared.localized("dock.permissions.bannerTitle"))
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Button(MacStashCore.LocalizationService.shared.localized("dock.permissions.manageAll")) {
                    SettingsNavigator.shared.pendingPaneID = "permissions"
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            HStack(spacing: 8) {
                ForEach(widgetPermissions) { perm in
                    let status = service.status(for: perm)
                    Button {
                        NSApp.activate(ignoringOtherApps: true)
                        if status == .denied {
                            service.openSystemSettings(for: perm)
                        } else if status != .granted {
                            Task {
                                _ = await service.requestPermission(for: perm)
                            }
                        } else {
                            SettingsNavigator.shared.pendingPaneID = "permissions"
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(status == .granted ? Color.green : (status == .denied ? Color.orange : Color.secondary))
                                .frame(width: 6, height: 6)
                            Text(shortLabel(for: perm))
                                .font(.system(size: 11, weight: .medium))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(status == .granted ? Color.green.opacity(0.12) : Color.primary.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
        .onAppear {
            service.refresh()
        }
    }

    private func shortLabel(for permission: Permission) -> String {
        switch permission {
        case .calendar: return MacStashCore.LocalizationService.shared.localized("dock.permissions.calendar")
        case .reminders: return MacStashCore.LocalizationService.shared.localized("dock.permissions.reminders")
        case .location: return MacStashCore.LocalizationService.shared.localized("dock.permissions.location")
        default: return permission.title
        }
    }
}
