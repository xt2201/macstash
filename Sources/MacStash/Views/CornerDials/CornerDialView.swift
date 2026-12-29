import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct CornerDialView: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var nowPlaying = NowPlayingManager.shared
    @ObservedObject private var keepAwake = KeepAwakeManager.shared
    public let corner: CornerPosition
    public let displayID: CGDirectDisplayID

    @State private var isDragging: Bool = false
    @State private var dragValue: Double = 0.5
    @State private var isCenterPressing: Bool = false
    @State private var centerHoldProgress: CGFloat = 0.0
    @State private var centerHoldStartUptime: TimeInterval? = nil
    @State private var didTriggerCenterHold: Bool = false
    @State private var centerHoldTimer: Timer? = nil

    private static let centerHoldThresholdSeconds: TimeInterval = 0.35

    private var dialSize: CGFloat {
        appState.settings.dialRadiusPoints
    }

    private var totalSize: CGFloat {
        dialSize + Defaults.HotCorner.cornerWindowPaddingPoints
    }

    public init(appState: AppState, corner: CornerPosition, displayID: CGDirectDisplayID = 0) {
        self.appState = appState
        self.corner = corner
        self.displayID = displayID
    }

    private var action: ControlAction {
        appState.action(for: corner)
    }

    private var actionColors: [Color] {
        if action == .timer && appState.pomodoroMode != .focus {
            return DSColor.timerBreakGradient
        }
        if action == .mediaPlayback && nowPlaying.hasMedia {
            return [nowPlaying.artworkTint, nowPlaying.artworkSecondaryTint]
        }
        return DSColor.actionGradient(for: action, isMuted: action == .volume && appState.audio.isMuted)
    }

    private func liveValue(at uptime: TimeInterval) -> Double {
        if isDragging {
            return dragValue
        }
        if action == .volume && appState.audio.isMuted {
            return 0.0
        }
        if action == .mediaPlayback {
            return nowPlaying.liveProgressFraction(at: uptime)
        }
        return appState.getValue(for: action, displayID: displayID)
    }

    public var body: some View {
        let isVisible = appState.isEnabled && appState.isCornerDialsEnabled && action != .none

        ZStack(alignment: alignment(for: corner)) {
            if isVisible {
                let metrics = CornerDialMetrics(dialSize: dialSize)
                let geom = RadialDialGeometry(
                    corner: corner,
                    size: CGSize(width: dialSize, height: dialSize),
                    outerRadius: metrics.tickOuterRadius,
                    innerRadius: metrics.badgeOuterRadius
                )

                let isExpanded = isDragging || (appState.activeCorner == corner && appState.activeDisplayID == displayID)
                let hasVisibleSatellites = isExpanded && (
                    action == .timer
                    || action == .keepAwake
                    || action == .mediaPlayback
                    || action == .volume
                    || action == .brightness
                    || action == .keyboardBrightness
                )
                let isHubExpandedForCorner = appState.activeQuickHub != nil
                    && appState.activeQuickHubCorner == corner
                    && appState.activeQuickHubDisplayID == displayID
                let isBlackout = action == .brightness && appState.isBlackoutActive(displayID: displayID)
                let shouldReduceMotion = appState.settings.respectReduceMotion && NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                let shouldRunLiveMediaClock = isExpanded
                    && (action == .mediaPlayback || (action == .volume && nowPlaying.hasMedia))
                    && nowPlaying.isPlaying
                    && !nowPlaying.isInteractiveScrubbing
                    && !isDragging

                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !shouldRunLiveMediaClock)) { _ in
                    let uptime = ProcessInfo.processInfo.systemUptime
                    let currentValue = liveValue(at: uptime)
                    let liveMediaTimeText: String? = (action == .mediaPlayback && nowPlaying.hasMedia)
                        || (action == .volume && nowPlaying.hasMedia && nowPlaying.isPlaying && !isDragging)
                        ? nowPlaying.formatTime(nowPlaying.liveElapsedTime(at: uptime))
                        : nil
                    let isScrubbingMedia = action == .mediaPlayback && (isDragging || nowPlaying.isInteractiveScrubbing)

                    ZStack {
                        // 1. Sculpted Liquid Glass Quarter-Circle Backdrop Disc
                        QuarterCircleGlassBackdrop(
                            corner: corner,
                            dialSize: dialSize,
                            tint: actionColors.first ?? .clear
                        )
                        .opacity(appState.settings.dialOpacity)

                        // 2. Laser-etched tick marks with liquid glow illumination
                        DialTicksView(
                            geometry: geom,
                            value: currentValue,
                            accentColor: actionColors.first ?? .accentColor
                        )

                        // 3. Precision Luminous Fluid Arc with concentric orbital framing & meniscus knob
                        DialArcShape(
                            geometry: geom,
                            value: currentValue,
                            gradientColors: actionColors,
                            showOrbitalTrack: hasVisibleSatellites
                        )

                        // 4. Floating Glass Jewel Center Action Hub
                        // Tap/Click -> instant primary toggle (Mute/Blackout/Play-Pause/Pomodoro/KeepAwake)
                        // Press & Hold (0.35s) -> smooth progressive ring & opens Quick Hub
                        CenterActionBadge(
                            action: action,
                            corner: corner,
                            value: currentValue,
                            dialSize: dialSize,
                            isExpanded: isExpanded,
                            formattedTimer: appState.formattedTimerTime,
                            isPomodoroRunning: appState.isPomodoroRunning,
                            isPomodoroPaused: appState.isPomodoroPaused,
                            pomodoroMode: appState.pomodoroMode,
                            completedRounds: appState.pomodoroCompletedRounds,
                            totalRounds: appState.pomodoroTotalRounds,
                            isMuted: appState.audio.isMuted,
                            isKeyboardSupported: appState.keyboard.isSupported,
                            formattedKeepAwake: keepAwake.formattedRemaining,
                            tint: actionColors.first ?? .clear,
                            gradientColors: actionColors,
                            mediaTimeText: liveMediaTimeText,
                            scrubDeltaText: isScrubbingMedia ? nowPlaying.formattedScrubDelta : nil,
                            isScrubbing: isScrubbingMedia,
                            isHubExpanded: isHubExpandedForCorner,
                            isBlackoutActive: isBlackout,
                            isMediaPlaying: nowPlaying.isPlaying,
                            isPressing: isCenterPressing,
                            holdProgress: centerHoldProgress
                        )
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { value in
                                    let travel = hypot(value.translation.width, value.translation.height)
                                    if travel > 16.0 {
                                        cancelCenterHold()
                                        return
                                    }
                                    if !isCenterPressing && !didTriggerCenterHold {
                                        beginCenterHold(for: action)
                                    }
                                }
                                .onEnded { value in
                                    let travel = hypot(value.translation.width, value.translation.height)
                                    let shouldTap = !didTriggerCenterHold && travel <= 16.0
                                    cancelCenterHold()
                                    if shouldTap {
                                        ScreenManager.shared.handleCenterHubPrimaryClick(
                                            action: action,
                                            corner: corner,
                                            displayID: displayID
                                        )
                                    }
                                }
                        )

                        // 5. Satellite micro-controls
                        if isExpanded {
                            DialSatelliteCluster(
                                appState: appState,
                                action: action,
                                corner: corner,
                                geometry: geom,
                                satelliteRadius: metrics.satelliteRadius,
                                satSize: metrics.satelliteDiameter,
                                displayID: displayID
                            )
                        }
                    }
                    .frame(width: dialSize, height: dialSize)
                }
                .frame(width: dialSize, height: dialSize)
                .scaleEffect(shouldReduceMotion ? 1.0 : (isExpanded ? 1.0 : 0.05), anchor: unitPoint(for: corner))
                .opacity(isExpanded ? 1.0 : 0.0)
                .animation(
                    DSMotion.spring(
                        response: 0.30,
                        damping: 0.76,
                        speedMultiplier: appState.settings.animationSpeedMultiplier,
                        respectReduceMotion: appState.settings.respectReduceMotion
                    ),
                    value: isExpanded
                )
                .macStashTheme(appState.resolvedColorScheme)
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { gesture in
                            let center = geom.center
                            let loc = gesture.location
                            let dist = hypot(loc.x - center.x, loc.y - center.y)

                            // Ignore touches on center hub or outside dial perimeter
                            let centerDeadRadius = metrics.badgeOuterRadius
                            guard dist >= centerDeadRadius && dist <= dialSize + 30 else {
                                return
                            }

                            if action == .timer && appState.isPomodoroRunning {
                                return
                            }

                            let angle = calculateAngle(from: center, to: loc, corner: corner)
                            let norm = normalizeAngle(angle, for: corner)

                            if !isDragging {
                                isDragging = true
                            }

                            if action == .timer {
                                let mins = max(1, min(60, Int(round(norm * 60.0))))
                                let snapped = Double(mins) / 60.0
                                dragValue = snapped
                                appState.setValue(for: action, value: snapped, displayID: displayID)
                            } else if action == .keepAwake {
                                let snapped: Double
                                switch norm {
                                case ..<0.1: snapped = 0.0
                                case ..<0.3: snapped = 0.2
                                case ..<0.5: snapped = 0.4
                                case ..<0.7: snapped = 0.6
                                case ..<0.9: snapped = 0.8
                                default: snapped = 1.0
                                }
                                dragValue = snapped
                                appState.setValue(for: action, value: snapped, displayID: displayID)
                            } else if action == .mediaPlayback {
                                dragValue = norm
                                appState.nowPlaying.previewInteractiveScrub(toFraction: norm)
                            } else {
                                dragValue = norm
                                appState.setValue(for: action, value: norm, displayID: displayID)
                            }
                        }
                        .onEnded { _ in
                            if isDragging {
                                isDragging = false
                                if action == .mediaPlayback {
                                    appState.nowPlaying.previewInteractiveScrub(toFraction: dragValue)
                                    appState.nowPlaying.commitInteractiveScrub()
                                } else {
                                    appState.setValue(for: action, value: dragValue, displayID: displayID)
                                }
                                appState.saveSettings()
                            }
                        }
                )
            }
        }
        .frame(width: totalSize, height: totalSize, alignment: alignment(for: corner))
    }

    private func alignment(for corner: CornerPosition) -> Alignment {
        switch corner {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        }
    }

    private func unitPoint(for corner: CornerPosition) -> UnitPoint {
        switch corner {
        case .topLeft: return .topLeading
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .bottomRight: return .bottomTrailing
        }
    }

    private func calculateAngle(from center: CGPoint, to point: CGPoint, corner: CornerPosition) -> Double {
        let dx = Double(point.x - center.x)
        let dy = Double(point.y - center.y)
        var rad = atan2(dy, dx)
        if rad < 0 { rad += 2 * .pi }
        return rad * 180.0 / .pi
    }

    private func normalizeAngle(_ degrees: Double, for corner: CornerPosition) -> Double {
        switch corner {
        case .bottomRight:
            let clamped = max(180.0, min(270.0, degrees))
            return (clamped - 180.0) / 90.0
        case .bottomLeft:
            var deg = degrees
            if deg < 180.0 { deg += 360.0 }
            let clamped = max(270.0, min(360.0, deg))
            return (360.0 - clamped) / 90.0
        case .topRight:
            let clamped = max(90.0, min(180.0, degrees))
            return (clamped - 90.0) / 90.0
        case .topLeft:
            let clamped = max(0.0, min(90.0, degrees))
            return (90.0 - clamped) / 90.0
        }
    }

    private func beginCenterHold(for action: ControlAction) {
        guard CornerQuickHubPolicy.quickHubKind(for: action) != nil else {
            isCenterPressing = true
            return
        }
        isCenterPressing = true
        didTriggerCenterHold = false
        centerHoldProgress = 0.0
        let startUptime = ProcessInfo.processInfo.systemUptime
        centerHoldStartUptime = startUptime

        centerHoldTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { _ in
            Task { @MainActor in
                guard isCenterPressing, let started = centerHoldStartUptime, !didTriggerCenterHold else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - started
                let progress = min(1.0, elapsed / Self.centerHoldThresholdSeconds)
                centerHoldProgress = CGFloat(progress)
                if elapsed >= Self.centerHoldThresholdSeconds {
                    didTriggerCenterHold = true
                    cancelCenterHold()
                    if let kind = CornerQuickHubPolicy.quickHubKind(for: action) {
                        ScreenManager.shared.toggleQuickHub(kind, corner: corner, displayID: displayID)
                    }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        centerHoldTimer = timer
    }

    private func cancelCenterHold() {
        centerHoldTimer?.invalidate()
        centerHoldTimer = nil
        centerHoldStartUptime = nil
        isCenterPressing = false
        centerHoldProgress = 0.0
    }
}
