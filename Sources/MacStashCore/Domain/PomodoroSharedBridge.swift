import Foundation
import Combine

/// Shared observable bridge allowing SideDock widgets and MacStash surfaces to read and
/// control the single authoritative `PomodoroEngine` owned by `AppState`.
@MainActor
public final class PomodoroSharedBridge: ObservableObject {
    public static let shared = PomodoroSharedBridge()

    @Published public private(set) var remainingSeconds: TimeInterval = TimeInterval(Defaults.Pomodoro.defaultFocusDurationSeconds)
    @Published public private(set) var progress: Double = 1.0
    @Published public private(set) var isRunning: Bool = false
    @Published public private(set) var isPaused: Bool = false
    @Published public private(set) var mode: PomodoroMode = .focus
    @Published public private(set) var completedRounds: Int = 0
    @Published public private(set) var totalRounds: Int = Defaults.Pomodoro.defaultRoundsBeforeLongBreak
    @Published public private(set) var formattedTime: String = "25:00"

    public var onToggle: (@MainActor () -> Void)?
    public var onReset: (@MainActor () -> Void)?
    public var onSkip: (@MainActor () -> Void)?
    public var onSetMode: (@MainActor (PomodoroMode) -> Void)?

    public var isBridged: Bool {
        onToggle != nil
    }

    private init() {}

    public func update(from engine: PomodoroEngine) {
        let remaining = engine.remainingSeconds
        remainingSeconds = remaining
        progress = engine.progress
        isRunning = engine.state.isRunning
        isPaused = engine.state.isPaused
        mode = engine.mode
        completedRounds = engine.completedRounds
        totalRounds = engine.roundsBeforeLongBreak
        formattedTime = Self.formatTime(remaining)
    }

    public func toggle() {
        onToggle?()
    }

    public func reset() {
        onReset?()
    }

    public func skip() {
        onSkip?()
    }

    public func setMode(_ mode: PomodoroMode) {
        onSetMode?(mode)
    }

    public func clearCallbacks() {
        onToggle = nil
        onReset = nil
        onSkip = nil
        onSetMode = nil
    }

    public static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(round(seconds)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
