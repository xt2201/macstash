import Foundation

public enum TrackpadPadPresetKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case general
    case coding
    case media
    case meeting
    case custom

    public var id: String { rawValue }

    public func localizedLabel(language: String? = nil) -> String {
        let isVi = (language ?? LocalizationService.shared.effectiveLanguage) == "vi"
        switch self {
        case .general: return isVi ? "Chung (Mặc định)" : "General (Default)"
        case .coding: return isVi ? "Lập trình" : "Coding"
        case .media: return isVi ? "Giải trí / Media" : "Media"
        case .meeting: return isVi ? "Họp trực tuyến" : "Meeting"
        case .custom: return isVi ? "Tùy chỉnh" : "Custom"
        }
    }
}

public struct TrackpadPadProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var bundleIdentifier: String?
    public var presetKind: TrackpadPadPresetKind
    public var topButtons: [TrackpadPadButtonSlot]
    public var leftSliderAction: ControlAction
    public var rightSliderAction: ControlAction
    public var bottomBarAction: TrackpadBottomBarAction
    public var gestures: [TrackpadGestureTemplate]
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String? = nil,
        presetKind: TrackpadPadPresetKind = .general,
        topButtons: [TrackpadPadButtonSlot],
        leftSliderAction: ControlAction = .brightness,
        rightSliderAction: ControlAction = .volume,
        bottomBarAction: TrackpadBottomBarAction = .mediaScrub,
        gestures: [TrackpadGestureTemplate] = UnistrokeRecognizer.defaultTemplates(),
        isEnabled: Bool = true
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.presetKind = presetKind
        self.topButtons = topButtons
        self.leftSliderAction = leftSliderAction
        self.rightSliderAction = rightSliderAction
        self.bottomBarAction = bottomBarAction
        self.gestures = gestures
        self.isEnabled = isEnabled
    }

    public static var defaultGeneral: TrackpadPadProfile {
        TrackpadPadProfile(
            id: UUID(uuidString: "22222222-2222-4222-8222-000000000001") ?? UUID(),
            name: "General",
            bundleIdentifier: nil,
            presetKind: .general,
            topButtons: [
                TrackpadPadButtonSlot(
                    id: UUID(uuidString: "33333333-3333-4333-8333-000000000001") ?? UUID(),
                    title: "Capture",
                    action: .captureScreenshot
                ),
                TrackpadPadButtonSlot(
                    id: UUID(uuidString: "33333333-3333-4333-8333-000000000002") ?? UUID(),
                    title: "Play",
                    action: .togglePlayPause
                ),
                TrackpadPadButtonSlot(
                    id: UUID(uuidString: "33333333-3333-4333-8333-000000000003") ?? UUID(),
                    title: "Lock",
                    action: .lockScreen
                )
            ],
            leftSliderAction: .brightness,
            rightSliderAction: .volume,
            bottomBarAction: .mediaScrub,
            gestures: UnistrokeRecognizer.defaultTemplates(),
            isEnabled: true
        )
    }

    public static func preset(
        _ kind: TrackpadPadPresetKind,
        name: String? = nil,
        bundleIdentifier: String? = nil
    ) -> TrackpadPadProfile {
        switch kind {
        case .general, .custom:
            var p = defaultGeneral
            p.id = UUID()
            p.name = name ?? (kind == .custom ? "Custom" : "General")
            p.bundleIdentifier = bundleIdentifier
            p.presetKind = kind
            return p
        case .coding:
            return TrackpadPadProfile(
                name: name ?? "Coding",
                bundleIdentifier: bundleIdentifier,
                presetKind: .coding,
                topButtons: [
                    TrackpadPadButtonSlot(title: "Capture", action: .captureScreenshot),
                    TrackpadPadButtonSlot(title: "Dark", action: .toggleDarkMode),
                    TrackpadPadButtonSlot(title: "Mic", action: .toggleMicMute)
                ],
                leftSliderAction: .brightness,
                rightSliderAction: .volume,
                bottomBarAction: .switchTabs,
                gestures: UnistrokeRecognizer.defaultTemplates(),
                isEnabled: true
            )
        case .media:
            return TrackpadPadProfile(
                name: name ?? "Media",
                bundleIdentifier: bundleIdentifier,
                presetKind: .media,
                topButtons: [
                    TrackpadPadButtonSlot(title: "Prev", action: .previousTrack),
                    TrackpadPadButtonSlot(title: "Play", action: .togglePlayPause),
                    TrackpadPadButtonSlot(title: "Next", action: .nextTrack)
                ],
                leftSliderAction: .brightness,
                rightSliderAction: .volume,
                bottomBarAction: .mediaScrub,
                gestures: UnistrokeRecognizer.defaultTemplates(),
                isEnabled: true
            )
        case .meeting:
            return TrackpadPadProfile(
                name: name ?? "Meeting",
                bundleIdentifier: bundleIdentifier,
                presetKind: .meeting,
                topButtons: [
                    TrackpadPadButtonSlot(title: "Mic", action: .toggleMicMute),
                    TrackpadPadButtonSlot(title: "Capture", action: .captureScreenshot),
                    TrackpadPadButtonSlot(title: "Awake", action: .toggleKeepAwake)
                ],
                leftSliderAction: .brightness,
                rightSliderAction: .volume,
                bottomBarAction: .switchWindows,
                gestures: UnistrokeRecognizer.defaultTemplates(),
                isEnabled: true
            )
        }
    }
}

