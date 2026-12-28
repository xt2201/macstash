import SwiftUI
import UserNotifications
import MacStashCore
import SideDockCore

public struct PomodoroConfig: Codable, Equatable, Sendable {
    public var focusMinutes: Int
    public var shortBreakMinutes: Int

    public init(focusMinutes: Int = 25, shortBreakMinutes: Int = 5) {
        self.focusMinutes = max(1, focusMinutes)
        self.shortBreakMinutes = max(1, shortBreakMinutes)
    }
}

public struct PomodoroWidgetView: View {
    public let config: PomodoroConfig
    public let size: WidgetSize
    @ObservedObject private var sharedBridge = PomodoroSharedBridge.shared
    @State private var remainingSeconds: Int = 25 * 60
    @State private var isRunning: Bool = false
    @State private var isBreak: Bool = false
    @State private var targetEndDate: Date? = nil
    @State private var timer: Timer?

    public init(config: PomodoroConfig = PomodoroConfig(), size: WidgetSize = .small) {
        self.config = config
        self.size = size
        _remainingSeconds = State(initialValue: config.focusMinutes * 60)
    }

    private var effectiveIsRunning: Bool {
        sharedBridge.isBridged ? sharedBridge.isRunning : isRunning
    }

    private var effectiveIsBreak: Bool {
        sharedBridge.isBridged ? (sharedBridge.mode != .focus) : isBreak
    }

    private var formattedTime: String {
        if sharedBridge.isBridged {
            return sharedBridge.formattedTime
        }
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private var modeLabel: String {
        if sharedBridge.isBridged {
            switch sharedBridge.mode {
            case .focus: return LocalizationService.shared.localized("pomodoro.modeFocus")
            case .shortBreak: return LocalizationService.shared.localized("pomodoro.modeShortBreak")
            case .longBreak: return LocalizationService.shared.localized("pomodoro.modeLongBreak")
            }
        }
        return effectiveIsBreak
            ? LocalizationService.shared.localized("pomodoro.modeShortBreak")
            : LocalizationService.shared.localized("pomodoro.modeFocus")
    }

    public var body: some View {
        HStack(spacing: 6) {
            Button {
                if sharedBridge.isBridged {
                    sharedBridge.toggle()
                } else {
                    toggleTimer()
                }
            } label: {
                Image(systemName: effectiveIsRunning ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(effectiveIsBreak ? .green : .red)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 1) {
                Text(formattedTime)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()

                if size != .small {
                    Text(modeLabel)
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            if size != .small {
                Button {
                    if sharedBridge.isBridged {
                        sharedBridge.reset()
                    } else {
                        resetTimer()
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .onAppear {
            if !sharedBridge.isBridged && isRunning {
                startTimer(preserveTarget: true)
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }

    private func toggleTimer() {
        if isRunning {
            pauseTimer()
        } else {
            startTimer()
        }
    }

    private func startTimer(preserveTarget: Bool = false) {
        isRunning = true
        if !preserveTarget || targetEndDate == nil {
            targetEndDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            Task { @MainActor in
                guard let end = self.targetEndDate else { return }
                let rem = Int(ceil(end.timeIntervalSinceNow))
                if rem > 0 {
                    self.remainingSeconds = rem
                } else {
                    self.handleComplete()
                }
            }
        }
    }

    private func pauseTimer() {
        isRunning = false
        targetEndDate = nil
        timer?.invalidate()
        timer = nil
    }

    private func resetTimer() {
        pauseTimer()
        isBreak = false
        remainingSeconds = config.focusMinutes * 60
    }

    private func handleComplete() {
        pauseTimer()
        isBreak.toggle()
        remainingSeconds = (isBreak ? config.shortBreakMinutes : config.focusMinutes) * 60
        sendNotification(
            title: isBreak ? "Focus Sprint Complete!" : "Break Finished!",
            body: isBreak ? "Take a short break and stretch." : "Ready for your next focus session?"
        )
    }

    private func sendNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
