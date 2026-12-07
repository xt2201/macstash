import Foundation
import CoreGraphics

/// Type of item displayed in a Radial App Launcher slot.
public enum RadialLauncherItemKind: String, Codable, Sendable, CaseIterable {
    case app
    case file
    case folder
}

/// Launch behavior applied when activating an application item.
public enum RadialLauncherBehavior: String, Codable, Sendable, CaseIterable, Identifiable {
    case standard
    case hideOthers
    case toggleHideIfActive

    public var id: String { rawValue }
}

/// A single slot entry in the Radial App Launcher wheel.
public struct RadialLauncherItem: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var kind: RadialLauncherItemKind
    public var path: String
    public var bundleIdentifier: String?
    public var displayName: String
    public var customShortcutKey: String?
    public var launchBehavior: RadialLauncherBehavior

    public init(
        id: UUID = UUID(),
        kind: RadialLauncherItemKind,
        path: String,
        bundleIdentifier: String? = nil,
        displayName: String,
        customShortcutKey: String? = nil,
        launchBehavior: RadialLauncherBehavior = .standard
    ) {
        self.id = id
        self.kind = kind
        self.path = path
        self.bundleIdentifier = bundleIdentifier
        self.displayName = displayName
        self.customShortcutKey = customShortcutKey
        self.launchBehavior = launchBehavior
    }
}

/// Where the radial wheel appears when summoned.
public enum RadialLauncherPlacement: String, Codable, Sendable, CaseIterable, Identifiable {
    case cursor
    case screenCenter

    public var id: String { rawValue }
}

/// Active display mode inside the radial wheel.
public enum RadialLauncherMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case customPalette
    case runningApps

    public var id: String { rawValue }
}

/// Global hotkey interaction style for the radial wheel.
public enum RadialLauncherTriggerStyle: String, Codable, Sendable, CaseIterable, Identifiable {
    case toggle
    case holdAndRelease

    public var id: String { rawValue }
}

/// Persistent configuration for the Radial App Launcher.
public struct RadialLauncherConfig: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var isEnabled: Bool
    public var placement: RadialLauncherPlacement
    public var triggerStyle: RadialLauncherTriggerStyle
    public var defaultMode: RadialLauncherMode
    public var wheelRadiusPoints: CGFloat
    public var iconSizePoints: CGFloat
    public var deadZoneRadiusPoints: CGFloat
    public var showRunningIndicators: Bool
    public var showLabelsOnHover: Bool
    public var hideAfterLaunch: Bool
    public var items: [RadialLauncherItem]

    public init(
        schemaVersion: Int = 1,
        isEnabled: Bool = Defaults.RadialLauncher.defaultEnabled,
        placement: RadialLauncherPlacement = .cursor,
        triggerStyle: RadialLauncherTriggerStyle = .holdAndRelease,
        defaultMode: RadialLauncherMode = .customPalette,
        wheelRadiusPoints: CGFloat = Defaults.RadialLauncher.defaultWheelRadiusPoints,
        iconSizePoints: CGFloat = Defaults.RadialLauncher.defaultIconSizePoints,
        deadZoneRadiusPoints: CGFloat = Defaults.RadialLauncher.defaultDeadZoneRadiusPoints,
        showRunningIndicators: Bool = true,
        showLabelsOnHover: Bool = true,
        hideAfterLaunch: Bool = true,
        items: [RadialLauncherItem] = []
    ) {
        self.schemaVersion = schemaVersion
        self.isEnabled = isEnabled
        self.placement = placement
        self.triggerStyle = triggerStyle
        self.defaultMode = defaultMode
        self.wheelRadiusPoints = min(Defaults.RadialLauncher.maxWheelRadiusPoints, max(Defaults.RadialLauncher.minWheelRadiusPoints, wheelRadiusPoints))
        self.iconSizePoints = min(Defaults.RadialLauncher.maxIconSizePoints, max(Defaults.RadialLauncher.minIconSizePoints, iconSizePoints))
        self.deadZoneRadiusPoints = min(Defaults.RadialLauncher.maxDeadZoneRadiusPoints, max(Defaults.RadialLauncher.minDeadZoneRadiusPoints, deadZoneRadiusPoints))
        self.showRunningIndicators = showRunningIndicators
        self.showLabelsOnHover = showLabelsOnHover
        self.hideAfterLaunch = hideAfterLaunch
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let def = RadialLauncherConfig()
        self.init(
            schemaVersion: try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? def.schemaVersion,
            isEnabled: try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? def.isEnabled,
            placement: try container.decodeIfPresent(RadialLauncherPlacement.self, forKey: .placement) ?? def.placement,
            triggerStyle: try container.decodeIfPresent(RadialLauncherTriggerStyle.self, forKey: .triggerStyle) ?? def.triggerStyle,
            defaultMode: try container.decodeIfPresent(RadialLauncherMode.self, forKey: .defaultMode) ?? def.defaultMode,
            wheelRadiusPoints: try container.decodeIfPresent(CGFloat.self, forKey: .wheelRadiusPoints) ?? def.wheelRadiusPoints,
            iconSizePoints: try container.decodeIfPresent(CGFloat.self, forKey: .iconSizePoints) ?? def.iconSizePoints,
            deadZoneRadiusPoints: try container.decodeIfPresent(CGFloat.self, forKey: .deadZoneRadiusPoints) ?? def.deadZoneRadiusPoints,
            showRunningIndicators: try container.decodeIfPresent(Bool.self, forKey: .showRunningIndicators) ?? def.showRunningIndicators,
            showLabelsOnHover: try container.decodeIfPresent(Bool.self, forKey: .showLabelsOnHover) ?? def.showLabelsOnHover,
            hideAfterLaunch: try container.decodeIfPresent(Bool.self, forKey: .hideAfterLaunch) ?? def.hideAfterLaunch,
            items: try container.decodeIfPresent([RadialLauncherItem].self, forKey: .items) ?? def.items
        )
    }
}
