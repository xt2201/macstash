import Foundation

public enum TrackpadPadMode: Equatable, Sendable {
    case idle
    case armed(since: TimeInterval)
    case pressingButton(index: Int, startPoint: TrackpadPoint, startUptime: TimeInterval, fingerID: Int32)
    case slidingLeft(fingerID: Int32, anchorY: Double, anchorValue: Double, currentValue: Double)
    case slidingRight(fingerID: Int32, anchorY: Double, anchorValue: Double, currentValue: Double)
    case slidingBottom(fingerID: Int32, anchorX: Double, anchorValue: Double, currentValue: Double, lastStepIndex: Int)
    case drawingStroke(fingerID: Int32, points: [TrackpadPoint], startUptime: TimeInterval)
    case suppressedUntilRelease

    public var isInteracting: Bool {
        switch self {
        case .pressingButton, .slidingLeft, .slidingRight, .slidingBottom, .drawingStroke:
            return true
        case .idle, .armed, .suppressedUntilRelease:
            return false
        }
    }

    public var isHUDActive: Bool {
        switch self {
        case .idle, .suppressedUntilRelease:
            return false
        default:
            return true
        }
    }
}

public enum TrackpadPadEvent: Equatable, Sendable {
    case modifierChanged(isTriggerHeld: Bool, hasUnexpectedModifiers: Bool, uptime: TimeInterval)
    case keyDownWhileModifierHeld(keyCode: UInt16)
    case touchFrame(
        frame: TrackpadFrame,
        uptime: TimeInterval,
        currentLeftValue: Double,
        currentRightValue: Double,
        currentBottomValue: Double
    )
    case forceReset
}

public enum TrackpadPadEffect: Equatable, Sendable {
    case hudVisibilityChanged(Bool)
    case pointerSuppressionChanged(Bool)
    case highlightZone(TrackpadZone?)
    case triggerButton(index: Int)
    case updateLeftSlider(value: Double)
    case updateRightSlider(value: Double)
    case updateBottomBar(value: Double, stepDelta: Int)
    case strokeUpdated([TrackpadPoint])
    case evaluateStroke([TrackpadPoint])
    case hapticTick
    case hapticBoundary
    case hapticConfirm
}

/// Deterministic state machine driving Trackpad Pad interactions.
/// Guarantees shortcut preservation (`Cmd+C`/`Cmd+V`/`Cmd+Tab`), pre-existing finger immunity (`Cmd+Click`),
/// persistent `armedSince` across consecutive gestures, immediate disarm on release, and jitter-free zone locking.
public struct TrackpadPadStateMachine: Equatable, Sendable {
    public private(set) var mode: TrackpadPadMode = .idle
    public private(set) var ignoredFingerIDs: Set<Int32> = []
    private var armedSince: TimeInterval = 0.0
    private var awaitingPreExistingCheck: Bool = false
    private var lastSliderNotch: Int = -1
    private var lastBoundaryState: Int = 0 // -1 min, 0 mid, 1 max

    public init() {}

    public mutating func handle(
        _ event: TrackpadPadEvent,
        layout: TrackpadZoneLayout,
        buttonCount: Int,
        sliderMode: TrackpadSliderMode,
        activationDelaySeconds: TimeInterval = 0.0
    ) -> [TrackpadPadEffect] {
        switch event {
        case .forceReset:
            return resetToIdle()

        case .modifierChanged(let isTriggerHeld, let hasUnexpectedModifiers, let uptime):
            if !isTriggerHeld {
                return resetToIdle()
            }
            switch mode {
            case .idle:
                if hasUnexpectedModifiers {
                    mode = .suppressedUntilRelease
                    return [.pointerSuppressionChanged(false), .hudVisibilityChanged(false)]
                }
                armedSince = uptime
                awaitingPreExistingCheck = true
                ignoredFingerIDs.removeAll()
                mode = .armed(since: uptime)
                return [.hudVisibilityChanged(true)]
            case .armed:
                if hasUnexpectedModifiers {
                    mode = .suppressedUntilRelease
                    return [
                        .pointerSuppressionChanged(false),
                        .hudVisibilityChanged(false),
                        .highlightZone(nil),
                        .strokeUpdated([])
                    ]
                }
                return []
            case .suppressedUntilRelease:
                return []
            case .pressingButton, .slidingLeft, .slidingRight, .slidingBottom, .drawingStroke:
                if hasUnexpectedModifiers {
                    mode = .suppressedUntilRelease
                    return [
                        .pointerSuppressionChanged(false),
                        .hudVisibilityChanged(false),
                        .highlightZone(nil),
                        .strokeUpdated([])
                    ]
                }
                return []
            }

        case .keyDownWhileModifierHeld:
            guard mode != .idle && mode != .suppressedUntilRelease else {
                return []
            }
            mode = .suppressedUntilRelease
            return [
                .pointerSuppressionChanged(false),
                .hudVisibilityChanged(false),
                .highlightZone(nil),
                .strokeUpdated([])
            ]

        case .touchFrame(let frame, let uptime, let currentLeftValue, let currentRightValue, let currentBottomValue):
            return handleTouchFrame(
                frame,
                uptime: uptime,
                currentLeftValue: currentLeftValue,
                currentRightValue: currentRightValue,
                currentBottomValue: currentBottomValue,
                layout: layout,
                buttonCount: buttonCount,
                sliderMode: sliderMode,
                activationDelaySeconds: activationDelaySeconds
            )
        }
    }

