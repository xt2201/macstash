import AppKit
import Foundation
import MacStashCore

extension SideDockPreferences {
    func applySystemDockVisibilityPreference() {
        if hidesSystemDock {
            SystemDockVisibilityService.shared.hide()
            syncSystemDockPositionIfNeeded()
        } else {
            SystemDockVisibilityService.shared.restore()
        }
    }

    func applyOpenAtLoginPreference() {
        guard !LaunchAtLoginService.shared.setEnabled(opensAtLogin) else {
            return
        }

        syncOpenAtLoginPreferenceFromSystem()
    }

    func enableOpenAtLoginOnFirstLaunchIfNeeded() {
        guard defaults.object(forKey: Keys.opensAtLogin) == nil else {
            return
        }

        opensAtLogin = true
    }

    /// Resets only the preferences exposed in Settings → Appearance
    /// (General, Indicators, Tile Layout, Window Shape, Window
    /// Background). App-icon overrides, behavior, widgets, launchpad,
    /// window-management, and system-dock settings are untouched ,
    /// callers that want a full wipe should call `resetToDefaults()`
    /// instead.
    func resetAppearanceToDefaults() {
        // General
        disablesGlassLook = DefaultValues.disablesGlassLook

        // Indicators
        activeIndicatorShape = DefaultValues.activeIndicatorShape
        activeIndicatorImagePath = DefaultValues.activeIndicatorImagePath
        activeIndicatorColor = DefaultValues.activeIndicatorColor
        activeIndicatorOffset = DefaultValues.activeIndicatorOffset
        activeIndicatorScale = DefaultValues.activeIndicatorScale
        dividerImagePath = DefaultValues.dividerImagePath
        leftDividerImagePath = DefaultValues.leftDividerImagePath
        rightDividerImagePath = DefaultValues.rightDividerImagePath
        mirrorsLeftDividerOnRight = DefaultValues.mirrorsLeftDividerOnRight
        dividerPaddingFraction = DefaultValues.dividerPaddingFraction
        dividerOffset = DefaultValues.dividerOffset
        dividerImageScale = DefaultValues.dividerImageScale
        dividerOpacity = DefaultValues.dividerOpacity
        dividerColor = DefaultValues.dividerColor

        // Tile Layout (system tile size + magnification live on
        // DockSettingsService and aren't reset here)
        tileClipShape = DefaultValues.tileClipShape
        tileVerticalPadding = DefaultValues.tileVerticalPadding
        tileSpacing = DefaultValues.tileSpacing
        tileIconPadding = DefaultValues.tileIconPadding

        // Tile Hover Effect
        tileHoverOpacity = nil
        tileHoverScale = nil
        tileHoverBackgroundColor = nil
        tileHoverBackgroundImagePath = nil
        tileHoverBackgroundOpacity = nil
        tileHoverBackgroundCornerRadius = nil

        // Tile Active Background
        tileActiveBackgroundColor = nil
        tileActiveBackgroundImagePath = nil
        tileActiveBackgroundOpacity = nil
        tileActiveBackgroundCornerRadius = nil

        // Per-span widget chrome overrides
        widget1xContentPadding = nil
        widget1xCornerRadius = nil
        widget2xContentPadding = nil
        widget2xCornerRadius = nil
        widget3xContentPadding = nil
        widget3xCornerRadius = nil
        widget4xContentPadding = nil
        widget4xCornerRadius = nil

        // Icon Shadow (lives next to Tile Layout in the UI)
        iconShadowColor = DefaultValues.iconShadowColor
        iconShadowRadius = DefaultValues.iconShadowRadius
        iconShadowOpacity = DefaultValues.iconShadowOpacity

        // Window Shape
        windowClipShape = DefaultValues.windowClipShape
        windowCornerRadius = DefaultValues.windowCornerRadius
        windowCornerRadiusTopLeading = nil
        windowCornerRadiusTopTrailing = nil
        windowCornerRadiusBottomLeading = nil
        windowCornerRadiusBottomTrailing = nil
        windowContentInsetTop = DefaultValues.windowContentInset
        windowContentInsetLeading = DefaultValues.windowContentInset
        windowContentInsetBottom = DefaultValues.windowContentInset
        windowContentInsetTrailing = DefaultValues.windowContentInset
        windowBorderColor = DefaultValues.windowBorderColor
        windowBorderWidth = DefaultValues.windowBorderWidth

        // Window Background
        windowBackgroundImagePath = DefaultValues.windowBackgroundImagePath
        windowBackgroundImageMode = DefaultValues.windowBackgroundImageMode
        windowTintColor = DefaultValues.windowTintColor
        windowTintOpacity = DefaultValues.windowTintOpacity

        // Clear all override flags so the active theme (if any) takes
        // over for these fields. The setters above re-mark whichever
        // keys ended up with a non-default value, but for non-Optional
        // fields setting back to the exact default doesn't trigger
        // `didSet` (the guard short-circuits), so any pre-existing
        // override flag would survive. Clearing them all here is the
        // simplest way to honor "reset" semantically.
        clearAllAppearanceOverrides()
    }

