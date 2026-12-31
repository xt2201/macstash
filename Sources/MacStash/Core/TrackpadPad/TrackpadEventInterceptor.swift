import Foundation
import AppKit
import CoreGraphics
import MacStashCore

/// Lock-guarded state read directly from the `CGEventTap` C callback with zero MainActor hops.
final class TrackpadInterceptorFastState: @unchecked Sendable {
    static let shared = TrackpadInterceptorFastState()

    private let lock = NSLock()
    var eventTapPort: CFMachPort?
    private var isEnabled: Bool = false
    private var triggerModifier: TrackpadModifierTrigger = .command
    private var isTriggerHeld: Bool = false
    private var hasUnexpectedModifiers: Bool = false
    private var activeTouchCount: Int = 0
    private var hasNewTouchSinceTrigger: Bool = false
    private var isSuppressedByKeyChord: Bool = false
    private var suppressPointerUntilUptime: TimeInterval = 0.0
    private var isPointerSuppressedByStateMachine: Bool = false

    private var onModifierChanged: (@Sendable (Bool, Bool, TimeInterval) -> Void)?
    private var onKeyDownWhileHeld: (@Sendable (UInt16) -> Void)?

    private init() {}

    func configureHandlers(
        onModifierChanged: @escaping @Sendable (Bool, Bool, TimeInterval) -> Void,
        onKeyDownWhileHeld: @escaping @Sendable (UInt16) -> Void
    ) {
        lock.lock()
        self.onModifierChanged = onModifierChanged
        self.onKeyDownWhileHeld = onKeyDownWhileHeld
        lock.unlock()
    }

    func setConfig(isEnabled: Bool, triggerModifier: TrackpadModifierTrigger) {
        lock.lock()
        self.isEnabled = isEnabled
        self.triggerModifier = triggerModifier
        if !isEnabled {
            isTriggerHeld = false
            hasUnexpectedModifiers = false
            hasNewTouchSinceTrigger = false
            isSuppressedByKeyChord = false
            isPointerSuppressedByStateMachine = false
            suppressPointerUntilUptime = 0.0
        }
        lock.unlock()
    }

    func setFastPathTouchState(activeCount: Int, hasMakeTouch: Bool) {
        lock.lock()
        let clamped = max(0, activeCount)
        activeTouchCount = clamped
        if clamped == 0 {
            hasNewTouchSinceTrigger = false
            suppressPointerUntilUptime = 0.0
        } else if clamped >= 2 {
            // Multi-finger gestures (Cmd+Scroll, Cmd+Pinch zoom) must always pass through.
            suppressPointerUntilUptime = 0.0
        } else if isTriggerHeld && !hasUnexpectedModifiers && !isSuppressedByKeyChord {
            if hasMakeTouch {
                hasNewTouchSinceTrigger = true
            }
            // Only suppress pointer movement for a fresh contact made AFTER the trigger modifier
            // was pressed (or when explicitly locked by the state machine). Pre-existing resting
            // fingers moving the cursor must never freeze.
            if hasNewTouchSinceTrigger || isPointerSuppressedByStateMachine {
                suppressPointerUntilUptime = ProcessInfo.processInfo.systemUptime + Defaults.TrackpadPad.pointerReleaseGraceSeconds
            }
        }
        lock.unlock()
    }

    func setPointerSuppressedByStateMachine(_ suppressed: Bool) {
        lock.lock()
        isPointerSuppressedByStateMachine = suppressed
        if suppressed {
            suppressPointerUntilUptime = ProcessInfo.processInfo.systemUptime + Defaults.TrackpadPad.pointerReleaseGraceSeconds
        } else {
            suppressPointerUntilUptime = 0.0
        }
        lock.unlock()
    }

    func resetTransientState() {
        lock.lock()
        isTriggerHeld = false
        hasUnexpectedModifiers = false
        activeTouchCount = 0
        hasNewTouchSinceTrigger = false
        isSuppressedByKeyChord = false
        isPointerSuppressedByStateMachine = false
        suppressPointerUntilUptime = 0.0
        lock.unlock()
    }

    func clearHandlers() {
        lock.lock()
        onModifierChanged = nil
        onKeyDownWhileHeld = nil
        eventTapPort = nil
        lock.unlock()
    }

    func setEventTapPort(_ port: CFMachPort?) {
        lock.lock()
        eventTapPort = port
        lock.unlock()
    }

    func currentEventTapPort() -> CFMachPort? {
        lock.lock()
        defer { lock.unlock() }
        return eventTapPort
    }

