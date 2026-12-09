import os.log
//
//  SystemDockVisibilityService.swift
//  MacStash
//
//  Hides the macOS Dock by writing to com.apple.dock preferences
//  (autohide on, large delay, instant animation, no bouncing, no launch
//  animation). The user's previous values are snapshotted before the first
//  overwrite so they can be restored when the preference is turned off or
//  when MacStash quits.
//

import AppKit
import Darwin
import Foundation

private let sideDockEngineLogger = Logger(subsystem: "com.macstash.app", category: "sidedock")

final class SystemDockVisibilityService {
    static let shared = SystemDockVisibilityService()

    private static let dockDomain = "com.apple.dock" as CFString
    private static let snapshotKey = "com.macstash.sidedock.systemDockVisibilitySnapshot"
    private static let snapshotNullMarker = "__macstash_null__"
    private static let stateFilename = "SystemDockVisibilityState.plist"
    private static let fallbackBundleIdentifier = "com.macstash.app"
    private static let watchdogAppName = "MacStashDockWatchdog.app"

    private static let managedKeys: [String] = [
        "orientation",
        "autohide",
        "autohide-delay",
        "autohide-time-modifier",
        "no-bouncing",
        "launchanim"
    ]

    private static let hiddenValues: [String: CFPropertyList] = [
        "autohide": true as CFBoolean,
        "autohide-delay": 1000.0 as CFNumber,
        "autohide-time-modifier": 0.0 as CFNumber,
        "no-bouncing": true as CFBoolean,
        "launchanim": false as CFBoolean
    ]

    private let defaults = UserDefaults.standard
    private let sessionID = UUID().uuidString.lowercased()
    private var isWatchdogLaunchPendingOrRunning = false
    private(set) var isWritingDockPreferences = false

    private init() {}

    private struct VisibilityState {
        let active: Bool
        let ownerPID: pid_t
        let sessionID: String
        let snapshot: [String: Any]?
    }

    var hasSnapshot: Bool {
        defaults.dictionary(forKey: Self.snapshotKey) != nil
    }

    /// Returns the user's real snapshotted `com.apple.dock` preferences before MacStash hid
    /// the system Dock, filtering out sentinel markers so sync never imports `1000.0` delay.
    func userDockSnapshotForSync() -> [String: Any]? {
        guard let raw = defaults.dictionary(forKey: Self.snapshotKey) ?? readVisibilityState()?.snapshot else {
            return nil
        }
        let clean = Self.sanitizedSnapshot(raw)
        var filtered: [String: Any] = [:]
        for (key, value) in clean {
            if let str = value as? String, str == Self.snapshotNullMarker {
                continue
            }
            filtered[key] = value
        }
        return filtered.isEmpty ? nil : filtered
    }

    func recoverStaleSnapshotIfNeeded() {
        let state = readVisibilityState()
        let hasStaleActiveState = state?.active == true && !isProcessRunning(state?.ownerPID ?? 0)
        let hasLegacySnapshot = state?.active != true && hasSnapshot

        guard hasStaleActiveState || hasLegacySnapshot else {
            return
        }

        let snapshot = defaults.dictionary(forKey: Self.snapshotKey) ?? state?.snapshot
        restore(using: snapshot)
    }