    /// Resets every preference surfaced in the Behavior settings panes
    /// (placement, visibility, app-tile click, app folders, widgets,
    /// launch, system-dock). Leaves appearance, app icons, hidden apps,
    /// pinned tiles, and feature-specific surfaces (Launchpad / Window
    /// Manager / Actions) untouched. Mirrors `resetAppearanceToDefaults`.
    func resetBehaviorToDefaults() {
        // Placement
        windowPosition = DefaultValues.windowPosition
        windowDisplayTarget = DefaultValues.windowDisplayTarget
        windowSpaceBehavior = DefaultValues.windowSpaceBehavior
        windowAxisSizing = DefaultValues.windowAxisSizing
        maximizedWindowBehavior = DefaultValues.maximizedWindowBehavior
        overflowBehavior = DefaultValues.overflowBehavior

        // Visibility
        autohidesWindow = DefaultValues.autohidesWindow
        showsAppBadges = DefaultValues.showsAppBadges
        dimsIdleAppIcons = DefaultValues.dimsIdleAppIcons
        folderBadgeMode = DefaultValues.folderBadgeMode
        folderBadgePreviewStyle = DefaultValues.folderBadgePreviewStyle
        autohideWindowDelay = DefaultValues.autohideWindowDelay
        autohideAnimationDuration = DefaultValues.autohideAnimationDuration
        hidesDuringFullscreen = DefaultValues.hidesDuringFullscreen
        fullscreenRevealDelay = DefaultValues.fullscreenRevealDelay
        enablesShelveMode = DefaultValues.enablesShelveMode
        shelveHidesFinder = DefaultValues.shelveHidesFinder
        shelveHidesTrash = DefaultValues.shelveHidesTrash
        hidesRecentApps = DefaultValues.hidesRecentApps
        showsRunningApps = DefaultValues.showsRunningApps
        showsMinimizedWindows = DefaultValues.showsMinimizedWindows
        showsActivePinnedSeparator = DefaultValues.showsActivePinnedSeparator

        // App-tile click
        appTileFrontmostClickBehavior = DefaultValues.appTileFrontmostClickBehavior

        // App folders
        showsGroupedOpenedAppsInDock = DefaultValues.showsGroupedOpenedAppsInDock
        showsGroupedOpenedAppsBackdrop = DefaultValues.showsGroupedOpenedAppsBackdrop
        appFolderIconSize = DefaultValues.appFolderIconSize

        // Widgets
        enablesWidgetHoverPreview = DefaultValues.enablesWidgetHoverPreview
        widgetHoverPreviewSpans = DefaultValues.widgetHoverPreviewSpans
        widgetHoverPreviewDelay = DefaultValues.widgetHoverPreviewDelay
        windowPreviewHoverDelay = DefaultValues.windowPreviewHoverDelay
        windowPreviewLayout = DefaultValues.windowPreviewLayout

        // Launch
        opensAtLogin = DefaultValues.opensAtLogin

        // System dock
        hidesSystemDock = DefaultValues.hidesSystemDock

        // Same rationale as `resetAppearanceToDefaults`: setters guard
        // against same-value writes, so any pre-existing override flag
        // would survive without an explicit wipe. The behavior keys
        // currently in `appearanceKeys` (windowAxisSizing, tileSize,
        // largeSize, magnification) get their override status cleared
        // alongside the rest, themes can drive these again.
        clearAllAppearanceOverrides()
    }

