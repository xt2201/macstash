import AppKit
import Foundation

extension SideDockPreferences {
    // MARK: - Effective appearance values (theme override layer)
    //
    // Each `effective<X>` accessor returns `userValue` when
    // `isAppearanceOverridden(Keys.X)` is true, otherwise falls
    // through to the active theme's manifest value (if any), then
    // finally to the raw stored value (which is initialized to the
    // built-in default when the key isn't in UserDefaults).
    //
    // Consumers in `Views/` should read `effective<X>` rather than
    // the raw stored property. Settings UI is the exception, its
    // sliders/pickers bind to the raw stored property so the user
    // sees and edits their own value, not the theme's.

    /// Returns `raw` when the user has overridden this key, otherwise
    /// the supplied theme value (when present), otherwise `raw` again
    /// (which equals the built-in default when no override exists).
    func appearanceOverride<T>(_ key: String, raw: T, themed: T?) -> T {
        if isAppearanceOverridden(key) { return raw }
        return themed ?? raw
    }

    var effectiveTileVerticalPadding: CGFloat {
        appearanceOverride(
            Keys.tileVerticalPadding,
            raw: tileVerticalPadding,
            themed: ThemeManager.shared.activeManifest?.appearance.tile?.verticalPadding
        )
    }

    var effectiveTileSpacing: CGFloat {
        appearanceOverride(
            Keys.tileSpacing,
            raw: tileSpacing,
            themed: ThemeManager.shared.activeManifest?.appearance.tile?.spacing
        )
    }

    var effectiveTileClipShape: DockClipShape {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.clipShape
            .flatMap(DockClipShape.init(rawValue:))
        return appearanceOverride(Keys.tileClipShape, raw: tileClipShape, themed: themed)
    }

    var effectiveTileIconPadding: CGFloat {
        let resolved = appearanceOverride(
            Keys.tileIconPadding,
            raw: tileIconPadding,
            themed: ThemeManager.shared.activeManifest?.appearance.tile?.iconPadding
        )
        return max(0, resolved)
    }