    func hide() {
        let rawSnapshot = defaults.dictionary(forKey: Self.snapshotKey)
            ?? readVisibilityState()?.snapshot
            ?? captureSnapshot()
        let snapshot = Self.sanitizedSnapshot(rawSnapshot)
        defaults.set(snapshot, forKey: Self.snapshotKey)
        defaults.synchronize()
        writeActiveState(snapshot: snapshot)
        startWatchdogIfNeeded()
        isWritingDockPreferences = true
        defer {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.isWritingDockPreferences = false
            }
        }
        applyHiddenValues()
        restartDock()
    }

    func setOrientation(_ orientation: DockSettingsService.Orientation) {
        CFPreferencesSetAppValue("orientation" as CFString, orientation.rawValue as CFString, Self.dockDomain)
        CFPreferencesAppSynchronize(Self.dockDomain)
        restartDock()
    }

    func restore() {
        let snapshot = defaults.dictionary(forKey: Self.snapshotKey) ?? readVisibilityState()?.snapshot
        restore(using: snapshot)
    }

    private func restore(using snapshot: [String: Any]?) {
        if let snapshot {
            let clean = Self.sanitizedSnapshot(snapshot)
            applySnapshot(clean)
            defaults.removeObject(forKey: Self.snapshotKey)
            defaults.synchronize()
            restartDock()
            clearActiveState()
            return
        }

        clearActiveState()

        // Fallback: even if snapshot was lost, if com.apple.dock still holds
        // MacStash's sentinel autohide-delay (>= 100s), restore macOS defaults.
        if let delay = CFPreferencesCopyAppValue("autohide-delay" as CFString, Self.dockDomain) as? NSNumber,
           delay.doubleValue >= 100.0 {
            applySnapshot(Self.defaultRestoreSnapshot())
            restartDock()
        }
    }

    /// Ensures a captured snapshot never preserves MacStash's own hidden sentinel
    /// values (autohide-delay >= 100s) as the "original" user state.
    static func sanitizedSnapshot(_ snapshot: [String: Any]) -> [String: Any] {
        let delay = (snapshot["autohide-delay"] as? NSNumber)?.doubleValue ?? 0
        guard delay >= 100.0 else {
            return snapshot
        }
        var clean = snapshot
        clean["autohide"] = false
        clean["autohide-delay"] = snapshotNullMarker
        clean["autohide-time-modifier"] = snapshotNullMarker
        clean["no-bouncing"] = snapshotNullMarker
        clean["launchanim"] = snapshotNullMarker
        return clean
    }

    private static func defaultRestoreSnapshot() -> [String: Any] {
        [
            "autohide": false,
            "autohide-delay": snapshotNullMarker,
            "autohide-time-modifier": snapshotNullMarker,
            "no-bouncing": snapshotNullMarker,
            "launchanim": snapshotNullMarker
        ]
    }

    @discardableResult
    private func captureSnapshot() -> [String: Any] {
        var snapshot: [String: Any] = [:]
        for key in Self.managedKeys {
            if let value = CFPreferencesCopyAppValue(key as CFString, Self.dockDomain) {
                snapshot[key] = value
            } else {
                snapshot[key] = Self.snapshotNullMarker
            }
        }
        defaults.set(snapshot, forKey: Self.snapshotKey)
        defaults.synchronize()
        return snapshot
    }

    private func applyHiddenValues() {
        for (key, value) in Self.hiddenValues {
            CFPreferencesSetAppValue(key as CFString, value, Self.dockDomain)
        }
        CFPreferencesAppSynchronize(Self.dockDomain)
    }

    private func applySnapshot(_ snapshot: [String: Any]) {
        for key in Self.managedKeys {
            let stored = snapshot[key]
            if let marker = stored as? String, marker == Self.snapshotNullMarker {
                CFPreferencesSetAppValue(key as CFString, nil, Self.dockDomain)
            } else if let stored = stored as CFPropertyList? {
                CFPreferencesSetAppValue(key as CFString, stored, Self.dockDomain)
            } else {
                CFPreferencesSetAppValue(key as CFString, nil, Self.dockDomain)
            }
        }
        CFPreferencesAppSynchronize(Self.dockDomain)
        CFPreferencesSynchronize(Self.dockDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    private func restartDock() {
        let docks = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock")
        if docks.isEmpty {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            proc.arguments = ["Dock"]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
            } catch {
                sideDockEngineLogger.debug("Failed to restart Dock via killall: \(error.localizedDescription)")
            }
        } else {
            docks.forEach { $0.forceTerminate() }
        }
    }

    private var stateFileURL: URL? {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("MacStash", isDirectory: true)
            .appendingPathComponent(Self.stateFilename)
    }

    private func writeActiveState(snapshot: [String: Any]) {
        guard let stateFileURL else {
            sideDockEngineLogger.debug("SideDockEngine event")
            return
        }

        do {
            try FileManager.default.createDirectory(
                at: stateFileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true,
                attributes: nil
            )

            let state: [String: Any] = [
                "active": true,
                "ownerPID": Int(ProcessInfo.processInfo.processIdentifier),
                "sessionID": sessionID,
                "snapshot": serializedSnapshot(snapshot)
            ]
            let data = try PropertyListSerialization.data(
                fromPropertyList: state,
                format: .xml,
                options: 0
            )
            try data.write(to: stateFileURL, options: .atomic)
        } catch {
            sideDockEngineLogger.debug("SideDockEngine event")
        }
    }

    private func clearActiveState() {
        guard let stateFileURL, FileManager.default.fileExists(atPath: stateFileURL.path) else {
            return
        }

        do {
            try FileManager.default.removeItem(at: stateFileURL)
            isWatchdogLaunchPendingOrRunning = false
        } catch {
            sideDockEngineLogger.debug("SideDockEngine event")
        }
    }

    private func readVisibilityState() -> VisibilityState? {
        guard let stateFileURL,
              let data = try? Data(contentsOf: stateFileURL),
              let plist = try? PropertyListSerialization.propertyList(
                from: data,
                options: [],
                format: nil
              ) as? [String: Any] else {
            return nil
        }

        let snapshot = (plist["snapshot"] as? [String: Any]).map(deserializedSnapshot)
        return VisibilityState(
            active: boolValue(plist["active"]) ?? false,
            ownerPID: pid_t(intValue(plist["ownerPID"]) ?? 0),
            sessionID: plist["sessionID"] as? String ?? "",
            snapshot: snapshot
        )
    }

    private func startWatchdogIfNeeded() {
        guard !isWatchdogLaunchPendingOrRunning else {
            return
        }

        guard let stateFileURL else {
            sideDockEngineLogger.debug("SideDockEngine event")
            return
        }

        let helperURL = Bundle.main.bundleURL
            .appendingPathComponent("Contents", isDirectory: true)
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("LoginItems", isDirectory: true)
            .appendingPathComponent(Self.watchdogAppName, isDirectory: true)
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            sideDockEngineLogger.debug("SideDockEngine event")
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.arguments = [
            stateFileURL.path,
            String(ProcessInfo.processInfo.processIdentifier),
            sessionID,
            Bundle.main.bundleIdentifier ?? Self.fallbackBundleIdentifier
        ]

        isWatchdogLaunchPendingOrRunning = true
        NSWorkspace.shared.openApplication(at: helperURL, configuration: configuration) { [weak self] _, error in
            if let error {
                sideDockEngineLogger.debug("SideDockEngine event")
                DispatchQueue.main.async {
                    self?.isWatchdogLaunchPendingOrRunning = false
                }
            }
        }
    }

    private func serializedSnapshot(_ snapshot: [String: Any]) -> [String: Any] {
        var serialized: [String: Any] = [:]
        for key in Self.managedKeys {
            serialized[key] = serializedSnapshotEntry(snapshot[key])
        }
        return serialized
    }

    private func serializedSnapshotEntry(_ stored: Any?) -> [String: Any] {
        if let marker = stored as? String, marker == Self.snapshotNullMarker {
            return ["type": "null"]
        }

        if let stored = stored as? Bool {
            return ["type": "bool", "value": stored]
        }

        if let stored = stored as? NSNumber {
            if CFGetTypeID(stored) == CFBooleanGetTypeID() {
                return ["type": "bool", "value": stored.boolValue]
            }

            return ["type": "number", "value": stored.doubleValue]
        }

        if let stored = stored as? String {
            return ["type": "string", "value": stored]
        }

        return ["type": "null"]
    }

    private func deserializedSnapshot(_ serialized: [String: Any]) -> [String: Any] {
        var snapshot: [String: Any] = [:]
        for key in Self.managedKeys {
            guard let entry = serialized[key] as? [String: Any],
                  let type = entry["type"] as? String else {
                snapshot[key] = Self.snapshotNullMarker
                continue
            }

            switch type {
            case "bool":
                snapshot[key] = boolValue(entry["value"]) ?? false
            case "number":
                snapshot[key] = doubleValue(entry["value"]) ?? 0
            case "string":
                snapshot[key] = entry["value"] as? String ?? ""
            default:
                snapshot[key] = Self.snapshotNullMarker
            }
        }
        return snapshot
    }

    private func isProcessRunning(_ pid: pid_t) -> Bool {
        guard pid > 0 else {
            return false
        }

        return kill(pid, 0) == 0 || errno == EPERM
    }

    private func boolValue(_ value: Any?) -> Bool? {
        if let value = value as? Bool {
            return value
        }

        if let value = value as? NSNumber {
            return value.boolValue
        }

        if let value = value as? String {
            switch value.lowercased() {
            case "true", "yes", "1":
                return true
            case "false", "no", "0":
                return false
            default:
                return nil
            }
        }

        return nil
    }

    private func intValue(_ value: Any?) -> Int? {
        if let value = value as? Int {
            return value
        }

        if let value = value as? NSNumber {
            return value.intValue
        }

        if let value = value as? String {
            return Int(value)
        }

        return nil
    }

    private func doubleValue(_ value: Any?) -> Double? {
        if let value = value as? Double {
            return value
        }

        if let value = value as? NSNumber {
            return value.doubleValue
        }

        if let value = value as? String {
            return Double(value)
        }

        return nil
    }
}