    func resetToDefaults() {
        tileVerticalPadding = DefaultValues.tileVerticalPadding
        tileSpacing = DefaultValues.tileSpacing
        tileClipShape = DefaultValues.tileClipShape
        windowCornerRadius = DefaultValues.windowCornerRadius
        windowClipShape = DefaultValues.windowClipShape
        windowTintColor = DefaultValues.windowTintColor
        windowTintOpacity = DefaultValues.windowTintOpacity
        disablesGlassLook = DefaultValues.disablesGlassLook
        windowBackgroundImagePath = DefaultValues.windowBackgroundImagePath
        windowBackgroundImageMode = DefaultValues.windowBackgroundImageMode
        windowPosition = DefaultValues.windowPosition
        windowDisplayTarget = DefaultValues.windowDisplayTarget
        windowSpaceBehavior = DefaultValues.windowSpaceBehavior
        autohidesWindow = DefaultValues.autohidesWindow
        showsAppBadges = DefaultValues.showsAppBadges
        dimsIdleAppIcons = DefaultValues.dimsIdleAppIcons
        folderBadgeMode = DefaultValues.folderBadgeMode
        folderBadgePreviewStyle = DefaultValues.folderBadgePreviewStyle
        opensAtLogin = DefaultValues.opensAtLogin
        autohideWindowDelay = DefaultValues.autohideWindowDelay
        autohideAnimationDuration = DefaultValues.autohideAnimationDuration
        fullscreenRevealDelay = DefaultValues.fullscreenRevealDelay
        windowPreviewHoverDelay = DefaultValues.windowPreviewHoverDelay
        windowPreviewLayout = DefaultValues.windowPreviewLayout
        maximizedWindowBehavior = DefaultValues.maximizedWindowBehavior
        hidesSystemDock = DefaultValues.hidesSystemDock
        overflowBehavior = DefaultValues.overflowBehavior
        windowAxisSizing = DefaultValues.windowAxisSizing
        enablesWidgetHoverPreview = DefaultValues.enablesWidgetHoverPreview
        widgetHoverPreviewSpans = DefaultValues.widgetHoverPreviewSpans
        widgetHoverPreviewDelay = DefaultValues.widgetHoverPreviewDelay
        showsActivePinnedSeparator = DefaultValues.showsActivePinnedSeparator
        showsRunningApps = DefaultValues.showsRunningApps
        showsMinimizedWindows = DefaultValues.showsMinimizedWindows
        hidesDuringFullscreen = DefaultValues.hidesDuringFullscreen
        enablesShelveMode = DefaultValues.enablesShelveMode
        shelveHidesFinder = DefaultValues.shelveHidesFinder
        shelveHidesTrash = DefaultValues.shelveHidesTrash
        hidesRecentApps = DefaultValues.hidesRecentApps
        appTileFrontmostClickBehavior = DefaultValues.appTileFrontmostClickBehavior
        activeIndicatorShape = DefaultValues.activeIndicatorShape
        activeIndicatorImagePath = DefaultValues.activeIndicatorImagePath
        activeIndicatorColor = DefaultValues.activeIndicatorColor
        dividerImagePath = DefaultValues.dividerImagePath
        leftDividerImagePath = DefaultValues.leftDividerImagePath
        rightDividerImagePath = DefaultValues.rightDividerImagePath
        mirrorsLeftDividerOnRight = DefaultValues.mirrorsLeftDividerOnRight
        activeIndicatorOffset = DefaultValues.activeIndicatorOffset
        activeIndicatorScale = DefaultValues.activeIndicatorScale
        dividerPaddingFraction = DefaultValues.dividerPaddingFraction
        dividerImageScale = DefaultValues.dividerImageScale
        dividerOffset = DefaultValues.dividerOffset
        dividerOpacity = DefaultValues.dividerOpacity
        appIconOverrides = DefaultValues.appIconOverrides
        trashIconOverrides = DefaultValues.trashIconOverrides
        folderIconOverrides = DefaultValues.folderIconOverrides
        launchpadIconPath = DefaultValues.launchpadIconPath
        launchpadIconPaddingFraction = DefaultValues.launchpadIconPaddingFraction
        startMenuIconPath = DefaultValues.startMenuIconPath
        startMenuIconPaddingFraction = DefaultValues.startMenuIconPaddingFraction
        hiddenAppBundleIdentifiers = DefaultValues.hiddenAppBundleIdentifiers
        showsGroupedOpenedAppsInDock = DefaultValues.showsGroupedOpenedAppsInDock
        showsGroupedOpenedAppsBackdrop = DefaultValues.showsGroupedOpenedAppsBackdrop
        appFolderIconSize = DefaultValues.appFolderIconSize
        widgetTextScale = DefaultValues.widgetTextScale
        enablesLaunchpadOverlay = DefaultValues.enablesLaunchpadOverlay
        enablesStartMenuOverlay = DefaultValues.enablesStartMenuOverlay
        opensStartMenuFromFinderTile = DefaultValues.opensStartMenuFromFinderTile
        launchpadOverlayTransparency = DefaultValues.launchpadOverlayTransparency
        launchpadGridColumnCount = DefaultValues.launchpadGridColumnCount
        launchpadGridRowCount = DefaultValues.launchpadGridRowCount
        launchpadShortcut = DefaultValues.launchpadShortcut
        enablesWindowSwitcher = DefaultValues.enablesWindowSwitcher
        includesMinimizedWindows = DefaultValues.includesMinimizedWindows
        windowSwitcherShortcut = DefaultValues.windowSwitcherShortcut
        showsWindowSwitcherFocusPreview = DefaultValues.showsWindowSwitcherFocusPreview
        windowSwitcherPreviewMode = DefaultValues.windowSwitcherPreviewMode
        windowSwitcherLayout = DefaultValues.windowSwitcherLayout
        switcherMinimizeKeyCode = DefaultValues.switcherMinimizeKeyCode
        switcherCloseKeyCode = DefaultValues.switcherCloseKeyCode
        switcherZoomKeyCode = DefaultValues.switcherZoomKeyCode
        appWidgetDisplays = DefaultValues.appWidgetDisplays
        hasSeenDockEditorHint = DefaultValues.hasSeenDockEditorHint
    }

