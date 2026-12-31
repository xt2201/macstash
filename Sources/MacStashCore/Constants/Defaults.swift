import Foundation
import CoreGraphics

public enum Defaults {
    public static let schemaVersion: Int = 1

    public static var appVersion: String {
        if let ver = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return ver
        }
        var current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        for _ in 0..<5 {
            let path = current.appendingPathComponent("VERSION").path
            if let str = try? String(contentsOfFile: path, encoding: .utf8) {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
            current = current.deletingLastPathComponent()
        }
        return "2.16.5"
    }

    public enum HotCorner {
        public static let defaultHitZoneSizePoints: CGFloat = 10.0
        public static let minHitZoneSizePoints: CGFloat = 1.0
        public static let maxHitZoneSizePoints: CGFloat = 20.0

        public static let defaultDwellDelaySeconds: TimeInterval = 0.2
        public static let minDwellDelaySeconds: TimeInterval = 0.0
        public static let maxDwellDelaySeconds: TimeInterval = 1.0

        public static let defaultHideDelaySeconds: TimeInterval = 0.25
        public static let minHideDelaySeconds: TimeInterval = 0.05
        public static let maxHideDelaySeconds: TimeInterval = 1.0

        public static let defaultDialRadiusPoints: CGFloat = 145.0
        public static let defaultOuterPaddingPoints: CGFloat = 30.0
        public static let cornerWindowPaddingPoints: CGFloat = 20.0
        public static let defaultAnimationDurationSeconds: TimeInterval = 0.18
        public static let defaultCornerDisplayTarget: HotCornerDisplayTarget = .builtIn
    }

    public enum Brightness {
        public static let defaultLevel: Float = 0.75
        public static let minLevel: Float = 0.0
        public static let maxLevel: Float = 1.0
        public static let stepFraction: Float = 0.05
        public static let ddcTimeoutSeconds: TimeInterval = 0.1
        public static let debounceIntervalSeconds: TimeInterval = 0.05
    }

    public enum Pomodoro {
        public static let defaultFocusDurationSeconds: Int = 1500
        public static let defaultShortBreakDurationSeconds: Int = 300
        public static let defaultLongBreakDurationSeconds: Int = 900
        public static let defaultRoundsBeforeLongBreak: Int = 4
    }

    public enum Audio {
        public static let defaultVolume: Float = 0.5
        public static let defaultSoundVolume: Float = 0.6
        public static let minSoundIntervalSeconds: TimeInterval = 0.035
    }

    public enum KeepAwake {
        public static let defaultPresetMinutes: [Int] = [15, 30, 60, 120, -1]
        public static let defaultDurationMinutes: Int = 30
    }

    public enum EdgeSliders {
        public static let defaultPosition: EdgePosition = .right
        /// Interactive panel width; must fully contain the expanded Dynamic Island (312pt) plus its screen-edge inset.
        public static let panelWidthPoints: CGFloat = 340.0
        /// Interactive panel height; must fully contain the tallest bar layout (vertical transport controls + artwork capsule) plus shadow bleed.
        public static let panelHeightPoints: CGFloat = 440.0
    }

    public enum SecondDock {
        public static let defaultShortcut: String = "Control+Option+D"
    }

    public enum RadialLauncher {
        public static let defaultEnabled: Bool = true
        public static let defaultShortcut: String = "Control+Option"
        public static let defaultWheelRadiusPoints: CGFloat = 144.0
        public static let minWheelRadiusPoints: CGFloat = 108.0
        public static let maxWheelRadiusPoints: CGFloat = 200.0
        public static let defaultIconSizePoints: CGFloat = 38.0
        public static let minIconSizePoints: CGFloat = 28.0
        public static let maxIconSizePoints: CGFloat = 52.0
        public static let defaultDeadZoneRadiusPoints: CGFloat = 36.0
        public static let minDeadZoneRadiusPoints: CGFloat = 24.0
        public static let maxDeadZoneRadiusPoints: CGFloat = 56.0
        public static let maxItems: Int = 12
    }

    public enum ScreenshotShelf {
        public static let defaultEnabled: Bool = true
        public static let defaultShortcut: String = "Option+S"
        public static let defaultMaxItems: Int = 36
        public static let filmstripWidthPoints: CGFloat = 584.0
        public static let filmstripHeightPoints: CGFloat = 178.0
        public static let gridWidthPoints: CGFloat = 584.0
        public static let gridHeightPoints: CGFloat = 312.0
        public static let previewWidthPoints: CGFloat = 380.0
        public static let previewHeightPoints: CGFloat = 280.0
        public static let edgePeekWidthPoints: CGFloat = 244.0
        public static let edgePeekHeightPoints: CGFloat = 74.0
        public static let hoverPreviewDelaySeconds: TimeInterval = 0.22
        public static let autoPeekDurationSeconds: TimeInterval = 5.0
        public static let watcherDebounceSeconds: TimeInterval = 0.15
        public static let thumbnailMaxPixelSize: Int = 320
        public static let previewMaxPixelSize: Int = 1200
        public static let thumbnailCacheCountLimit: Int = 80
        public static let thumbnailCacheMemoryBytes: Int = 40 * 1024 * 1024
        public static let thumbnailMaxConcurrentJobs: Int = 3
    }

    public enum TrackpadPad {
        public static let defaultEnabled: Bool = false
        public static let defaultShowHUD: Bool = true
        public static let defaultHUDOpacity: Double = 0.92
        public static let defaultActivationDelaySeconds: TimeInterval = 0.12

        public static let topStripHeight: Double = 0.18
        public static let leftSliderWidth: Double = 0.16
        public static let rightSliderWidth: Double = 0.16
        public static let bottomBarHeight: Double = 0.15
        public static let edgeDeadZone: Double = 0.015
        public static let zoneHysteresis: Double = 0.025

        public static let relativeSliderGain: Double = 1.35
        public static let bottomBarStepSpan: Double = 0.12

        public static let buttonMaxTapDurationSeconds: TimeInterval = 0.45
        public static let buttonMaxTravelNormalized: Double = 0.09
        public static let pointerReleaseGraceSeconds: TimeInterval = 0.12

        public static let multitouchStopDrainSeconds: TimeInterval = 0.12
        public static let wakeReconnectDelaySeconds: TimeInterval = 1.0

        public static let minStrokePoints: Int = 8
        public static let minStrokePathLength: Double = 0.14
        public static let minStrokeDiagonal: Double = 0.08
        public static let defaultMinConfidence: Double = 0.72
        public static let requiredTrainingSamples: Int = 3

        public static let hudWidthPoints: CGFloat = 368.0
        public static let hudHeightPoints: CGFloat = 232.0
        public static let hudBottomMarginPoints: CGFloat = 42.0
        public static let hudFeedbackDisplaySeconds: TimeInterval = 1.1
    }
}
