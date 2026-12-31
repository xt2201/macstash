import Foundation
import os.log

private final class VerboseDebugState: @unchecked Sendable {
    // Guarded by NSLock so reads/writes across actors and background queues are race-free.
    private let lock = NSLock()
    private var enabled: Bool = false

    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return enabled
    }

    func set(_ value: Bool) {
        lock.lock()
        enabled = value
        lock.unlock()
    }
}

public enum AppLogger {
    private static let subsystem = "com.macstash.app"
    private static let verboseDebugState = VerboseDebugState()

    public static let lifecycle = Logger(subsystem: subsystem, category: "lifecycle")
    public static let hotcorner = Logger(subsystem: subsystem, category: "hotcorner")
    public static let brightness = Logger(subsystem: subsystem, category: "brightness")
    public static let timer = Logger(subsystem: subsystem, category: "timer")
    public static let display = Logger(subsystem: subsystem, category: "display")
    public static let settings = Logger(subsystem: subsystem, category: "settings")
    public static let audio = Logger(subsystem: subsystem, category: "audio")
    public static let updates = Logger(subsystem: subsystem, category: "updates")
    public static let screenshotShelf = Logger(subsystem: subsystem, category: "screenshotShelf")
    public static let trackpadPad = Logger(subsystem: subsystem, category: "trackpadPad")

    public static var isVerboseDebugEnabled: Bool {
        verboseDebugState.get()
    }

    public static func setVerboseDebugEnabled(_ enabled: Bool) {
        verboseDebugState.set(enabled)
    }

    public static func debugIfEnabled(_ logger: Logger, _ message: @autoclosure () -> String) {
        guard verboseDebugState.get() else { return }
        let evaluated = message()
        logger.debug("\(evaluated, privacy: .public)")
    }
}
