//
//  PermissionsSettingsView.swift
//  MacStash
//

import AppKit
import SwiftUI
import MacStashCore

struct PermissionsSettingsView: View {
    @ObservedObject private var service = PermissionsService.shared

    private var orderedPermissions: [Permission] {
        [
            .calendar,
            .reminders,
            .location,
            .accessibility,
            .screenCapture,
            .userFolders,
            .finderAutomation,
            .systemEventsAutomation
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar

            ForEach(orderedPermissions) { permission in
                permissionCard(for: permission)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            service.refresh()
        }
    }

    private var headerBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(localized("dock.permissions.headerTitle"))
                    .font(.system(size: 13, weight: .semibold))
                Text(localized("dock.permissions.headerSubtitle"))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                service.refresh()
            } label: {
                Label(localized("dock.permissions.recheck"), systemImage: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
        )
    }

    private func permissionCard(for permission: Permission) -> some View {
        let status = service.status(for: permission)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: iconName(for: permission))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(statusColor(for: status))
                    .frame(width: 20)

                Text(localizedTitle(for: permission))
                    .font(.system(size: 13, weight: .semibold))

                Spacer()

                HStack(spacing: 5) {
                    Circle()
                        .fill(statusColor(for: status))
                        .frame(width: 7, height: 7)
                    Text(statusText(for: status))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(statusColor(for: status))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule()
                        .fill(statusColor(for: status).opacity(0.12))
                )
            }

            Text(localizedExplanation(for: permission))
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let grantMethod = grantMethodText(for: permission) {
                HStack(spacing: 4) {
                    Text(localized("dock.permissions.accessVia"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text(grantMethod)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.primary)
                }
            }

            HStack(spacing: 8) {
                if permission != .userFolders {
                    Button(buttonTitle(for: permission)) {
                        NSApp.activate(ignoringOtherApps: true)
                        Task {
                            let granted = await service.requestPermission(for: permission)
                            if !granted && service.status(for: permission) == .denied {
                                service.openSystemSettings(for: permission)
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .tint(status == .granted ? .green : .accentColor)
                    .disabled(status == .granted)
                }

                Button(localized("dock.permissions.openSystemSettings")) {
                    service.openSystemSettings(for: permission)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if permission == .finderAutomation, service.finderAutomation != .notDetermined {
                    Button(localized("dock.permissions.forgetStatus")) {
                        service.clearAutomationStatus(for: permission)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.8)
        )
    }

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    private func iconName(for permission: Permission) -> String {
        switch permission {
        case .calendar: return "calendar"
        case .reminders: return "checklist"
        case .location: return "location.fill"
        case .accessibility: return "accessibility"
        case .screenCapture: return "rectangle.dashed.badge.record"
        case .userFolders: return "folder.fill"
        case .finderAutomation: return "applescript"
        case .systemEventsAutomation: return "gearshape.2.fill"
        }
    }

    private func localizedTitle(for permission: Permission) -> String {
        switch permission {
        case .calendar: return localized("dock.permissions.calendar")
        case .reminders: return localized("dock.permissions.reminders")
        case .location: return localized("dock.permissions.location")
        case .accessibility: return localized("dock.permissions.accessibility")
        case .screenCapture: return localized("dock.permissions.screenCapture")
        case .userFolders: return localized("dock.permissions.fullDisk")
        case .finderAutomation: return localized("dock.permissions.finderAutomation")
        case .systemEventsAutomation: return localized("dock.permissions.systemEventsAutomation")
        }
    }

    private func localizedExplanation(for permission: Permission) -> String {
        switch permission {
        case .calendar: return localized("dock.permissions.calendarDesc")
        case .reminders: return localized("dock.permissions.remindersDesc")
        case .location: return localized("dock.permissions.locationDesc")
        case .accessibility: return localized("dock.permissions.accessibilityDesc")
        case .screenCapture: return localized("dock.permissions.screenCaptureDesc")
        case .userFolders: return localized("dock.permissions.fullDiskDesc")
        case .finderAutomation: return localized("dock.permissions.finderDesc")
        case .systemEventsAutomation: return localized("dock.permissions.systemEventsDesc")
        }
    }

    private func statusText(for status: PermissionStatus) -> String {
        switch status {
        case .granted: return localized("dock.permissions.granted")
        case .denied: return localized("dock.permissions.missing")
        case .notDetermined: return localized("dock.permissions.notDetermined")
        }
    }

    private func statusColor(for status: PermissionStatus) -> Color {
        switch status {
        case .granted: return .green
        case .denied: return .orange
        case .notDetermined: return .secondary
        }
    }

    private func grantMethodText(for permission: Permission) -> String? {
        let method: GrantMethod?
        switch permission {
        case .userFolders: method = service.userFoldersGrantMethod
        case .finderAutomation: method = service.finderAutomationGrantMethod
        case .systemEventsAutomation: method = service.systemEventsAutomationGrantMethod
        case .accessibility: method = service.accessibilityGrantMethod
        case .screenCapture: method = service.screenCaptureGrantMethod
        case .location: method = service.locationGrantMethod
        case .calendar, .reminders: method = nil
        }

        switch method {
        case .fullDiskAccess: return "Full Disk Access"
        case .automation: return "Automation"
        case .accessibility: return "Accessibility"
        case .screenCapture: return "Screen Recording"
        case .location: return "Location"
        case .none: return nil
        }
    }

    private func buttonTitle(for permission: Permission) -> String {
        if service.status(for: permission) == .granted {
            return localized("dock.permissions.granted")
        }
        switch permission {
        case .userFolders: return localized("dock.permissions.openSystemSettings")
        case .finderAutomation: return localized("dock.permissions.requestFinder")
        case .systemEventsAutomation: return localized("dock.permissions.requestSystemEvents")
        case .accessibility: return localized("dock.permissions.requestAccessibility")
        case .screenCapture: return localized("dock.permissions.requestScreenCapture")
        case .location: return localized("dock.permissions.requestLocation")
        case .calendar: return localized("dock.permissions.requestCalendar")
        case .reminders: return localized("dock.permissions.requestReminders")
        }
    }
}