    /// Hover opacity multiplier; 1.0 when no theme/user value is set.
    var effectiveTileHoverOpacity: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.opacity
        if isAppearanceOverridden(Keys.tileHoverOpacity), let user = tileHoverOpacity {
            return max(0, min(1, user))
        }
        if let themed {
            return max(0, min(1, themed))
        }
        return 1
    }

    /// Hover scale; 1.0 when no theme/user value is set.
    var effectiveTileHoverScale: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.scale
        if isAppearanceOverridden(Keys.tileHoverScale), let user = tileHoverScale {
            return max(0.1, user)
        }
        if let themed {
            return max(0.1, themed)
        }
        return 1
    }

    var effectiveTileHoverBackgroundColor: NSColor? {
        if isAppearanceOverridden(Keys.tileHoverBackgroundColor), let user = tileHoverBackgroundColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.backgroundColor,
           let resolved = themed.nsColor {
            return resolved
        }
        return nil
    }

    var effectiveTileHoverBackgroundImageURL: URL? {
        if isAppearanceOverridden(Keys.tileHoverBackgroundImagePath),
           let path = tileHoverBackgroundImagePath, !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        if let assetPath = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.backgroundImage,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }
        return nil
    }

    var effectiveTileHoverBackgroundOpacity: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.backgroundOpacity
        if isAppearanceOverridden(Keys.tileHoverBackgroundOpacity), let user = tileHoverBackgroundOpacity {
            return max(0, min(1, user))
        }
        if let themed {
            return max(0, min(1, themed))
        }
        return 1
    }

    var effectiveTileHoverBackgroundCornerRadius: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.hover?.backgroundCornerRadius
        if isAppearanceOverridden(Keys.tileHoverBackgroundCornerRadius), let user = tileHoverBackgroundCornerRadius {
            return max(0, user)
        }
        if let themed {
            return max(0, themed)
        }
        return 0
    }

    var effectiveTileActiveBackgroundColor: NSColor? {
        if isAppearanceOverridden(Keys.tileActiveBackgroundColor), let user = tileActiveBackgroundColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.tile?.active?.backgroundColor,
           let resolved = themed.nsColor {
            return resolved
        }
        return nil
    }

    var effectiveTileActiveBackgroundImageURL: URL? {
        if isAppearanceOverridden(Keys.tileActiveBackgroundImagePath),
           let path = tileActiveBackgroundImagePath, !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        if let assetPath = ThemeManager.shared.activeManifest?.appearance.tile?.active?.backgroundImage,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }
        return nil
    }

    var effectiveTileActiveBackgroundOpacity: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.active?.backgroundOpacity
        if isAppearanceOverridden(Keys.tileActiveBackgroundOpacity), let user = tileActiveBackgroundOpacity {
            return max(0, min(1, user))
        }
        if let themed {
            return max(0, min(1, themed))
        }
        return 1
    }

    var effectiveTileActiveBackgroundCornerRadius: CGFloat {
        let themed = ThemeManager.shared.activeManifest?.appearance.tile?.active?.backgroundCornerRadius
        if isAppearanceOverridden(Keys.tileActiveBackgroundCornerRadius), let user = tileActiveBackgroundCornerRadius {
            return max(0, user)
        }
        if let themed {
            return max(0, themed)
        }
        return 0
    }

    var effectiveWindowCornerRadius: CGFloat {
        appearanceOverride(
            Keys.windowCornerRadius,
            raw: windowCornerRadius,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.cornerRadius
        )
    }

    /// Resolves a single corner's radius. Layered the same as every
    /// other appearance value (user override > theme value > fallback),
    /// with the *fallback* being the uniform `effectiveWindowCornerRadius`
    /// rather than a hardcoded default, so a theme that only specifies
    /// e.g. `bottomLeading: 0` flattens just that corner and leaves the
    /// rest at the uniform value.
    func effectiveCornerRadius(
        userKey: String,
        userValue: CGFloat?,
        themed: CGFloat?
    ) -> CGFloat {
        if isAppearanceOverridden(userKey), let userValue {
            return max(0, userValue)
        }
        if let themed {
            return max(0, themed)
        }
        return effectiveWindowCornerRadius
    }

    var effectiveWindowCornerRadiusTopLeading: CGFloat {
        effectiveCornerRadius(
            userKey: Keys.windowCornerRadiusTopLeading,
            userValue: windowCornerRadiusTopLeading,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.cornerRadii?.topLeading
        )
    }

    var effectiveWindowCornerRadiusTopTrailing: CGFloat {
        effectiveCornerRadius(
            userKey: Keys.windowCornerRadiusTopTrailing,
            userValue: windowCornerRadiusTopTrailing,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.cornerRadii?.topTrailing
        )
    }

    var effectiveWindowCornerRadiusBottomLeading: CGFloat {
        effectiveCornerRadius(
            userKey: Keys.windowCornerRadiusBottomLeading,
            userValue: windowCornerRadiusBottomLeading,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.cornerRadii?.bottomLeading
        )
    }

    var effectiveWindowCornerRadiusBottomTrailing: CGFloat {
        effectiveCornerRadius(
            userKey: Keys.windowCornerRadiusBottomTrailing,
            userValue: windowCornerRadiusBottomTrailing,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.cornerRadii?.bottomTrailing
        )
    }

    var effectiveWindowContentInsetTop: CGFloat {
        appearanceOverride(
            Keys.windowContentInsetTop,
            raw: windowContentInsetTop,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.contentInsets?.top
        )
    }

    var effectiveWindowContentInsetLeading: CGFloat {
        appearanceOverride(
            Keys.windowContentInsetLeading,
            raw: windowContentInsetLeading,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.contentInsets?.leading
        )
    }

    var effectiveWindowContentInsetBottom: CGFloat {
        appearanceOverride(
            Keys.windowContentInsetBottom,
            raw: windowContentInsetBottom,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.contentInsets?.bottom
        )
    }

    var effectiveWindowContentInsetTrailing: CGFloat {
        appearanceOverride(
            Keys.windowContentInsetTrailing,
            raw: windowContentInsetTrailing,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.contentInsets?.trailing
        )
    }

    var effectiveWindowClipShape: DockClipShape {
        let themed = ThemeManager.shared.activeManifest?.appearance.window?.clipShape
            .flatMap(DockClipShape.init(rawValue:))
        return appearanceOverride(Keys.windowClipShape, raw: windowClipShape, themed: themed)
    }

    var effectiveWindowTintColor: NSColor {
        if isAppearanceOverridden(Keys.windowTintColor), let user = windowTintColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.window?.tintColor,
           let resolved = themed.nsColor {
            return resolved
        }
        return Self.defaultWindowTintColor
    }

    var effectiveWindowTintOpacity: CGFloat {
        let raw = appearanceOverride(
            Keys.windowTintOpacity,
            raw: windowTintOpacity,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.tintOpacity
        )
        return min(max(raw, 0), 1)
    }

    var effectiveDisablesGlassLook: Bool {
        appearanceOverride(
            Keys.disablesGlassLook,
            raw: disablesGlassLook,
            themed: ThemeManager.shared.activeManifest?.appearance.disablesGlassLook
        )
    }

    var effectiveWindowBackgroundImageURL: URL? {
        if isAppearanceOverridden(Keys.windowBackgroundImagePath),
           let path = windowBackgroundImagePath, !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }

        if let assetPath = ThemeManager.shared.activeManifest?.appearance.window?.backgroundImage,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }

        return nil
    }

    var effectiveWindowBackgroundImageMode: DockBackgroundImageMode {
        let themed = ThemeManager.shared.activeManifest?.appearance.window?.backgroundImageMode
            .flatMap(DockBackgroundImageMode.init(rawValue:))
        return appearanceOverride(Keys.windowBackgroundImageMode, raw: windowBackgroundImageMode, themed: themed)
    }

    /// Theme-aware border color. `nil` means no theme-supplied border
    /// is set; callers should fall back to the default glass treatment.
    var effectiveWindowBorderColor: NSColor? {
        if isAppearanceOverridden(Keys.windowBorderColor), let user = windowBorderColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.window?.borderColor,
           let resolved = themed.nsColor {
            return resolved
        }
        return nil
    }

    var effectiveWindowBorderWidth: CGFloat {
        appearanceOverride(
            Keys.windowBorderWidth,
            raw: windowBorderWidth,
            themed: ThemeManager.shared.activeManifest?.appearance.window?.borderWidth
        )
    }

    /// Theme-aware icon shadow color. `nil` disables the shadow.
    var effectiveIconShadowColor: NSColor? {
        if isAppearanceOverridden(Keys.iconShadowColor), let user = iconShadowColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.iconShadow?.color,
           let resolved = themed.nsColor {
            return resolved
        }
        return nil
    }

    var effectiveIconShadowRadius: CGFloat {
        appearanceOverride(
            Keys.iconShadowRadius,
            raw: iconShadowRadius,
            themed: ThemeManager.shared.activeManifest?.appearance.iconShadow?.radius
        )
    }

    var effectiveIconShadowOpacity: CGFloat {
        let raw = appearanceOverride(
            Keys.iconShadowOpacity,
            raw: iconShadowOpacity,
            themed: ThemeManager.shared.activeManifest?.appearance.iconShadow?.opacity
        )
        return min(max(raw, 0), 1)
    }

    /// Theme-aware flat divider fill. `nil` means the divider should
    /// fall back to SwiftUI's `.primary`.
    var effectiveDividerColor: NSColor? {
        if isAppearanceOverridden(Keys.dividerColor), let user = dividerColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.color,
           let resolved = themed.nsColor {
            return resolved
        }
        return nil
    }

    var effectiveActiveIndicatorShape: DockTileIndicatorShape {
        let themed = ThemeManager.shared.activeManifest?.appearance.indicators?.shape
            .flatMap(DockTileIndicatorShape.init(rawValue:))
        return appearanceOverride(Keys.activeIndicatorShape, raw: activeIndicatorShape, themed: themed)
    }

    var effectiveActiveIndicatorColor: NSColor {
        if isAppearanceOverridden(Keys.activeIndicatorColor), let user = activeIndicatorColor {
            return user.nsColor
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.indicators?.color,
           let resolved = themed.nsColor {
            return resolved
        }
        return .labelColor
    }

    var effectiveActiveIndicatorImageURL: URL? {
        if isAppearanceOverridden(Keys.activeIndicatorImagePath),
           let path = activeIndicatorImagePath, !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }

        if let assetPath = ThemeManager.shared.activeManifest?.appearance.indicators?.image,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }

        return nil
    }

    var effectiveActiveIndicatorOffset: CGFloat {
        appearanceOverride(
            Keys.activeIndicatorOffset,
            raw: activeIndicatorOffset,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.offset
        )
    }

    var effectiveActiveIndicatorScale: CGFloat {
        appearanceOverride(
            Keys.activeIndicatorScale,
            raw: activeIndicatorScale,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.scale
        )
    }

    var effectiveMirrorsLeftDividerOnRight: Bool {
        appearanceOverride(
            Keys.mirrorsLeftDividerOnRight,
            raw: mirrorsLeftDividerOnRight,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.mirrorLeftOnRight
        )
    }

    var effectiveDividerPaddingFraction: CGFloat {
        appearanceOverride(
            Keys.dividerPaddingFraction,
            raw: dividerPaddingFraction,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.paddingFraction
        )
    }

    var effectiveDividerImageScale: CGFloat {
        appearanceOverride(
            Keys.dividerImageScale,
            raw: dividerImageScale,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.imageScale
        )
    }

    var effectiveDividerOffset: CGFloat {
        appearanceOverride(
            Keys.dividerOffset,
            raw: dividerOffset,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.offset
        )
    }

    var effectiveDividerOpacity: CGFloat {
        appearanceOverride(
            Keys.dividerOpacity,
            raw: dividerOpacity,
            themed: ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.opacity
        )
    }

    var effectiveDividerImageURL: URL? {
        if isAppearanceOverridden(Keys.dividerImagePath),
           let url = Self.existingFileURL(at: dividerImagePath) {
            return url
        }
        if let assetPath = ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.center,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }
        return nil
    }

    var effectiveLeftDividerImageURL: URL? {
        if isAppearanceOverridden(Keys.leftDividerImagePath),
           let url = Self.existingFileURL(at: leftDividerImagePath) {
            return url
        }
        if let assetPath = ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.left,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }
        return effectiveDividerImageURL
    }

    var effectiveRightDividerImageURL: URL? {
        if effectiveMirrorsLeftDividerOnRight {
            return effectiveLeftDividerImageURL
        }
        if isAppearanceOverridden(Keys.rightDividerImagePath),
           let url = Self.existingFileURL(at: rightDividerImagePath) {
            return url
        }
        if let assetPath = ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.right,
           let url = ThemeManager.shared.activeAssetURL(assetPath) {
            return url
        }
        return effectiveDividerImageURL
    }

    // MARK: - Explicit appearance values (for theme export)
    //
    // Returns the color when it comes from a deliberate source ,
    // either a user override on this preference or the active theme's
    // manifest. Returns `nil` when the only value would be the
    // built-in system fallback, because that isn't meaningfully
    // portable to another machine.

    var explicitWindowTintColor: ThemeColor? {
        if isAppearanceOverridden(Keys.windowTintColor), let user = windowTintColor {
            return ThemeColor(r: user.red, g: user.green, b: user.blue)
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.window?.tintColor {
            return themed
        }
        return nil
    }

    var explicitActiveIndicatorColor: ThemeColor? {
        if isAppearanceOverridden(Keys.activeIndicatorColor), let user = activeIndicatorColor {
            return ThemeColor(r: user.red, g: user.green, b: user.blue)
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.indicators?.color {
            return themed
        }
        return nil
    }

    var explicitWindowBorderColor: ThemeColor? {
        if isAppearanceOverridden(Keys.windowBorderColor), let user = windowBorderColor {
            return ThemeColor(r: user.red, g: user.green, b: user.blue)
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.window?.borderColor {
            return themed
        }
        return nil
    }

    var explicitIconShadowColor: ThemeColor? {
        if isAppearanceOverridden(Keys.iconShadowColor), let user = iconShadowColor {
            return ThemeColor(r: user.red, g: user.green, b: user.blue)
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.iconShadow?.color {
            return themed
        }
        return nil
    }

    var explicitDividerColor: ThemeColor? {
        if isAppearanceOverridden(Keys.dividerColor), let user = dividerColor {
            return ThemeColor(r: user.red, g: user.green, b: user.blue)
        }
        if let themed = ThemeManager.shared.activeManifest?.appearance.indicators?.divider?.color {
            return themed
        }
        return nil
    }

    /// Resolves the divider image and mirroring flag for a given divider position class.
    /// Returns `nil` when no custom image applies.
    func resolvedDividerImage(forPositionClass positionClass: DockDividerPositionClass) -> (url: URL, mirrored: Bool)? {
        switch positionClass {
        case .left:
            guard let url = effectiveLeftDividerImageURL else { return nil }
            return (url, false)
        case .right:
            if effectiveMirrorsLeftDividerOnRight, let url = effectiveLeftDividerImageURL {
                return (url, true)
            }

            guard let url = effectiveRightDividerImageURL else { return nil }
            return (url, false)
        case .center:
            guard let url = effectiveDividerImageURL else { return nil }
            return (url, false)
        }
    }

    static func existingFileURL(at path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }

    func appIconOverride(forBundleIdentifier bundleIdentifier: String) -> AppIconOverride? {
        return appIconOverrides.first { $0.bundleIdentifier == bundleIdentifier }
    }

    func effectiveAppIconOverrideURL(forBundleIdentifier bundleIdentifier: String) -> URL? {
        if let userURL = appIconOverride(forBundleIdentifier: bundleIdentifier)?.effectiveIconURL {
            return userURL
        }
        // Theme-supplied icons are convention-based: `assets/<bundle-id>.png`
        // inside the active theme bundle.
        return ThemeManager.shared.activeAppIconURL(forBundleIdentifier: bundleIdentifier)
    }

    func setAppIconOverride(bundleIdentifier: String, iconPath: String, paddingFraction: CGFloat? = nil) {
        guard !bundleIdentifier.isEmpty, !iconPath.isEmpty else {
            return
        }

        var overridesByBundleIdentifier = Dictionary(uniqueKeysWithValues: appIconOverrides.map {
            ($0.bundleIdentifier, $0)
        })
        overridesByBundleIdentifier[bundleIdentifier] = AppIconOverride(
            bundleIdentifier: bundleIdentifier,
            iconPath: iconPath,
            paddingFraction: paddingFraction
        )
        appIconOverrides = overridesByBundleIdentifier.values.sorted {
            $0.bundleIdentifier.localizedCaseInsensitiveCompare($1.bundleIdentifier) == .orderedAscending
        }
    }

    /// Updates only the padding for an existing override. No-op when the
    /// app has no override yet, callers should set an icon first.
    func setAppIconPaddingFraction(bundleIdentifier: String, paddingFraction: CGFloat?) {
        guard let existing = appIconOverrides.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return
        }
        setAppIconOverride(
            bundleIdentifier: bundleIdentifier,
            iconPath: existing.iconPath,
            paddingFraction: paddingFraction
        )
    }

    func removeAppIconOverride(bundleIdentifier: String) {
        appIconOverrides.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }

    /// Padding fraction (0...0.5) applied around an app's override icon.
    /// Returns 0 when no override or no padding has been configured.
    func appIconOverridePadding(forBundleIdentifier bundleIdentifier: String) -> CGFloat {
        appIconOverride(forBundleIdentifier: bundleIdentifier)?.paddingFraction ?? 0
    }

    func trashIconOverride(forState state: TrashIconState) -> TrashIconOverride? {
        return trashIconOverrides.first { $0.state == state }
    }

    func effectiveTrashIconOverrideURL(forState state: TrashIconState) -> URL? {
        trashIconOverride(forState: state)?.effectiveIconURL
    }

    func setTrashIconOverride(state: TrashIconState, iconPath: String, paddingFraction: CGFloat? = nil) {
        guard !iconPath.isEmpty else {
            return
        }

        var overridesByState = Dictionary(uniqueKeysWithValues: trashIconOverrides.map {
            ($0.state, $0)
        })
        overridesByState[state] = TrashIconOverride(
            state: state,
            iconPath: iconPath,
            paddingFraction: paddingFraction
        )
        trashIconOverrides = TrashIconState.allCases.compactMap { overridesByState[$0] }
    }

    func setTrashIconPaddingFraction(state: TrashIconState, paddingFraction: CGFloat?) {
        guard let existing = trashIconOverrides.first(where: { $0.state == state }) else {
            return
        }
        setTrashIconOverride(
            state: state,
            iconPath: existing.iconPath,
            paddingFraction: paddingFraction
        )
    }

    func removeTrashIconOverride(state: TrashIconState) {
        trashIconOverrides.removeAll { $0.state == state }
    }

    func trashIconOverridePadding(forState state: TrashIconState) -> CGFloat {
        trashIconOverride(forState: state)?.paddingFraction ?? 0
    }

}
