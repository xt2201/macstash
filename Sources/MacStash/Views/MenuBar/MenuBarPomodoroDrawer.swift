import SwiftUI
import MacStashCore
import MacStashDesignSystem

/// Compact inline Pomodoro Focus drawer rendered inside `MenuBarModulesGrid`.
public struct MenuBarPomodoroDrawer: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    private var modeTint: Color {
        appState.pomodoroMode == .focus ? .red : .green
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "timer")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(modeTint)

                Text(appState.formattedTimerTime)
                    .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.primary)

                Spacer()

                HStack(spacing: 3) {
                    let total = max(1, appState.pomodoroTotalRounds)
                    let activeCount = appState.pomodoroCompletedRounds % total
                    ForEach(0..<total, id: \.self) { idx in
                        Circle()
                            .fill(idx < activeCount ? modeTint : Color.primary.opacity(0.16))
                            .frame(width: 5.5, height: 5.5)
                    }
                }

                Text("\(appState.pomodoroCompletedRounds)/\(max(1, appState.pomodoroTotalRounds))")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            Picker("", selection: Binding(
                get: { appState.pomodoroMode },
                set: { appState.setPomodoroMode($0) }
            )) {
                Text(appState.localized("pomodoro.modeFocus")).tag(PomodoroMode.focus)
                Text(appState.localized("pomodoro.modeShortBreak")).tag(PomodoroMode.shortBreak)
                Text(appState.localized("pomodoro.modeLongBreak")).tag(PomodoroMode.longBreak)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)
            .disabled(appState.isPomodoroRunning)

            HStack(spacing: 6) {
                Button {
                    appState.togglePomodoro()
                } label: {
                    Label(
                        appState.localized(appState.isPomodoroRunning ? "pomodoro.btnPause" : "pomodoro.btnStart"),
                        systemImage: appState.isPomodoroRunning ? "pause.fill" : "play.fill"
                    )
                    .font(.system(size: 10.5, weight: .semibold))
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(modeTint)
                .controlSize(.small)

                Button {
                    appState.skipPomodoroMode()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 20)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(appState.localized("pomodoro.btnSkip"))
                .accessibilityLabel(appState.localized("pomodoro.btnSkip"))

                Button {
                    appState.resetPomodoro()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 24, height: 20)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .help(appState.localized("pomodoro.btnReset"))
                .accessibilityLabel(appState.localized("pomodoro.btnReset"))
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [modeTint.opacity(colorScheme == .dark ? 0.12 : 0.09), modeTint.opacity(0.03)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(modeTint.opacity(0.24), lineWidth: 0.75)
        )
    }
}
