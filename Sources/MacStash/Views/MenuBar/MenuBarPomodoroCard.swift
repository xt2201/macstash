import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct MenuBarPomodoroCard: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        let modeColor: Color = appState.pomodoroMode == .focus ? .purple : .green

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: appState.pomodoroMode == .focus ? "brain.head.profile" : "cup.and.saucer.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(modeColor)

                Text(modeTitle(for: appState.pomodoroMode))
                    .font(.system(size: 11, weight: .semibold))

                Spacer()

                if appState.pomodoroTotalRounds > 0 {
                    Text(String(format: appState.localized("pomodoro.roundIndicator"), min(appState.pomodoroTotalRounds, appState.pomodoroCompletedRounds + 1), appState.pomodoroTotalRounds))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.primary.opacity(0.06)))
                }
            }

            HStack(alignment: .center) {
                Text(appState.formattedTimerTime)
                    .font(.system(size: 21, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(appState.isPomodoroRunning ? .primary : .secondary)

                Spacer()

                HStack(spacing: 5) {
                    Button(action: { appState.togglePomodoro() }) {
                        Image(systemName: appState.isPomodoroRunning ? "pause.fill" : "play.fill")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.primary)
                            .frame(width: 30, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(modeColor.opacity(0.22))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(modeColor.opacity(0.45), lineWidth: 0.8)
                            )
                    }
                    .buttonStyle(.plain)
                    .help(appState.isPomodoroRunning ? appState.localized("menubar.pause") : appState.localized("menubar.start"))
                    .accessibilityLabel(appState.isPomodoroRunning ? appState.localized("menubar.pause") : appState.localized("menubar.start"))

                    Button(action: { appState.skipPomodoroMode() }) {
                        Image(systemName: "forward.fill")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 26, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(appState.localized("menubar.skip"))
                    .accessibilityLabel(appState.localized("menubar.skip"))

                    Button(action: { appState.resetPomodoro() }) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 26, height: 24)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                    .help(appState.localized("menubar.reset"))
                    .accessibilityLabel(appState.localized("menubar.reset"))
                }
            }

            GeometryReader { geo in
                let totalW = geo.size.width
                let fillW = max(0, min(totalW, totalW * CGFloat(appState.pomodoroProgress)))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.09))
                        .frame(height: 4)

                    if fillW > 2 {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: appState.pomodoroMode == .focus
                                        ? [Color.purple, Color(red: 0.8, green: 0.4, blue: 1.0)]
                                        : [Color.green, Color(red: 0.4, green: 0.9, blue: 0.6)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: fillW, height: 4)
                    }
                }
            }
            .frame(height: 4)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .fill(modeColor.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DSRadius.md, style: .continuous)
                .strokeBorder(modeColor.opacity(0.20), lineWidth: 0.8)
        )
    }

    private func modeTitle(for mode: PomodoroMode) -> String {
        switch mode {
        case .focus: return appState.localized("pomodoro.modeFocus")
        case .shortBreak: return appState.localized("pomodoro.modeShortBreak")
        case .longBreak: return appState.localized("pomodoro.modeLongBreak")
        }
    }
}
