import Foundation
import AppKit
import MacStashCore

extension AppState {
    public func applyPomodoroSettings() {
        pomodoroEngine.configure(
            focusDurationSeconds: TimeInterval(settings.pomodoroFocusDurationMinutes * 60),
            shortBreakDurationSeconds: TimeInterval(settings.pomodoroShortBreakMinutes * 60),
            longBreakDurationSeconds: TimeInterval(settings.pomodoroLongBreakMinutes * 60),
            roundsBeforeLongBreak: settings.pomodoroRoundsBeforeLongBreak,
            autoStartBreaks: settings.pomodoroAutoStartBreaks
        )
        self.pomodoroTotalRounds = settings.pomodoroRoundsBeforeLongBreak
        if case .idle = pomodoroEngine.state {
            syncPomodoroProperties()
        }
    }

    public func syncPomodoroProperties() {
        pomodoroRemainingSeconds = pomodoroEngine.remainingSeconds
        pomodoroProgress = pomodoroEngine.progress
        isPomodoroRunning = pomodoroEngine.state.isRunning
        isPomodoroPaused = pomodoroEngine.state.isPaused
        pomodoroMode = pomodoroEngine.mode
        pomodoroCompletedRounds = pomodoroEngine.completedRounds
        pomodoroTotalRounds = pomodoroEngine.roundsBeforeLongBreak
        PomodoroSharedBridge.shared.update(from: pomodoroEngine)
        updatePomodoroTimerState()
    }

    public func savePomodoroSnapshot() {
        let snap = pomodoroEngine.createSnapshot()
        if let encoded = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(encoded, forKey: "stash_pomodoroSnapshot")
        }
    }

    public func restorePomodoroSnapshot() {
        if let data = UserDefaults.standard.data(forKey: "stash_pomodoroSnapshot"),
           let snapshot = try? JSONDecoder().decode(PomodoroSnapshot.self, from: data) {
            _ = pomodoroEngine.restore(from: snapshot)
        }
    }

    public func togglePomodoro() {
        if pomodoroEngine.state.isRunning {
            pomodoroEngine.pause()
        } else {
            pomodoroEngine.resume()
        }
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func resetPomodoro(toDurationSeconds duration: TimeInterval? = nil) {
        pomodoroEngine.reset(toDurationSeconds: duration)
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func resetPomodoroRounds() {
        pomodoroEngine.resetRounds()
        syncPomodoroProperties()
        savePomodoroSnapshot()
    }

    public func skipPomodoroMode() {
        pomodoroEngine.skipToNextMode()
        syncPomodoroProperties()
        savePomodoroSnapshot()
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func setPomodoroMode(_ mode: PomodoroMode) {
        pomodoroEngine.setMode(mode)
        syncPomodoroProperties()
        savePomodoroSnapshot()
    }

    public func updateDisplayProfile(_ profile: DisplayBrightnessProfile) {
        brightnessService.setProfile(profile)
        settings.displayBrightnessProfiles[profile.displayUUID] = profile
    }

    func tickPomodoro() {
        guard pomodoroEngine.state.isRunning else {
            isPomodoroRunning = false
            updatePomodoroTimerState()
            return
        }
        let tickResult = pomodoroEngine.tick()
        syncPomodoroProperties()

        if tickResult.didJustComplete {
            if settings.pomodoroSoundEnabled {
                sound.playChime(enabled: isSoundEnabled)
                haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
            }
            NSApp.requestUserAttention(.criticalRequest)
            savePomodoroSnapshot()

            let completedMode = tickResult.completedMode ?? .focus
            let titleKey: String
            let bodyKey: String
            switch completedMode {
            case .focus:
                titleKey = "pomodoro.notifyBreakTitle"
                bodyKey = "pomodoro.notifyBreakBody"
            case .shortBreak, .longBreak:
                titleKey = "pomodoro.notifyFocusTitle"
                bodyKey = "pomodoro.notifyFocusBody"
            }

            let title = localized(titleKey)
            let body = localized(bodyKey)

            Task {
                await notificationService.deliverNotification(
                    title: title,
                    body: body,
                    sound: settings.pomodoroSoundEnabled
                )
            }
        }
    }
}
