import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct CenterActionBadge: View {
    @Environment(\.colorScheme) private var colorScheme
    public let action: ControlAction
    public let corner: CornerPosition
    public let value: Double
    public let dialSize: CGFloat
    public let isExpanded: Bool
    public let formattedTimer: String
    public let isPomodoroRunning: Bool
    public let isPomodoroPaused: Bool
    public let pomodoroMode: PomodoroMode
    public let completedRounds: Int
    public let totalRounds: Int
    public let isMuted: Bool
    public let isKeyboardSupported: Bool
    public let formattedKeepAwake: String
    public let tint: Color
    public let gradientColors: [Color]?
    public let mediaTimeText: String?
    public let scrubDeltaText: String?
    public let isScrubbing: Bool
    public let isHubExpanded: Bool
    public let isBlackoutActive: Bool
    public let isMediaPlaying: Bool
    public let isPressing: Bool
    public let holdProgress: CGFloat

    @State private var isHovered: Bool = false

    public init(
        action: ControlAction,
        corner: CornerPosition,
        value: Double,
        dialSize: CGFloat,
        isExpanded: Bool,
        formattedTimer: String,
        isPomodoroRunning: Bool,
        isPomodoroPaused: Bool,
        pomodoroMode: PomodoroMode,
        completedRounds: Int,
        totalRounds: Int,
        isMuted: Bool,
        isKeyboardSupported: Bool,
        formattedKeepAwake: String,
        tint: Color,
        gradientColors: [Color]? = nil,
        mediaTimeText: String? = nil,
        scrubDeltaText: String? = nil,
        isScrubbing: Bool = false,
        isHubExpanded: Bool = false,
        isBlackoutActive: Bool = false,
        isMediaPlaying: Bool = false,
        isPressing: Bool = false,
        holdProgress: CGFloat = 0.0
    ) {
        self.action = action
        self.corner = corner
        self.value = value
        self.dialSize = dialSize
        self.isExpanded = isExpanded
        self.formattedTimer = formattedTimer
        self.isPomodoroRunning = isPomodoroRunning
        self.isPomodoroPaused = isPomodoroPaused
        self.pomodoroMode = pomodoroMode
        self.completedRounds = completedRounds
        self.totalRounds = totalRounds
        self.isMuted = isMuted
        self.isKeyboardSupported = isKeyboardSupported
        self.formattedKeepAwake = formattedKeepAwake
        self.tint = tint
        self.gradientColors = gradientColors
        self.mediaTimeText = mediaTimeText
        self.scrubDeltaText = scrubDeltaText
        self.isScrubbing = isScrubbing
        self.isHubExpanded = isHubExpanded
        self.isBlackoutActive = isBlackoutActive
        self.isMediaPlaying = isMediaPlaying
        self.isPressing = isPressing
        self.holdProgress = holdProgress
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private var accessibleDescription: String {
        let actionName = action.localizedDisplayName()
        if action == .timer {
            return "\(actionName): \(formattedTimer)"
        } else if action == .volume && isMuted {
            return "\(actionName): \(LocalizationService.shared.localized("dial.mute"))"
        } else if action == .brightness && isBlackoutActive {
            return "\(actionName): \(LocalizationService.shared.localized("hub.display.blackoutActive"))"
        } else if action == .keepAwake {
            return "\(actionName): \(formattedKeepAwake)"
        } else {
            return "\(actionName): \(Int(round(value * 100))) percent"
        }
    }

    private var accessibilityHintText: String {
        switch action {
        case .volume:
            return LocalizationService.shared.localized("hub.hint.volume")
        case .brightness:
            return LocalizationService.shared.localized("hub.hint.brightness")
        case .mediaPlayback:
            return LocalizationService.shared.localized("hub.hint.media")
        default:
            return LocalizationService.shared.localized("corners.action.toggle")
        }
    }

    public var body: some View {
        let metrics = CornerDialMetrics(dialSize: dialSize)
        let offset = metrics.badgeOffset(for: corner)
        let badgeSide = metrics.badgeDiameter
        let scale = metrics.contentScale
        let isDark = colorScheme == .dark
        let clampedValue = max(0.0, min(1.0, value))
        let ringColors: [Color] = {
            if action == .volume && isMuted {
                return [Color.red, Color.red.opacity(0.65)]
            }
            if action == .brightness && isBlackoutActive {
                return [Color.indigo, Color.indigo.opacity(0.6)]
            }
            if let explicit = gradientColors, !explicit.isEmpty {
                return explicit
            }
            return tint == .clear ? [Color.accentColor, Color.accentColor.opacity(0.7)] : [tint, tint.opacity(0.72)]
        }()
        let ringWidth = max(1.8, 2.2 * scale)
        let ringInset = max(2.8, 3.2 * scale)
        let clampedHold = max(0.0, min(1.0, holdProgress))
        let interactionScale: CGFloat = {
            guard !reduceMotion else { return 1.0 }
            if isPressing { return 0.94 }
            if isHovered { return 1.055 }
            if isHubExpanded { return 1.04 }
            return 1.0
        }()

        VStack(spacing: 1.5 * scale) {
            actionIconView(scale: scale)

            actionReadoutView(scale: scale)
        }
        .frame(width: badgeSide, height: badgeSide)
        .contentShape(Circle())
        .background(
            ZStack {
                if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                    Circle().fill(isDark ? Color(white: 0.16) : Color(white: 0.92))
                } else {
                    Circle().fill(.ultraThinMaterial)
                    Circle().fill(isDark ? Color.black.opacity(0.26) : Color.white.opacity(0.54))
                }
                if tint != .clear {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [tint.opacity(isHovered ? 0.38 : (isExpanded ? 0.30 : 0.18)), Color.clear],
                                center: .center,
                                startRadius: 2,
                                endRadius: badgeSide * 0.52
                            )
                        )
                }
            }
        )
        .overlay(
            ZStack {
                Circle()
                    .inset(by: ringInset)
                    .stroke(
                        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.08),
                        lineWidth: ringWidth
                    )

                if clampedValue > 0.01 {
                    Circle()
                        .inset(by: ringInset)
                        .trim(from: 0, to: clampedValue)
                        .stroke(
                            LinearGradient(
                                colors: ringColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                }

                Circle()
                    .strokeBorder(
                        LinearGradient(
                            stops: [
                                .init(color: Color.white.opacity(isHovered ? 0.82 : (isExpanded ? (isDark ? 0.62 : 0.82) : 0.50)), location: 0.0),
                                .init(color: Color.primary.opacity(0.11), location: 0.52),
                                .init(color: (tint == .clear ? Color.primary : tint).opacity(isHovered ? 0.52 : 0.34), location: 1.0)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: (isHovered || isScrubbing || isHubExpanded) ? 1.6 : 1.0
                    )

                // Progressive luminous hold ring when pressing & holding (0.35s) to expand Quick Hub
                if clampedHold > 0.01 {
                    Circle()
                        .inset(by: 0.8)
                        .trim(from: 0, to: clampedHold)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white, ringColors.first ?? .accentColor],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            style: StrokeStyle(lineWidth: max(2.4, 2.8 * scale), lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .shadow(color: (ringColors.first ?? .accentColor).opacity(0.6), radius: 4)
                }
            }
        )
        .shadow(color: Color.black.opacity(isDark ? 0.38 : 0.16), radius: max(5, 6 * scale), x: 0, y: 2.5)
        .scaleEffect(interactionScale)
        .animation(reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.78), value: isPressing)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.76), value: isHovered)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.76), value: isHubExpanded)
        .offset(x: offset.x, y: offset.y)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleDescription)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(.isButton)
        .help(accessibilityHintText)
        .onHover { hovering in
            isHovered = hovering
        }
    }

    @ViewBuilder
    private func actionIconView(scale: CGFloat) -> some View {
        let iconSize = 16.5 * scale
        let resolvedGradient = action == .timer
            ? (pomodoroMode == .focus ? DSColor.timerFocusGradient : DSColor.timerBreakGradient)
            : DSColor.actionGradient(for: action, isMuted: action == .volume && isMuted)

        if action == .timer {
            let timerAccent = resolvedGradient.first ?? .purple
            HStack(spacing: 2.5 * scale) {
                Image(systemName: isPomodoroRunning ? "pause.fill" : "play.fill")
                    .font(.system(size: 7.5 * scale, weight: .bold))
                    .foregroundColor(timerAccent)

                Image(systemName: pomodoroMode == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                    .font(.system(size: 13.0 * scale, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom))
            }
        } else if action == .keepAwake {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: iconSize, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom))
        } else if action == .volume {
            Image(systemName: isMuted ? "speaker.slash.fill" : (value > 0.66 ? "speaker.wave.3.fill" : (value > 0.33 ? "speaker.wave.2.fill" : (value > 0.01 ? "speaker.wave.1.fill" : "speaker.fill"))))
                .font(.system(size: iconSize, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom))
        } else if action == .brightness {
            Image(systemName: isBlackoutActive ? "moon.fill" : "sun.max.fill")
                .font(.system(size: iconSize, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(
                    isBlackoutActive
                        ? LinearGradient(colors: [Color.indigo, Color.purple], startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom)
                )
        } else if action == .keyboardBrightness {
            Image(systemName: isKeyboardSupported ? "keyboard.fill" : "keyboard.badge.ellipsis")
                .font(.system(size: iconSize, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(
                    isKeyboardSupported
                        ? LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom)
                        : LinearGradient(colors: [Color.secondary, Color.secondary.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                )
        } else if action == .mediaPlayback {
            Image(systemName: isMediaPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: iconSize * 0.92, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(LinearGradient(colors: resolvedGradient, startPoint: .top, endPoint: .bottom))
        } else {
            Image(systemName: action.systemImage)
                .font(.system(size: iconSize, weight: .bold))
                .symbolRenderingMode(.hierarchical)
                .foregroundColor(resolvedGradient.first ?? .accentColor)
        }
    }

    @ViewBuilder
    private func actionReadoutView(scale: CGFloat) -> some View {
        if action == .timer {
            VStack(spacing: 1.5 * scale) {
                Text(formattedTimer)
                    .font(.system(size: 10.5 * scale, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.primary)

                if totalRounds > 0 {
                    HStack(spacing: 2.5 * scale) {
                        ForEach(0..<min(totalRounds, 6), id: \.self) { roundIndex in
                            Circle()
                                .fill(roundIndex < completedRounds ? (pomodoroMode == .focus ? Color.purple : Color.green) : Color.secondary.opacity(0.35))
                                .frame(width: 3.0 * scale, height: 3.0 * scale)
                        }
                    }
                }
            }
        } else if action == .keepAwake {
            Text(formattedKeepAwake)
                .font(.system(size: 10.0 * scale, weight: .heavy, design: .rounded))
                .foregroundColor(value > 0 ? .primary : .secondary)
        } else if action == .volume && isMuted {
            Text(LocalizationService.shared.localized("dial.mute"))
                .font(.system(size: 9.5 * scale, weight: .heavy, design: .rounded))
                .foregroundColor(.red)
        } else if action == .brightness && isBlackoutActive {
            Text(LocalizationService.shared.localized("hub.display.off"))
                .font(.system(size: 9.5 * scale, weight: .heavy, design: .rounded))
                .foregroundColor(.indigo)
        } else if (action == .volume || action == .mediaPlayback), let time = mediaTimeText, !time.isEmpty {
            VStack(spacing: 0.5 * scale) {
                Text(time)
                    .font(.system(size: (scrubDeltaText != nil ? 9.0 : 9.5) * scale, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.primary)

                if let delta = scrubDeltaText {
                    Text(delta)
                        .font(.system(size: 7.5 * scale, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(tint == .clear ? .accentColor : tint)
                }
            }
        } else if action == .keyboardBrightness && !isKeyboardSupported {
            Text(LocalizationService.shared.localized("dial.na"))
                .font(.system(size: 10.0 * scale, weight: .heavy, design: .rounded))
                .foregroundColor(.secondary)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 1.0 * scale) {
                Text("\(Int(round(value * 100)))")
                    .font(.system(size: 13.5 * scale, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.primary)

                Text("%")
                    .font(.system(size: 8.0 * scale, weight: .semibold, design: .rounded))
                    .foregroundColor(.secondary)
            }
        }
    }

    public static func badgeSide(for dialSize: CGFloat) -> CGFloat {
        CornerDialMetrics(dialSize: dialSize).badgeDiameter
    }

    public static func cornerMargin(for dialSize: CGFloat) -> CGFloat {
        CornerDialMetrics(dialSize: dialSize).edgeWallMargin
    }

    public static func offsetDist(for dialSize: CGFloat) -> CGFloat {
        CornerDialMetrics(dialSize: dialSize).badgeCenterOffsetDistance
    }

    public static func badgeOffset(for corner: CornerPosition, in size: CGFloat) -> CGPoint {
        CornerDialMetrics(dialSize: size).badgeOffset(for: corner)
    }

    public static func badgeOuterRadius(for dialSize: CGFloat) -> CGFloat {
        CornerDialMetrics(dialSize: dialSize).badgeOuterRadius
    }
}