    func syncSystemDockPositionIfNeeded() {
        guard hidesSystemDock else { return }

        let orientation: DockSettingsService.Orientation
        switch windowPosition {
        case .system:
            return
        case .left:
            orientation = .left
        case .right:
            orientation = .right
        case .bottom:
            orientation = .bottom
        }

        SystemDockVisibilityService.shared.setOrientation(orientation)
    }

    func syncOpenAtLoginPreferenceFromSystem() {
        let actualValue = LaunchAtLoginService.shared.isEnabled
        guard opensAtLogin != actualValue else {
            defaults.set(actualValue, forKey: Keys.opensAtLogin)
            return
        }

        isSyncingOpenAtLoginPreference = true
        opensAtLogin = actualValue
        isSyncingOpenAtLoginPreference = false
    }

    func persistPinnedItems(_ items: [PinnedTileItem]) {
        guard let data = try? encoder.encode(items) else {
            defaults.removeObject(forKey: Keys.pinnedItems)
            return
        }

        defaults.set(data, forKey: Keys.pinnedItems)
    }

    func persistWidgetPlacements(_ placements: [WidgetPlacement]) {
        guard let data = try? encoder.encode(placements) else {
            defaults.removeObject(forKey: Keys.widgetPlacements)
            return
        }

        defaults.set(data, forKey: Keys.widgetPlacements)
    }

    func persistAppWidgetDisplays(_ displays: [AppWidgetDisplay]) {
        guard let data = try? encoder.encode(displays) else {
            defaults.removeObject(forKey: Keys.appWidgetDisplays)
            return
        }

        defaults.set(data, forKey: Keys.appWidgetDisplays)
    }

    func persistTrailingItems(_ items: [TrailingTileItem]) {
        guard let data = try? encoder.encode(items) else {
            defaults.removeObject(forKey: Keys.trailingItems)
            return
        }

        defaults.set(data, forKey: Keys.trailingItems)
    }

