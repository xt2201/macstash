import AppKit
import Foundation

/// Pure domain parser for `pmset -g` output to inspect hardware `SleepDisabled` truth.
public enum PmsetOutputParser {
    /// Parses `SleepDisabled` boolean state (`1` -> `true`, `0` -> `false`) from `pmset -g` stdout.
    public static func isSleepDisabled(fromPmsetOutput output: String) -> Bool {
        for rawLine in output.components(separatedBy: .newlines) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasPrefix("sleepdisabled") {
                let parts = trimmed.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
                if let last = parts.last, let val = Int(last) {
                    return val != 0
                }
            }
        }
        return false
    }
}

/// Manages true macOS closed-lid (clamshell) sleep prevention using `pmset -a disablesleep 1/0`.
/// Requires macOS Administrator authorization when enabling/disabling unless passwordless `sudo -n`
/// for `/usr/bin/pmset` is already configured by the user.
public final class ClosedLidSleepService: @unchecked Sendable {
    public static let shared = ClosedLidSleepService()

    private static let managedFlagKey = "macstash_managedClosedLidSleepDisabled"

    private init() {}

    /// Reads the live macOS `SleepDisabled` state via `/usr/bin/pmset -g` off the calling thread.
    public func queryIsSleepDisabled() async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
                proc.arguments = ["-g"]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = FileHandle.nullDevice

                do {
                    try proc.run()
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    let text = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(returning: PmsetOutputParser.isSleepDisabled(fromPmsetOutput: text))
                } catch {
                    AppLogger.lifecycle.debug("Failed to query pmset -g: \(error.localizedDescription)")
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Synchronous read used only during clean termination teardown if needed.
    public func isManagedDisabledFlagSet() -> Bool {
        UserDefaults.standard.bool(forKey: Self.managedFlagKey)
    }

    /// Sets `pmset -a disablesleep <1|0>` off the main thread.
    /// Attempts `sudo -n /usr/bin/pmset` first (in case the user configured passwordless pmset),
    /// and otherwise presents the native macOS Administrator authorization dialog via AppleScript.
    public func setSleepDisabled(_ disabled: Bool) async -> Bool {
        let flag = disabled ? "1" : "0"

        // 1. Check if passwordless sudo for /usr/bin/pmset is configured by user
        let nonInteractiveSucceeded: Bool = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
                proc.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", flag]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                    proc.waitUntilExit()
                    continuation.resume(returning: proc.terminationStatus == 0)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }

        if nonInteractiveSucceeded {
            UserDefaults.standard.set(disabled, forKey: Self.managedFlagKey)
            AppLogger.lifecycle.info("Closed-lid pmset disablesleep=\(flag) applied via non-interactive sudo")
            return true
        }

        // 2. Request macOS native Administrator authorization (Touch ID / password)
        let adminSucceeded: Bool = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let source = "do shell script \"/usr/bin/pmset -a disablesleep \(flag)\" with administrator privileges"
                var errorDict: NSDictionary?
                if let script = NSAppleScript(source: source) {
                    _ = script.executeAndReturnError(&errorDict)
                    if let errorDict {
                        AppLogger.lifecycle.warning("Admin authorization for pmset disablesleep=\(flag) declined or failed: \(errorDict)")
                        continuation.resume(returning: false)
                    } else {
                        continuation.resume(returning: true)
                    }
                } else {
                    continuation.resume(returning: false)
                }
            }
        }

        if adminSucceeded {
            UserDefaults.standard.set(disabled, forKey: Self.managedFlagKey)
            AppLogger.lifecycle.info("Closed-lid pmset disablesleep=\(flag) applied via macOS Administrator prompt")
        }
        return adminSucceeded
    }

    /// Synchronous best-effort restore on app termination if passwordless sudo is available;
    /// otherwise preserves flag so launch recovery can prompt to re-enable normal sleep cleanly.
    public func restoreSleepSynchronouslyIfAuthorized() {
        guard isManagedDisabledFlagSet() else { return }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        proc.arguments = ["-n", "/usr/bin/pmset", "-a", "disablesleep", "0"]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            if proc.terminationStatus == 0 {
                UserDefaults.standard.set(false, forKey: Self.managedFlagKey)
            }
        } catch {
            AppLogger.lifecycle.debug("Synchronous pmset restore skipped: \(error.localizedDescription)")
        }
    }
}