    private mutating func resetToIdle() -> [TrackpadPadEffect] {
        let wasActive = mode != .idle
        mode = .idle
        armedSince = 0.0
        awaitingPreExistingCheck = false
        ignoredFingerIDs.removeAll()
        lastSliderNotch = -1
        lastBoundaryState = 0
        guard wasActive else { return [] }
        return [
            .pointerSuppressionChanged(false),
            .hudVisibilityChanged(false),
            .highlightZone(nil),
            .strokeUpdated([])
        ]
    }

    private mutating func handleTouchFrame(
        _ frame: TrackpadFrame,
        uptime: TimeInterval,
        currentLeftValue: Double,
        currentRightValue: Double,
        currentBottomValue: Double,
        layout: TrackpadZoneLayout,
        buttonCount: Int,
        sliderMode: TrackpadSliderMode,
        activationDelaySeconds: TimeInterval
    ) -> [TrackpadPadEffect] {
        let allActive = frame.activeContacts
        let activeIDs = Set(allActive.map(\.id))

        // Prune lifted fingers from ignored set so subsequent fresh touches are accepted.
        if !ignoredFingerIDs.isEmpty {
            ignoredFingerIDs.formIntersection(activeIDs)
        }

        // Fingers already resting on the trackpad (.touching, not .makeTouch) when the trigger
        // modifier was pressed are immune until lifted so Cmd+Click/Cmd+Drag is never hijacked.
        if awaitingPreExistingCheck {
            for contact in allActive where contact.state == .touching {
                ignoredFingerIDs.insert(contact.id)
            }
            awaitingPreExistingCheck = false
        }

        let eligible = allActive.filter { !ignoredFingerIDs.contains($0.id) }

        switch mode {
        case .idle, .suppressedUntilRelease:
            return []

        case .armed:
            guard (uptime - armedSince) >= activationDelaySeconds else { return [] }
            guard allActive.count == 1, eligible.count == 1, let contact = eligible.first else { return [] }
            let zone = layout.zone(at: contact.position, buttonCount: buttonCount)
            switch zone {
            case .deadZone:
                return []
            case .topButton(let idx):
                mode = .pressingButton(
                    index: idx,
                    startPoint: contact.position,
                    startUptime: uptime,
                    fingerID: contact.id
                )
                return [
                    .pointerSuppressionChanged(true),
                    .highlightZone(.topButton(index: idx))
                ]
            case .leftSlider:
                let startVal = sliderMode == .absolute
                    ? layout.normalizedVerticalValue(forY: contact.position.y)
                    : currentLeftValue
                lastSliderNotch = Int((startVal * 25.0).rounded())
                lastBoundaryState = 0
                mode = .slidingLeft(
                    fingerID: contact.id,
                    anchorY: contact.position.y,
                    anchorValue: currentLeftValue,
                    currentValue: startVal
                )
                var effects: [TrackpadPadEffect] = [
                    .pointerSuppressionChanged(true),
                    .highlightZone(.leftSlider),
                    .hapticTick
                ]
                if sliderMode == .absolute {
                    effects.append(.updateLeftSlider(value: startVal))
                }
                return effects
            case .rightSlider:
                let startVal = sliderMode == .absolute
                    ? layout.normalizedVerticalValue(forY: contact.position.y)
                    : currentRightValue
                lastSliderNotch = Int((startVal * 25.0).rounded())
                lastBoundaryState = 0
                mode = .slidingRight(
                    fingerID: contact.id,
                    anchorY: contact.position.y,
                    anchorValue: currentRightValue,
                    currentValue: startVal
                )
                var effects: [TrackpadPadEffect] = [
                    .pointerSuppressionChanged(true),
                    .highlightZone(.rightSlider),
                    .hapticTick
                ]
                if sliderMode == .absolute {
                    effects.append(.updateRightSlider(value: startVal))
                }
                return effects
            case .bottomBar:
                let startVal = sliderMode == .absolute
                    ? layout.normalizedHorizontalValue(forX: contact.position.x)
                    : currentBottomValue
                let stepIdx = Int((contact.position.x / Defaults.TrackpadPad.bottomBarStepSpan).rounded(.down))
                lastSliderNotch = Int((startVal * 25.0).rounded())
                lastBoundaryState = 0
                mode = .slidingBottom(
                    fingerID: contact.id,
                    anchorX: contact.position.x,
                    anchorValue: currentBottomValue,
                    currentValue: startVal,
                    lastStepIndex: stepIdx
                )
                var effects: [TrackpadPadEffect] = [
                    .pointerSuppressionChanged(true),
                    .highlightZone(.bottomBar),
                    .hapticTick
                ]
                if sliderMode == .absolute {
                    effects.append(.updateBottomBar(value: startVal, stepDelta: 0))
                }
                return effects
            case .centerCanvas:
                mode = .drawingStroke(
                    fingerID: contact.id,
                    points: [contact.position],
                    startUptime: uptime
                )
                return [
                    .pointerSuppressionChanged(true),
                    .highlightZone(.centerCanvas),
                    .strokeUpdated([contact.position])
                ]
            }

        case .pressingButton(let idx, let startPoint, let startUptime, let fingerID):
            if allActive.count >= 2 {
                mode = .armed(since: armedSince)
                return [.pointerSuppressionChanged(false), .highlightZone(nil)]
            }
            if let contact = allActive.first(where: { $0.id == fingerID }) {
                let travel = contact.position.distance(to: startPoint)
                let currentZone = layout.zone(at: contact.position, buttonCount: buttonCount, lockedZone: .topButton(index: idx))
                if travel > Defaults.TrackpadPad.buttonMaxTravelNormalized || currentZone != .topButton(index: idx) {
                    mode = .armed(since: armedSince)
                    return [.pointerSuppressionChanged(false), .highlightZone(nil)]
                }
                return []
            }
            // Finger lifted: fire only if tap was brisk and stayed inside slot.
            mode = .armed(since: armedSince)
            let elapsed = uptime - startUptime
            if elapsed <= Defaults.TrackpadPad.buttonMaxTapDurationSeconds {
                return [.pointerSuppressionChanged(false), .highlightZone(nil), .triggerButton(index: idx), .hapticConfirm]
            }
            return [.pointerSuppressionChanged(false), .highlightZone(nil)]

        case .slidingLeft(let fingerID, let anchorY, let anchorValue, _):
            guard let contact = allActive.first(where: { $0.id == fingerID }) else {
                mode = .armed(since: armedSince)
                lastBoundaryState = 0
                return [.pointerSuppressionChanged(false), .highlightZone(nil)]
            }
            let nextVal = computeVerticalValue(
                y: contact.position.y,
                anchorY: anchorY,
                anchorValue: anchorValue,
                layout: layout,
                sliderMode: sliderMode
            )
            mode = .slidingLeft(fingerID: fingerID, anchorY: anchorY, anchorValue: anchorValue, currentValue: nextVal)
            var effects: [TrackpadPadEffect] = [.updateLeftSlider(value: nextVal)]
            appendSliderHaptics(for: nextVal, into: &effects)
            return effects

        case .slidingRight(let fingerID, let anchorY, let anchorValue, _):
            guard let contact = allActive.first(where: { $0.id == fingerID }) else {
                mode = .armed(since: armedSince)
                lastBoundaryState = 0
                return [.pointerSuppressionChanged(false), .highlightZone(nil)]
            }
            let nextVal = computeVerticalValue(
                y: contact.position.y,
                anchorY: anchorY,
                anchorValue: anchorValue,
                layout: layout,
                sliderMode: sliderMode
            )
            mode = .slidingRight(fingerID: fingerID, anchorY: anchorY, anchorValue: anchorValue, currentValue: nextVal)
            var effects: [TrackpadPadEffect] = [.updateRightSlider(value: nextVal)]
            appendSliderHaptics(for: nextVal, into: &effects)
            return effects

        case .slidingBottom(let fingerID, let anchorX, let anchorValue, _, let lastStepIndex):
            guard let contact = allActive.first(where: { $0.id == fingerID }) else {
                mode = .armed(since: armedSince)
                lastBoundaryState = 0
                return [.pointerSuppressionChanged(false), .highlightZone(nil)]
            }
            let nextVal: Double
            switch sliderMode {
            case .absolute:
                nextVal = layout.normalizedHorizontalValue(forX: contact.position.x)
            case .relative:
                nextVal = max(0.0, min(1.0, anchorValue + (contact.position.x - anchorX) * Defaults.TrackpadPad.relativeSliderGain))
            }
            let newStepIndex = Int((contact.position.x / Defaults.TrackpadPad.bottomBarStepSpan).rounded(.down))
            let stepDelta = newStepIndex - lastStepIndex
            mode = .slidingBottom(
                fingerID: fingerID,
                anchorX: anchorX,
                anchorValue: anchorValue,
                currentValue: nextVal,
                lastStepIndex: newStepIndex
            )
            var effects: [TrackpadPadEffect] = [.updateBottomBar(value: nextVal, stepDelta: stepDelta)]
            if stepDelta != 0 {
                effects.append(.hapticTick)
            } else {
                appendSliderHaptics(for: nextVal, into: &effects)
            }
            return effects

        case .drawingStroke(let fingerID, var points, let startUptime):
            if allActive.count >= 2 {
                mode = .armed(since: armedSince)
                return [.pointerSuppressionChanged(false), .highlightZone(nil), .strokeUpdated([])]
            }
            guard let contact = allActive.first(where: { $0.id == fingerID }) else {
                mode = .armed(since: armedSince)
                if points.count >= Defaults.TrackpadPad.minStrokePoints {
                    return [.pointerSuppressionChanged(false), .highlightZone(nil), .strokeUpdated([]), .evaluateStroke(points)]
                }
                return [.pointerSuppressionChanged(false), .highlightZone(nil), .strokeUpdated([])]
            }
            if let last = points.last {
                if contact.position.distance(to: last) >= 0.004 {
                    points.append(contact.position)
                    if points.count > 256 {
                        points.removeFirst(points.count - 256)
                    }
                }
            } else {
                points.append(contact.position)
            }
            mode = .drawingStroke(fingerID: fingerID, points: points, startUptime: startUptime)
            return [.strokeUpdated(points)]
        }
    }

    private func computeVerticalValue(
        y: Double,
        anchorY: Double,
        anchorValue: Double,
        layout: TrackpadZoneLayout,
        sliderMode: TrackpadSliderMode
    ) -> Double {
        switch sliderMode {
        case .absolute:
            return layout.normalizedVerticalValue(forY: y)
        case .relative:
            let delta = (y - anchorY) * Defaults.TrackpadPad.relativeSliderGain
            return max(0.0, min(1.0, anchorValue + delta))
        }
    }

    private mutating func appendSliderHaptics(for value: Double, into effects: inout [TrackpadPadEffect]) {
        if value <= 0.001 && lastBoundaryState != -1 {
            lastBoundaryState = -1
            effects.append(.hapticBoundary)
            return
        }
        if value >= 0.999 && lastBoundaryState != 1 {
            lastBoundaryState = 1
            effects.append(.hapticBoundary)
            return
        }
        if value > 0.02 && value < 0.98 {
            lastBoundaryState = 0
        }
        let notch = Int((value * 25.0).rounded())
        if notch != lastSliderNotch {
            lastSliderNotch = notch
            effects.append(.hapticTick)
        }
    }
}
