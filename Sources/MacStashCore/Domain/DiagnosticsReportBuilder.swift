import Foundation

/// Builds a sanitized local diagnostics report for user-initiated export.
/// Redacts `/Users/<username>` paths and excludes any sensitive tokens.
public enum DiagnosticsReportBuilder {
    public struct DisplaySnapshot: Sendable, Equatable {
        public let name: String
        public let isBuiltIn: Bool
        public let method: String

        public init(name: String, isBuiltIn: Bool, method: String) {
            self.name = name
            self.isBuiltIn = isBuiltIn
            self.method = method
        }
    }

    public struct Input: Sendable {
        public let appVersion: String
        public let osVersion: String
        public let isEnabled: Bool
        public let isCornerDialsEnabled: Bool
        public let isEdgeSlidersEnabled: Bool
        public let isRadialLauncherEnabled: Bool
        public let isScreenshotShelfEnabled: Bool
        public let isCursorPaletteEnabled: Bool
        public let isSideDockVisible: Bool
        public let language: String
        public let appearanceTheme: String
        public let brightnessStepFraction: Float
        public let animationSpeedMultiplier: Double
        public let verboseDebugEnabled: Bool
        public let displays: [DisplaySnapshot]
        public let profileCount: Int
        public let extraPathsToRedact: [String]
        public let generatedAt: Date

        public init(
            appVersion: String,
            osVersion: String = ProcessInfo.processInfo.operatingSystemVersionString,
            isEnabled: Bool,
            isCornerDialsEnabled: Bool,
            isEdgeSlidersEnabled: Bool,
            isRadialLauncherEnabled: Bool,
            isScreenshotShelfEnabled: Bool,
            isCursorPaletteEnabled: Bool,
            isSideDockVisible: Bool,
            language: String,
            appearanceTheme: String,
            brightnessStepFraction: Float,
            animationSpeedMultiplier: Double,
            verboseDebugEnabled: Bool,
            displays: [DisplaySnapshot],
            profileCount: Int,
            extraPathsToRedact: [String] = [],
            generatedAt: Date = Date()
        ) {
            self.appVersion = appVersion
            self.osVersion = osVersion
            self.isEnabled = isEnabled
            self.isCornerDialsEnabled = isCornerDialsEnabled
            self.isEdgeSlidersEnabled = isEdgeSlidersEnabled
            self.isRadialLauncherEnabled = isRadialLauncherEnabled
            self.isScreenshotShelfEnabled = isScreenshotShelfEnabled
            self.isCursorPaletteEnabled = isCursorPaletteEnabled
            self.isSideDockVisible = isSideDockVisible
            self.language = language
            self.appearanceTheme = appearanceTheme
            self.brightnessStepFraction = brightnessStepFraction
            self.animationSpeedMultiplier = animationSpeedMultiplier
            self.verboseDebugEnabled = verboseDebugEnabled
            self.displays = displays
            self.profileCount = profileCount
            self.extraPathsToRedact = extraPathsToRedact
            self.generatedAt = generatedAt
        }
    }

    public static func build(from input: Input) -> String {
        let formatter = ISO8601DateFormatter()
        var lines: [String] = []
        lines.append("MacStash Diagnostics Report")
        lines.append("===========================")
        lines.append("Generated At: \(formatter.string(from: input.generatedAt))")
        lines.append("App Version: \(input.appVersion)")
        lines.append("macOS Version: \(input.osVersion)")
        lines.append("Verbose Debug Logging: \(input.verboseDebugEnabled ? "enabled" : "disabled")")
        lines.append("")
        lines.append("[Modules]")
        lines.append("Master Enabled: \(input.isEnabled)")
        lines.append("Corner Dials: \(input.isCornerDialsEnabled)")
        lines.append("Edge Sliders: \(input.isEdgeSlidersEnabled)")
        lines.append("Radial Launcher: \(input.isRadialLauncherEnabled)")
        lines.append("Screenshot Shelf: \(input.isScreenshotShelfEnabled)")
        lines.append("Cursor Palette: \(input.isCursorPaletteEnabled)")
        lines.append("Second Dock Visible: \(input.isSideDockVisible)")
        lines.append("")
        lines.append("[Preferences]")
        lines.append("Language: \(input.language)")
        lines.append("Appearance Theme: \(input.appearanceTheme)")
        lines.append("Brightness Step Fraction: \(String(format: "%.2f", input.brightnessStepFraction))")
        lines.append("Animation Speed Multiplier: \(String(format: "%.2f", input.animationSpeedMultiplier))")
        lines.append("App Profiles Count: \(input.profileCount)")
        lines.append("")
        lines.append("[Displays] (\(input.displays.count))")
        if input.displays.isEmpty {
            lines.append("- None detected")
        } else {
            for (idx, d) in input.displays.enumerated() {
                lines.append("- Display \(idx + 1): \(d.name) | builtIn=\(d.isBuiltIn) | method=\(d.method)")
            }
        }
        if !input.extraPathsToRedact.isEmpty {
            lines.append("")
            lines.append("[Paths]")
            for path in input.extraPathsToRedact {
                lines.append("- \(redactUserPaths(in: path))")
            }
        }
        return redactUserPaths(in: lines.joined(separator: "\n"))
    }

    public static func redactUserPaths(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"/Users/[^/\s:,;"']+"#, options: []) else {
            return text
        }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "/Users/<redacted>")
    }
}