    /// Evaluates an incoming `CGEvent` and returns `true` when the event should be swallowed.
    func handleEvent(type: CGEventType, event: CGEvent) -> Bool {
        // Ignore synthetic key chords posted by MacStash itself to prevent self-suppression loops.
        if event.getIntegerValueField(.eventSourceUserData) == TrackpadEventInterceptor.syntheticEventMagic {
            return false
        }

        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let port = currentEventTapPort()
            if let port {
                CGEvent.tapEnable(tap: port, enable: true)
            }
            AppLogger.trackpadPad.warning("CGEventTap was disabled (\(type.rawValue)); re-enabled automatically.")
            return false
        }

        let now = ProcessInfo.processInfo.systemUptime

        if type == .flagsChanged {
            let flags = event.flags
            var notify: (@Sendable (Bool, Bool, TimeInterval) -> Void)?
            var held = false
            var unexpected = false

            lock.lock()
            let enabled = isEnabled
            let trigger = triggerModifier
            if enabled {
                let evaluated = Self.evaluateModifiers(flags: flags, trigger: trigger)
                held = evaluated.isTriggerHeld
                unexpected = evaluated.hasUnexpectedModifiers
                let changed = (held != isTriggerHeld) || (unexpected != hasUnexpectedModifiers)
                let triggerBecameHeld = held && !isTriggerHeld
                isTriggerHeld = held
                hasUnexpectedModifiers = unexpected
                if !held {
                    hasNewTouchSinceTrigger = false
                    isSuppressedByKeyChord = false
                    isPointerSuppressedByStateMachine = false
                    suppressPointerUntilUptime = 0.0
                } else if triggerBecameHeld {
                    hasNewTouchSinceTrigger = false
                }
                if changed {
                    notify = onModifierChanged
                }
            }
            lock.unlock()

            notify?(held, unexpected, now)
            return false
        }

        if type == .keyDown {
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            var notifyKey: (@Sendable (UInt16) -> Void)?
            lock.lock()
            if isEnabled && isTriggerHeld && !isSuppressedByKeyChord {
                isSuppressedByKeyChord = true
                isPointerSuppressedByStateMachine = false
                suppressPointerUntilUptime = 0.0
                notifyKey = onKeyDownWhileHeld
            }
            lock.unlock()
            notifyKey?(keyCode)
            // Always allow keyDown through so Cmd+C, Cmd+V, Cmd+Tab work identically.
            return false
        }

        // Physical left click while still armed (not yet locked into a button/slider/stroke)
        // yields immediately so Cmd+Click on links/symbols/files always wins.
        if type == .leftMouseDown {
            var notifySuppress: (@Sendable (UInt16) -> Void)?
            var shouldSwallowClick = false
            lock.lock()
            if isEnabled && isTriggerHeld && !hasUnexpectedModifiers && !isSuppressedByKeyChord {
                if isPointerSuppressedByStateMachine {
                    shouldSwallowClick = true
                } else {
                    isSuppressedByKeyChord = true
                    suppressPointerUntilUptime = 0.0
                    notifySuppress = onKeyDownWhileHeld
                    shouldSwallowClick = false
                }
            }
            lock.unlock()
            notifySuppress?(0)
            return shouldSwallowClick
        }

        // Never swallow multi-finger scroll/pinch gestures (Cmd+Scroll, Cmd+Zoom).
        if type == .scrollWheel || type.rawValue == 29 || type.rawValue == 30 {
            lock.lock()
            let allowGesture = !isEnabled
                || !isTriggerHeld
                || hasUnexpectedModifiers
                || isSuppressedByKeyChord
                || activeTouchCount != 1
            lock.unlock()
            if allowGesture {
                return false
            }
        }

        lock.lock()
        let shouldSwallow = isEnabled
            && isTriggerHeld
            && !hasUnexpectedModifiers
            && !isSuppressedByKeyChord
            && (isPointerSuppressedByStateMachine || (activeTouchCount == 1 && hasNewTouchSinceTrigger && now < suppressPointerUntilUptime))
        lock.unlock()

        return shouldSwallow
    }

    private static func evaluateModifiers(
        flags: CGEventFlags,
        trigger: TrackpadModifierTrigger
    ) -> (isTriggerHeld: Bool, hasUnexpectedModifiers: Bool) {
        let relevant: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        let active = flags.intersection(relevant)

        let required: CGEventFlags = switch trigger {
        case .command: [.maskCommand]
        case .option: [.maskAlternate]
        case .control: [.maskControl]
        case .controlOption: [.maskControl, .maskAlternate]
        case .commandOption: [.maskCommand, .maskAlternate]
        }

        let isTriggerHeld = active.contains(required)
        let extras = active.subtracting(required)
        let hasUnexpectedModifiers = !extras.isEmpty
        return (isTriggerHeld, hasUnexpectedModifiers)
    }
}