    func persistWindowTintColor(_ color: DockColor?) {
        guard let color else {
            defaults.removeObject(forKey: Keys.windowTintColor)
            return
        }

        guard let data = try? encoder.encode(color) else {
            defaults.removeObject(forKey: Keys.windowTintColor)
            return
        }

        defaults.set(data, forKey: Keys.windowTintColor)
    }

    func persistActiveIndicatorColor(_ color: DockColor?) {
        guard let color else {
            defaults.removeObject(forKey: Keys.activeIndicatorColor)
            return
        }

        guard let data = try? encoder.encode(color) else {
            defaults.removeObject(forKey: Keys.activeIndicatorColor)
            return
        }

        defaults.set(data, forKey: Keys.activeIndicatorColor)
    }

    /// Generic persistence helper for `DockColor?` defaults. Used by
    /// the newer optional-color fields (border, icon shadow, divider)
    /// so each one doesn't need its own dedicated `persist…Color`
    /// function.
    func persistOptionalColor(_ color: DockColor?, forKey key: String) {
        guard let color else {
            defaults.removeObject(forKey: key)
            return
        }
        guard let data = try? encoder.encode(color) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }

    func persistAppIconOverrides(_ overrides: [AppIconOverride]) {
        guard let data = try? encoder.encode(overrides) else {
            defaults.removeObject(forKey: Keys.appIconOverrides)
            return
        }

        defaults.set(data, forKey: Keys.appIconOverrides)
    }

    func persistTrashIconOverrides(_ overrides: [TrashIconOverride]) {
        guard let data = try? encoder.encode(overrides) else {
            defaults.removeObject(forKey: Keys.trashIconOverrides)
            return
        }

        defaults.set(data, forKey: Keys.trashIconOverrides)
    }

    func persistFolderIconOverrides(_ overrides: [FolderIconOverride]) {
        guard let data = try? encoder.encode(overrides) else {
            defaults.removeObject(forKey: Keys.folderIconOverrides)
            return
        }

        defaults.set(data, forKey: Keys.folderIconOverrides)
    }

    func persistWindowSwitcherShortcut(_ shortcut: KeyboardShortcut) {
        guard let data = try? encoder.encode(shortcut) else {
            defaults.removeObject(forKey: Keys.windowSwitcherShortcut)
            return
        }

        defaults.set(data, forKey: Keys.windowSwitcherShortcut)
    }

    func persistLaunchpadShortcut(_ shortcut: KeyboardShortcut) {
        guard let data = try? encoder.encode(shortcut) else {
            defaults.removeObject(forKey: Keys.launchpadShortcut)
            return
        }

        defaults.set(data, forKey: Keys.launchpadShortcut)
    }

    static func decodeColor(from data: Data?) -> DockColor? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode(DockColor.self, from: data)
    }

    static func decodeWidgetPlacements(from data: Data?) -> [WidgetPlacement]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([WidgetPlacement].self, from: data)
    }

    static func decodeAppWidgetDisplays(from data: Data?) -> [AppWidgetDisplay]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([AppWidgetDisplay].self, from: data)
    }

    static func decodeAppIconOverrides(from data: Data?) -> [AppIconOverride]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([AppIconOverride].self, from: data)
    }

    static func decodeTrashIconOverrides(from data: Data?) -> [TrashIconOverride]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([TrashIconOverride].self, from: data)
    }

    static func decodeFolderIconOverrides(from data: Data?) -> [FolderIconOverride]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([FolderIconOverride].self, from: data)
    }

    static func decodeKeyboardShortcut(from data: Data?) -> KeyboardShortcut? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode(KeyboardShortcut.self, from: data)
    }

    static func decodePinnedItems(from data: Data?) -> [PinnedTileItem]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([PinnedTileItem].self, from: data)
    }

    static func decodeTrailingItems(from data: Data?) -> [TrailingTileItem]? {
        guard let data else {
            return nil
        }

        return try? JSONDecoder().decode([TrailingTileItem].self, from: data)
    }

    static func normalizedBundleIdentifiers(_ bundleIdentifiers: [String]) -> [String] {
        Array(Set(bundleIdentifiers.filter { !$0.isEmpty })).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }
}
