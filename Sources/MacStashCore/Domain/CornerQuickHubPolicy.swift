import Foundation
import CoreGraphics

/// Identifies the expanded Quick Hub drawer associated with a corner dial.
public enum CornerQuickHubKind: String, Sendable, Equatable, CaseIterable {
    case audio
    case display
    case timer
    case keepAwake
    case keyboard
}

/// Primary click behavior when tapping a corner dial's center action hub.
public enum CornerHubPrimaryClickBehavior: Sendable, Equatable {
    case toggleMute
    case toggleBlackout
    case togglePlayPause
    case togglePomodoro
    case toggleKeepAwake
    case toggleKeyboardBacklight
    case none
}

/// Classification of CoreAudio output devices for clean icon mapping and sorting.
public enum AudioDeviceCategory: String, Sendable, Equatable {
    case builtIn
    case airPods
    case bluetooth
    case headphones
    case usb
    case display
    case virtual
    case other

    /// Standard macOS SF Symbol name representing this output device category.
    public var systemImageName: String {
        switch self {
        case .builtIn: return "laptopcomputer"
        case .airPods: return "airpodspro"
        case .bluetooth: return "dot.radiowaves.left.and.right"
        case .headphones: return "headphones"
        case .usb: return "cable.connector"
        case .display: return "display"
        case .virtual: return "waveform"
        case .other: return "hifispeaker.fill"
        }
    }

    /// Sort priority so headphones/AirPods and built-in speakers appear near the top.
    public var sortPriority: Int {
        switch self {
        case .airPods: return 0
        case .bluetooth: return 1
        case .headphones: return 2
        case .builtIn: return 3
        case .usb: return 4
        case .display: return 5
        case .other: return 6
        case .virtual: return 7
        }
    }
}

/// Pure domain policy for Corner Dial center-hub clicks, Quick Hub geometry,
/// and CoreAudio output device classification.
public enum CornerQuickHubPolicy {
    /// Standard CoreAudio transport type FourCC constants (matches AudioHardwareBase.h).
    public static let transportBuiltIn: UInt32 = 0x626C746E     // 'bltn'
    public static let transportBluetooth: UInt32 = 0x626C7565   // 'blue'
    public static let transportBluetoothLE: UInt32 = 0x626C6561 // 'blea'
    public static let transportUSB: UInt32 = 0x75736220         // 'usb '
    public static let transportHDMI: UInt32 = 0x68646D69        // 'hdmi'
    public static let transportDisplayPort: UInt32 = 0x64707274 // 'dprt'
    public static let transportVirtual: UInt32 = 0x76697274     // 'virt'
    public static let transportAggregate: UInt32 = 0x67727570   // 'grup'
    public static let transportAirPlay: UInt32 = 0x61697270     // 'airp'

    /// Returns the primary click action when tapping a corner dial's center badge.
    /// Hold (0.35s) or right-click opens the expandable Quick Hub (`quickHubKind(for:)`).
    public static func primaryClickBehavior(for action: ControlAction) -> CornerHubPrimaryClickBehavior {
        switch action {
        case .volume:
            return .toggleMute
        case .brightness:
            return .toggleBlackout
        case .mediaPlayback:
            return .togglePlayPause
        case .timer:
            return .togglePomodoro
        case .keepAwake:
            return .toggleKeepAwake
        case .keyboardBrightness:
            return .toggleKeyboardBacklight
        case .none:
            return .none
        }
    }

    /// Returns the expandable Quick Hub kind for any corner action (used by right-click or expand satellites).
    public static func quickHubKind(for action: ControlAction) -> CornerQuickHubKind? {
        switch action {
        case .volume, .mediaPlayback:
            return .audio
        case .brightness:
            return .display
        case .timer:
            return .timer
        case .keepAwake:
            return .keepAwake
        case .keyboardBrightness:
            return .keyboard
        case .none:
            return nil
        }
    }

