import SwiftUI
import MacStashCore

/// Deep-search index entry mapping a specific setting group or feature to its owning `SettingsView.SettingsTab`.
public struct SettingsSearchEntry: Identifiable {
    public let id: String
    public let tab: SettingsView.SettingsTab
    public let titleKey: String
    public let iconName: String
    public let tintColor: Color
    public let keywords: [String]
    public let sideDockPaneID: String?

    public init(
        id: String,
        tab: SettingsView.SettingsTab,
        titleKey: String,
        iconName: String,
        tintColor: Color,
        keywords: [String],
        sideDockPaneID: String? = nil
    ) {
        self.id = id
        self.tab = tab
        self.titleKey = titleKey
        self.iconName = iconName
        self.tintColor = tintColor
        self.keywords = keywords
        self.sideDockPaneID = sideDockPaneID
    }
}

@MainActor
public enum SettingsSearchIndex {
    public static let allEntries: [SettingsSearchEntry] = [
        // General
        SettingsSearchEntry(
            id: "general.master",
            tab: .general,
            titleKey: "general.masterControls",
            iconName: "power",
            tintColor: .blue,
            keywords: ["enable", "menu bar", "login", "startup", "keep awake", "khởi động", "giữ máy thức"]
        ),
        SettingsSearchEntry(
            id: "general.modules",
            tab: .general,
            titleKey: "general.moduleStatus",
            iconName: "square.grid.2x2.fill",
            tintColor: .cyan,
            keywords: ["corner dials", "edge slider", "second dock", "cursor palette", "launcher", "mô-đun"]
        ),
        SettingsSearchEntry(
            id: "general.language",
            tab: .general,
            titleKey: "general.languageLocale",
            iconName: "globe",
            tintColor: .indigo,
            keywords: ["language", "vietnamese", "english", "tiếng việt", "ngôn ngữ"]
        ),
        SettingsSearchEntry(
            id: "general.permissions",
            tab: .general,
            titleKey: "general.systemPermissions",
            iconName: "lock.shield.fill",
            tintColor: .green,
            keywords: ["accessibility", "privacy", "permission", "trợ năng", "quyền"]
        ),

        // Hot Corners
        SettingsSearchEntry(
            id: "corners.profile",
            tab: .hotCorners,
            titleKey: "corners.profile",
            iconName: "app.badge.checkmark",
            tintColor: .blue,
            keywords: ["profile", "per-app", "hồ sơ", "ứng dụng"]
        ),
        SettingsSearchEntry(
            id: "corners.map",
            tab: .hotCorners,
            titleKey: "corners.visualPreview",
            iconName: "macwindow.on.rectangle",
            tintColor: .cyan,
            keywords: ["hot corner", "dwell", "edge", "góc nóng", "thanh trượt cạnh"]
        ),

        // Second Dock
        SettingsSearchEntry(
            id: "dock.supercharger",
            tab: .sideDock,
            titleKey: "dock.supercharger.title",
            iconName: "dock.rectangle",
            tintColor: .teal,
            keywords: ["dock", "launchpad", "window switcher", "reserve space", "widget", "edit mode"]
        ),
        SettingsSearchEntry(
            id: "dock.profiles",
            tab: .sideDock,
            titleKey: "dock.settings.pane.profiles",
            iconName: "person.crop.rectangle.stack",
            tintColor: .indigo,
            keywords: ["dock profile", "switcher", "trigger", "hồ sơ dock"],
            sideDockPaneID: "profiles"
        ),
        SettingsSearchEntry(
            id: "dock.themes",
            tab: .sideDock,
            titleKey: "dock.settings.pane.themes",
            iconName: "paintpalette",
            tintColor: .pink,
            keywords: ["dock theme", "liquid glass", "aurora", "obsidian", "chủ đề dock"],
            sideDockPaneID: "appearanceThemes"
        ),
        SettingsSearchEntry(
            id: "dock.placement",
            tab: .sideDock,
            titleKey: "dock.settings.pane.placement",
            iconName: "arrow.up.and.down.and.arrow.left.and.right",
            tintColor: .teal,
            keywords: ["dock position", "placement", "edge", "screen", "vị trí dock"],
            sideDockPaneID: "behaviorPlacement"
        ),
        SettingsSearchEntry(
            id: "dock.launchpad",
            tab: .sideDock,
            titleKey: "dock.settings.pane.launchpad",
            iconName: "square.grid.3x3.fill",
            tintColor: .indigo,
            keywords: ["launchpad", "grid", "apps"],
            sideDockPaneID: "launchpad"
        ),
        SettingsSearchEntry(
            id: "dock.permissions",
            tab: .sideDock,
            titleKey: "dock.settings.pane.permissions",
            iconName: "lock.shield",
            tintColor: .red,
            keywords: ["dock permissions", "calendar", "reminders", "location", "quyền dock"],
            sideDockPaneID: "permissions"
        ),

        // Trackpad Pad
        SettingsSearchEntry(
            id: "trackpadPad.control",
            tab: .trackpadPad,
            titleKey: "trackpadPad.section.control",
            iconName: "hand.draw.fill",
            tintColor: .blue,
            keywords: ["trackpad", "pad", "gesture", "shape", "zincwolf", "cử chỉ", "bàn di chuột", "hình mẫu"]
        ),

        // Screenshot Shelf
        SettingsSearchEntry(
            id: "shelf.folder",
            tab: .screenshotShelf,
            titleKey: "shelf.settings.folderSection",
            iconName: "photo.stack.fill",
            tintColor: .cyan,
            keywords: ["screenshot", "screencapture", "capture", "shelf", "video", "drag", "ocr", "peek", "ảnh chụp", "quay màn hình"]
        ),
        SettingsSearchEntry(
            id: "shelf.trigger",
            tab: .screenshotShelf,
            titleKey: "shelf.settings.triggerSection",
            iconName: "bolt.circle.fill",
            tintColor: .blue,
            keywords: ["auto-peek", "edge pill", "option+s", "shortcut", "tự hé", "phím tắt"]
        ),

        // App Launcher
        SettingsSearchEntry(
            id: "launcher.trigger",
            tab: .radialLauncher,
            titleKey: "launcher.section.trigger",
            iconName: "bolt.circle.fill",
            tintColor: .blue,
            keywords: ["radial", "wheel", "hold", "toggle", "running", "bánh xe", "khởi chạy"]
        ),
        SettingsSearchEntry(
            id: "launcher.palette",
            tab: .radialLauncher,
            titleKey: "launcher.section.palette",
            iconName: "square.grid.2x2.fill",
            tintColor: .orange,
            keywords: ["palette", "json", "drag", "shortcut", "bảng ứng dụng"]
        ),

        // Appearance
        SettingsSearchEntry(
            id: "appearance.studio",
            tab: .appearance,
            titleKey: "appearance.studioTitle",
            iconName: "sparkles",
            tintColor: .purple,
            keywords: ["liquid glass", "radius", "opacity", "theme", "dark", "light", "độ mờ", "giao diện"]
        ),
        SettingsSearchEntry(
            id: "appearance.tactile",
            tab: .appearance,
            titleKey: "appearance.tactileAudio",
            iconName: "waveform",
            tintColor: .orange,
            keywords: ["haptic", "sound", "click", "reduce motion", "rung", "âm thanh", "chuyển động"]
        ),

        // Displays
        SettingsSearchEntry(
            id: "displays.connected",
            tab: .displays,
            titleKey: "displays.connectedDisplays",
            iconName: "display.2",
            tintColor: .orange,
            keywords: ["brightness", "ddc", "monitor", "độ sáng", "màn hình"]
        ),
        SettingsSearchEntry(
            id: "displays.precision",
            tab: .displays,
            titleKey: "displays.precision",
            iconName: "slider.horizontal.3",
            tintColor: .blue,
            keywords: ["step", "clamp", "min", "max", "giới hạn", "bước chỉnh"]
        ),

        // Pomodoro
        SettingsSearchEntry(
            id: "pomodoro.timer",
            tab: .pomodoro,
            titleKey: "pomodoro.currentState",
            iconName: "timer",
            tintColor: .red,
            keywords: ["focus", "break", "rounds", "pomodoro", "tập trung", "nghỉ"]
        ),

        // Shortcuts
        SettingsSearchEntry(
            id: "shortcuts.hotkeys",
            tab: .shortcuts,
            titleKey: "shortcuts.globalHotkeys",
            iconName: "keyboard.fill",
            tintColor: .indigo,
            keywords: ["hotkey", "shortcut", "phím tắt"]
        ),
        SettingsSearchEntry(
            id: "shortcuts.conflicts",
            tab: .shortcuts,
            titleKey: "shortcuts.conflictAnalysis",
            iconName: "checkmark.shield.fill",
            tintColor: .green,
            keywords: ["conflict", "collision", "xung đột", "trùng phím"]
        ),

        // About
        SettingsSearchEntry(
            id: "about.updates",
            tab: .about,
            titleKey: "about.title",
            iconName: "sparkles.rectangle.stack.fill",
            tintColor: .blue,
            keywords: ["update", "sparkle", "version", "debug", "diagnostics", "cập nhật", "phiên bản"]
        )
    ]

    public static func search(
        _ query: String,
        localize: (String) -> String
    ) -> [SettingsSearchEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        return allEntries.filter { entry in
            let title = localize(entry.titleKey).lowercased()
            if title.contains(trimmed) { return true }
            return entry.keywords.contains { $0.lowercased().contains(trimmed) }
        }
    }
}