public struct TrackpadPadConfig: Codable, Equatable, Sendable {
    public var triggerModifier: TrackpadModifierTrigger
    public var sliderMode: TrackpadSliderMode
    public var showHUD: Bool
    public var hudOpacity: Double
    public var hapticDetentsEnabled: Bool
    public var gestureMinConfidence: Double
    public var activationDelaySeconds: TimeInterval
    public var layout: TrackpadZoneLayout
    public var profiles: [TrackpadPadProfile]

    public init(
        triggerModifier: TrackpadModifierTrigger = .command,
        sliderMode: TrackpadSliderMode = .relative,
        showHUD: Bool = Defaults.TrackpadPad.defaultShowHUD,
        hudOpacity: Double = Defaults.TrackpadPad.defaultHUDOpacity,
        hapticDetentsEnabled: Bool = true,
        gestureMinConfidence: Double = Defaults.TrackpadPad.defaultMinConfidence,
        activationDelaySeconds: TimeInterval = Defaults.TrackpadPad.defaultActivationDelaySeconds,
        layout: TrackpadZoneLayout = TrackpadZoneLayout(),
        profiles: [TrackpadPadProfile] = [.defaultGeneral]
    ) {
        self.triggerModifier = triggerModifier
        self.sliderMode = sliderMode
        self.showHUD = showHUD
        self.hudOpacity = max(0.35, min(1.0, hudOpacity))
        self.hapticDetentsEnabled = hapticDetentsEnabled
        self.gestureMinConfidence = max(0.45, min(0.95, gestureMinConfidence))
        self.activationDelaySeconds = max(0.0, min(0.5, activationDelaySeconds))
        self.layout = layout
        self.profiles = profiles.isEmpty ? [.defaultGeneral] : profiles
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let triggerModifier = try c.decodeIfPresent(TrackpadModifierTrigger.self, forKey: .triggerModifier) ?? .command
        let sliderMode = try c.decodeIfPresent(TrackpadSliderMode.self, forKey: .sliderMode) ?? .relative
        let showHUD = try c.decodeIfPresent(Bool.self, forKey: .showHUD) ?? Defaults.TrackpadPad.defaultShowHUD
        let hudOpacity = try c.decodeIfPresent(Double.self, forKey: .hudOpacity) ?? Defaults.TrackpadPad.defaultHUDOpacity
        let hapticDetentsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticDetentsEnabled) ?? true
        let gestureMinConfidence = try c.decodeIfPresent(Double.self, forKey: .gestureMinConfidence) ?? Defaults.TrackpadPad.defaultMinConfidence
        let activationDelaySeconds = try c.decodeIfPresent(TimeInterval.self, forKey: .activationDelaySeconds) ?? Defaults.TrackpadPad.defaultActivationDelaySeconds
        let layout = try c.decodeIfPresent(TrackpadZoneLayout.self, forKey: .layout) ?? TrackpadZoneLayout()
        let profiles = try c.decodeIfPresent([TrackpadPadProfile].self, forKey: .profiles) ?? [.defaultGeneral]
        self.init(
            triggerModifier: triggerModifier,
            sliderMode: sliderMode,
            showHUD: showHUD,
            hudOpacity: hudOpacity,
            hapticDetentsEnabled: hapticDetentsEnabled,
            gestureMinConfidence: gestureMinConfidence,
            activationDelaySeconds: activationDelaySeconds,
            layout: layout,
            profiles: profiles
        )
    }

    public func resolvedProfile(forBundleID bundleID: String) -> TrackpadPadProfile {
        let target = bundleID.lowercased()
        if !target.isEmpty,
           let matched = profiles.first(where: { $0.isEnabled && $0.bundleIdentifier?.lowercased() == target }) {
            return matched
        }
        if let fallback = profiles.first(where: { $0.bundleIdentifier == nil && $0.isEnabled }) {
            return fallback
        }
        return profiles.first ?? .defaultGeneral
    }
}