    /// Classifies an audio output device from its display name and CoreAudio transport FourCC.
    public static func classifyAudioDevice(name: String, transportType: UInt32) -> AudioDeviceCategory {
        let lower = name.lowercased()
        if lower.contains("airpods") {
            return .airPods
        }
        if lower.contains("beats") || lower.contains("sony wh-") || lower.contains("sony wf-") || lower.contains("bose") || lower.contains("headphones") || lower.contains("headset") || lower.contains("earbuds") {
            return .headphones
        }
        switch transportType {
        case transportBluetooth, transportBluetoothLE:
            return .bluetooth
        case transportBuiltIn:
            return .builtIn
        case transportUSB:
            return .usb
        case transportHDMI, transportDisplayPort:
            return .display
        case transportVirtual, transportAggregate:
            return .virtual
        case transportAirPlay:
            return .display
        default:
            if lower.contains("macbook") || lower.contains("built-in") || lower.contains("internal") || lower.contains("speakers") {
                return .builtIn
            }
            if lower.contains("bluetooth") {
                return .bluetooth
            }
            if lower.contains("blackhole") || lower.contains("soundflower") || lower.contains("virtual") || lower.contains("teams") || lower.contains("zoom") {
                return .virtual
            }
            if lower.contains("display") || lower.contains("monitor") || lower.contains("tv") || lower.contains("hdmi") {
                return .display
            }
            return .other
        }
    }

    /// Computes the AppKit global frame for a floating Corner Quick Hub panel anchored cleanly
    /// outside the active corner dial's outer perimeter (`dialSize + dialGap`).
    /// If horizontal room is insufficient on a narrow display or very large dial, automatically
    /// falls back to stacking vertically outside the dial so there is zero overlap.
    public static func panelFrame(
        corner: CornerPosition,
        dialSize: CGFloat,
        panelSize: CGSize,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        edgeMargin: CGFloat = 12.0,
        dialGap: CGFloat = 12.0
    ) -> CGRect {
        let safeXMin = visibleFrame.minX + edgeMargin
        let safeXMax = max(safeXMin, visibleFrame.maxX - panelSize.width - edgeMargin)
        let safeYMin = visibleFrame.minY + edgeMargin
        let safeYMax = max(safeYMin, visibleFrame.maxY - panelSize.height - edgeMargin)

        let clearance = dialSize + dialGap
        let isLeft = (corner == .bottomLeft || corner == .topLeft)
        let isBottom = (corner == .bottomLeft || corner == .bottomRight)

        let horizontalFits: Bool = {
            if isLeft {
                return (screenFrame.minX + clearance + panelSize.width) <= (visibleFrame.maxX - edgeMargin)
            } else {
                return (screenFrame.maxX - clearance - panelSize.width) >= (visibleFrame.minX + edgeMargin)
            }
        }()

        let rawX: CGFloat
        let rawY: CGFloat
        if horizontalFits {
            rawX = isLeft
                ? (screenFrame.minX + clearance)
                : (screenFrame.maxX - clearance - panelSize.width)
            rawY = isBottom
                ? (visibleFrame.minY + edgeMargin)
                : (visibleFrame.maxY - edgeMargin - panelSize.height)
        } else {
            // Vertical fallback on very narrow screens / huge dials
            rawX = isLeft
                ? (visibleFrame.minX + edgeMargin)
                : (visibleFrame.maxX - edgeMargin - panelSize.width)
            rawY = isBottom
                ? (screenFrame.minY + clearance)
                : (screenFrame.maxY - clearance - panelSize.height)
        }

        let clampedX = min(max(rawX, safeXMin), safeXMax)
        let clampedY = min(max(rawY, safeYMin), safeYMax)
        return CGRect(x: clampedX, y: clampedY, width: panelSize.width, height: panelSize.height)
    }

    /// Computes whether the cursor point (in AppKit screen coords) is over a corner dial's center badge.
    public static func isPointInCenterBadge(
        point: CGPoint,
        corner: CornerPosition,
        screenFrame: CGRect,
        dialSize: CGFloat,
        hitPadding: CGFloat = 6.0
    ) -> Bool {
        let metrics = CornerDialMetrics(dialSize: dialSize)
        let axis = metrics.badgeCenterAxisDistance
        let badgeCenter: CGPoint
        switch corner {
        case .bottomLeft:
            badgeCenter = CGPoint(x: screenFrame.minX + axis, y: screenFrame.minY + axis)
        case .bottomRight:
            badgeCenter = CGPoint(x: screenFrame.maxX - axis, y: screenFrame.minY + axis)
        case .topLeft:
            badgeCenter = CGPoint(x: screenFrame.minX + axis, y: screenFrame.maxY - axis)
        case .topRight:
            badgeCenter = CGPoint(x: screenFrame.maxX - axis, y: screenFrame.maxY - axis)
        }
        return hypot(point.x - badgeCenter.x, point.y - badgeCenter.y) <= (metrics.badgeRadius + hitPadding)
    }
}