private func trackpadEventTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    let swallow = TrackpadInterceptorFastState.shared.handleEvent(type: type, event: event)
    return swallow ? nil : Unmanaged.passUnretained(event)
}

/// Active `CGEventTap` that swallows pointer/click/scroll/gesture events strictly when the
/// Trackpad Pad modifier is held and a single-finger control interaction is active.
@MainActor
public final class TrackpadEventInterceptor {
    /// Magic user-data tag (`'MSTP'`) attached to synthetic CGEvents posted by `TrackpadPadActionExecutor`.
    nonisolated public static let syntheticEventMagic: Int64 = 0x4D535450

    public private(set) var isTapActive: Bool = false

    public var onModifierChanged: (@MainActor (Bool, Bool, TimeInterval) -> Void)?
    public var onKeyDownWhileHeld: (@MainActor (UInt16) -> Void)?
    public var onStatusChanged: (@MainActor () -> Void)?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    public init() {}

    public func configure(isEnabled: Bool, triggerModifier: TrackpadModifierTrigger) {
        TrackpadInterceptorFastState.shared.setConfig(isEnabled: isEnabled, triggerModifier: triggerModifier)
    }

    public func setPointerSuppressed(_ suppressed: Bool) {
        TrackpadInterceptorFastState.shared.setPointerSuppressedByStateMachine(suppressed)
    }

    public func setFastPathTouchState(activeCount: Int, hasMakeTouch: Bool) {
        TrackpadInterceptorFastState.shared.setFastPathTouchState(activeCount: activeCount, hasMakeTouch: hasMakeTouch)
    }

    @discardableResult
    public func start() -> Bool {
        if isTapActive {
            ensureTapAlive()
            return true
        }

        guard AXIsProcessTrusted() else {
            AppLogger.trackpadPad.info("Accessibility permission not granted; TrackpadEventInterceptor deferred.")
            isTapActive = false
            onStatusChanged?()
            return false
        }

        TrackpadInterceptorFastState.shared.configureHandlers(
            onModifierChanged: { [weak self] held, unexpected, uptime in
                Task { @MainActor [weak self] in
                    self?.onModifierChanged?(held, unexpected, uptime)
                }
            },
            onKeyDownWhileHeld: { [weak self] keyCode in
                Task { @MainActor [weak self] in
                    self?.onKeyDownWhileHeld?(keyCode)
                }
            }
        )

        var eventMask: CGEventMask = 0
        let standardTypes: [CGEventType] = [
            .flagsChanged,
            .keyDown,
            .mouseMoved,
            .leftMouseDown,
            .leftMouseUp,
            .leftMouseDragged,
            .rightMouseDown,
            .rightMouseUp,
            .rightMouseDragged,
            .otherMouseDown,
            .otherMouseUp,
            .otherMouseDragged,
            .scrollWheel
        ]
        for type in standardTypes {
            eventMask |= (1 << type.rawValue)
        }
        // Gesture event types (NSEventTypeGesture = 29, NSEventTypeMagnify = 30)
        eventMask |= (1 << 29)
        eventMask |= (1 << 30)

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: trackpadEventTapCallback,
            userInfo: nil
        ) else {
            AppLogger.trackpadPad.error("Failed to create CGEventTap for Trackpad Pad.")
            isTapActive = false
            onStatusChanged?()
            return false
        }

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            isTapActive = false
            onStatusChanged?()
            return false
        }

        eventTap = tap
        runLoopSource = source
        TrackpadInterceptorFastState.shared.setEventTapPort(tap)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isTapActive = true
        AppLogger.trackpadPad.info("TrackpadEventInterceptor active.")
        onStatusChanged?()
        return true
    }

    public func ensureTapAlive() {
        guard let tap = eventTap else {
            _ = start()
            return
        }
        if !CGEvent.tapIsEnabled(tap: tap) {
            CGEvent.tapEnable(tap: tap, enable: true)
            AppLogger.trackpadPad.info("TrackpadEventInterceptor watchdog re-enabled disabled tap.")
        }
    }

    public func stop() {
        TrackpadInterceptorFastState.shared.resetTransientState()
        TrackpadInterceptorFastState.shared.clearHandlers()
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        isTapActive = false
        onStatusChanged?()
    }
}
