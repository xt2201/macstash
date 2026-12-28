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

/// Pure domain helper for generating and validating the tightly-scoped sudoers rule
/// used for passwordless `pmset -a disablesleep 0/1` (Vorssaint-style one-time grant).
public enum PmsetSudoersPolicy {
    public static let sudoersPath = "/etc/sudoers.d/macstash-pmset"

    /// Validates that a macOS username contains only safe POSIX identifier characters.
    public static func sanitizeUsername(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 64, !trimmed.hasPrefix("-") else {
            return nil
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard trimmed.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return trimmed
    }

    /// Generates a minimal sudoers entry permitting only `disablesleep 0` and `disablesleep 1`.
    public static func sudoersRule(forUsername rawUsername: String) -> String? {
        guard let username = sanitizeUsername(rawUsername) else { return nil }
        return """
        # Managed by MacStash: passwordless closed-lid sleep toggle (pmset disablesleep only)
        \(username) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1

        """
    }
}

/// Manages true macOS closed-lid (clamshell) sleep prevention using `pmset -a disablesleep 1/0`.
/// Supports a Vorssaint-style one-time sudoers helper (`/etc/sudoers.d/macstash-pmset`) so toggling
/// closed-lid sleep works without prompting for the administrator password on every toggle.
public final class ClosedLidSleepService: @unchecked Sendable {
    public static let shared = ClosedLidSleepService()

    private static let managedFlagKey = "macstash_managedClosedLidSleepDisabled"

    private init() {}

    /// Checks without modifying system state whether passwordless `sudo -n` is allowed
    /// for both `/usr/bin/pmset -a disablesleep 0` and `1`.
    public func hasPasswordlessPrivilege() async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let canEnable = Self.checkSudoListAllowed(flag: "1")
                let canDisable = Self.checkSudoListAllowed(flag: "0")
                continuation.resume(returning: canEnable && canDisable)
            }
        }
    }

    private static func checkSudoListAllowed(flag: String) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        proc.arguments = ["-n", "-l", "/usr/bin/pmset", "-a", "disablesleep", flag]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            AppLogger.lifecycle.debug("Failed to probe sudo -n -l for pmset disablesleep \(flag): \(error.localizedDescription)")
            return false
        }
    }

    /// Installs the tightly-scoped sudoers rule atomically using `visudo -cf` validation
    /// via a single macOS Administrator prompt.
    public func installPasswordlessHelper(username: String = NSUserName()) async -> Bool {
        guard let rule = PmsetSudoersPolicy.sudoersRule(forUsername: username) else {
            AppLogger.lifecycle.warning("Refusing to install sudoers rule for invalid username")
            return false
        }
        let encoded = Data(rule.utf8).base64EncodedString()
        let dest = PmsetSudoersPolicy.sudoersPath
        let cmd = "TMP=$(/usr/bin/mktemp /tmp/macstash-pmset.XXXXXX) && printf %s \(encoded) | /usr/bin/base64 -d > \"$TMP\" && /usr/sbin/chown root:wheel \"$TMP\" && /bin/chmod 0440 \"$TMP\" && /usr/sbin/visudo -cf \"$TMP\" && /bin/mv -f \"$TMP\" \(dest) || { /bin/rm -f \"$TMP\"; exit 1; }"

        let ok = await runAdminShellScript(cmd, description: "install sudoers helper")
        if ok {
            AppLogger.lifecycle.info("Installed passwordless pmset sudoers helper at \(dest)")
        }
        return ok
    }

    /// Removes the MacStash-managed sudoers rule via a macOS Administrator prompt.
    public func removePasswordlessHelper() async -> Bool {
        let dest = PmsetSudoersPolicy.sudoersPath
        let ok = await runAdminShellScript("/bin/rm -f \(dest)", description: "remove sudoers helper")
        if ok {
            AppLogger.lifecycle.info("Removed passwordless pmset sudoers helper at \(dest)")
        }
        return ok
    }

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
    /// Attempts `sudo -n /usr/bin/pmset` first (zero password prompt when helper is installed).
    /// Only presents the macOS Administrator dialog when `allowInteractivePrompt` is `true`.
    public func setSleepDisabled(_ disabled: Bool, allowInteractivePrompt: Bool = true) async -> Bool {
        let flag = disabled ? "1" : "0"

        // 1. Try passwordless sudo for /usr/bin/pmset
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
                    AppLogger.lifecycle.debug("Non-interactive sudo pmset failed to launch: \(error.localizedDescription)")
                    continuation.resume(returning: false)
                }
            }
        }

        if nonInteractiveSucceeded {
            UserDefaults.standard.set(disabled, forKey: Self.managedFlagKey)
            AppLogger.lifecycle.info("Closed-lid pmset disablesleep=\(flag) applied via non-interactive sudo")
            return true
        }

        guard allowInteractivePrompt else {
            AppLogger.lifecycle.debug("Skipped interactive admin prompt for pmset disablesleep=\(flag)")
            return false
        }

        // 2. Request macOS native Administrator authorization (fallback when helper not installed)
        let adminSucceeded = await runAdminShellScript(
            "/usr/bin/pmset -a disablesleep \(flag)",
            description: "pmset disablesleep=\(flag)"
        )

        if adminSucceeded {
            UserDefaults.standard.set(disabled, forKey: Self.managedFlagKey)
            AppLogger.lifecycle.info("Closed-lid pmset disablesleep=\(flag) applied via macOS Administrator prompt")
        }
        return adminSucceeded
    }

    private func runAdminShellScript(_ shellCommand: String, description: String) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let escaped = shellCommand
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "\"", with: "\\\"")
                let source = "do shell script \"\(escaped)\" with administrator privileges"
                var errorDict: NSDictionary?
                if let script = NSAppleScript(source: source) {
                    _ = script.executeAndReturnError(&errorDict)
                    if let errorDict {
                        AppLogger.lifecycle.warning("Admin authorization for \(description) declined or failed: \(errorDict)")
                        continuation.resume(returning: false)
                    } else {
                        continuation.resume(returning: true)
                    }
                } else {
                    AppLogger.lifecycle.warning("Failed to compile AppleScript for \(description)")
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Synchronous best-effort restore on app termination if passwordless sudo is available;
    /// otherwise preserves flag so the UI can offer one-click restore on next launch.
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
