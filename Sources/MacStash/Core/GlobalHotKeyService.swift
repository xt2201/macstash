import Foundation
import Carbon.HIToolbox
import MacStashCore

/// Zero-permission system-wide hotkey registrar backed by Carbon `RegisterEventHotKey`.
/// Unlike `NSEvent.addGlobalMonitorForEvents`, registered hotkeys:
/// 1. Require ZERO Accessibility or Input Monitoring permissions.
/// 2. Consume the keystroke so combos like `Option+S` never type `ß` into the active app.
/// 3. Work reliably inside full-screen apps and secure input contexts.
@MainActor
public final class GlobalHotKeyService {
    public static let shared = GlobalHotKeyService()

    public struct Binding {
        public let key: String
        public let numericID: UInt32
        public let shortcut: String
        public let handler: @MainActor () -> Void

        public init(key: String, numericID: UInt32, shortcut: String, handler: @escaping @MainActor () -> Void) {
            self.key = key
            self.numericID = numericID
            self.shortcut = shortcut
            self.handler = handler
        }
    }

    private static let signature: OSType = 0x4D535448 // 'MSTH'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: @MainActor () -> Void] = [:]
    private var registeredKeys: Set<String> = []
    public private(set) var failedRegistrations: [String: OSStatus] = [:]
    public private(set) var activeChords: [String: String] = [:]

    private init() {
        installEventHandlerIfNeeded()
    }

    public func isRegistered(key: String) -> Bool {
        registeredKeys.contains(key)
    }

    /// Replaces the current registered Carbon hotkey set atomically.
    public func register(bindings: [Binding]) {
        installEventHandlerIfNeeded()
        unregisterAll()

        for binding in bindings {
            let trimmed = binding.shortcut.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !ShortcutChord.isModifierOnly(trimmed),
                  let chord = ShortcutChord.parse(trimmed) else {
                continue
            }

            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: binding.numericID)
            let status = RegisterEventHotKey(
                chord.keyCode,
                chord.carbonModifiers,
                hotKeyID,
                GetEventDispatcherTarget(),
                0,
                &hotKeyRef
            )

            if status == noErr, let ref = hotKeyRef {
                hotKeyRefs[binding.numericID] = ref
                handlers[binding.numericID] = binding.handler
                registeredKeys.insert(binding.key)
                activeChords[binding.key] = chord.canonicalString
                AppLogger.hotcorner.info("Registered Carbon hotkey '\(binding.key, privacy: .public)' -> \(chord.canonicalString, privacy: .public)")
            } else {
                failedRegistrations[binding.key] = status
                AppLogger.hotcorner.warning("Failed to register Carbon hotkey '\(binding.key, privacy: .public)' (\(chord.canonicalString, privacy: .public)) OSStatus=\(status)")
            }
        }
    }

    public func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        handlers.removeAll()
        registeredKeys.removeAll()
        failedRegistrations.removeAll()
        activeChords.removeAll()
    }

    fileprivate func dispatch(hotKeyID: UInt32) {
        guard let callback = handlers[hotKeyID] else { return }
        callback()
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let status = InstallEventHandler(
            GetEventDispatcherTarget(),
            globalHotKeyEventHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )

        if status != noErr {
            AppLogger.hotcorner.error("InstallEventHandler failed with OSStatus=\(status)")
        }
    }
}

private func globalHotKeyEventHandler(
    nextHandler: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event = event else { return OSStatus(eventNotHandledErr) }
    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr, hotKeyID.signature == 0x4D535448 else {
        return OSStatus(eventNotHandledErr)
    }

    let id = hotKeyID.id
    Task { @MainActor in
        GlobalHotKeyService.shared.dispatch(hotKeyID: id)
    }
    return noErr
}
