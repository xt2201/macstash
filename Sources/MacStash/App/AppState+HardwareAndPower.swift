import Foundation
import AppKit
import CoreGraphics
import MacStashCore

extension AppState {
    func setupHardwareSyncTimer() {
        hardwareSyncTimer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let hasActiveSurface = self.isMenuBarPopoverShown
                    || self.activeCorner != nil
                    || self.isLeftSliderActive
                    || self.isRightSliderActive
                    || self.isCursorPalettePresented
                if !hasActiveSurface {
                    self.idleHardwareTickCounter += 1
                    guard self.idleHardwareTickCounter % 4 == 0 else { return }
                } else {
                    self.idleHardwareTickCounter = 0
                }
                self.syncHardwareState(force: false)
            }
        }
        RunLoop.main.add(t, forMode: .common)
        self.hardwareSyncTimer = t
    }

    public func syncHardwareState(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        if force || (now - lastVolumeWriteUptime) >= 0.40 {
            audio.updateVolumeFromHardwareAsync(force: force)
        }
        keyboard.updateBrightnessFromHardware()
        let displays = connectedDisplays()
        for d in displays {
            if !force, let lastWrite = lastBrightnessWriteUptimeByUUID[d.uuid], (now - lastWrite) < 0.40 {
                continue
            }
            let old = brightnessService.profile(for: d.uuid)?.brightnessLevel
            let live = brightnessService.syncHardwareBrightness(for: d)
            if blackoutDisplayUUIDs.contains(d.uuid) && live > 0.03 {
                blackoutDisplayUUIDs.remove(d.uuid)
            }
            if let old = old, abs(old - live) > 0.005 {
                objectWillChange.send()
            }
        }
    }

    /// Triggers a non-blocking hardware and display refresh after UI presentation
    /// so opening the Menu Bar popover never waits on hardware IPC.
    public func refreshHardwareAsync() {
        audio.updateVolumeFromHardwareAsync(force: true)
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.keyboard.updateBrightnessFromHardware()
            _ = self.connectedDisplays(forceRefresh: true)
            for d in self.cachedDisplays {
                _ = self.brightnessService.syncHardwareBrightness(for: d)
            }
            NowPlayingManager.shared.syncNow()
        }
    }


    public func isBlackoutActive(displayID: CGDirectDisplayID = 0) -> Bool {
        let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
        guard let display = connectedDisplays().first(where: { $0.id == targetID }) else {
            return false
        }
        return blackoutDisplayUUIDs.contains(display.uuid)
    }

    public func toggleBlackout(for displayID: CGDirectDisplayID = 0) {
        let targetID = displayID != 0 ? displayID : (activeDisplayID != 0 ? activeDisplayID : CGMainDisplayID())
        guard let display = connectedDisplays().first(where: { $0.id == targetID }) else { return }
        let enable = !blackoutDisplayUUIDs.contains(display.uuid)
        setBlackout(enable, for: display)
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
    }

    public func setBlackout(_ enabled: Bool, for display: DisplayInfo) {
        let uuid = display.uuid
        let restoreLevel: Float
        if enabled {
            let current = brightnessService.readBrightnessLevel(for: display)
            if current > 0.05 {
                preBlackoutBrightnessByUUID[uuid] = current
            } else if preBlackoutBrightnessByUUID[uuid] == nil {
                preBlackoutBrightnessByUUID[uuid] = Defaults.Brightness.defaultLevel
            }
            blackoutDisplayUUIDs.insert(uuid)
            restoreLevel = 0.0
        } else {
            blackoutDisplayUUIDs.remove(uuid)
            restoreLevel = preBlackoutBrightnessByUUID[uuid] ?? Defaults.Brightness.defaultLevel
        }

        lastBrightnessWriteUptimeByUUID[uuid] = ProcessInfo.processInfo.systemUptime
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            let ok = await self.brightnessService.setBlackout(enabled, for: display, restoreLevel: restoreLevel)
            if !ok && enabled {
                self.blackoutDisplayUUIDs.remove(uuid)
            }
        }
    }

    /// Puts connected displays to sleep cleanly via macOS `pmset displaysleepnow`.
    public func sleepDisplays() {
        haptics.performBoundaryClick(intensity: effectiveHapticIntensity)
        sound.playAccent(enabled: isSoundEnabled)
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            process.arguments = ["displaysleepnow"]
            do {
                try process.run()
            } catch {
                AppLogger.brightness.warning("Failed to trigger pmset displaysleepnow: \(error.localizedDescription)")
            }
        }
    }

    public var formattedTimerTime: String {
        let total = max(0, Int(round(pomodoroRemainingSeconds)))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    public func saveSettings() {
        settings.appProfiles = appProfiles.isEmpty ? [.defaultProfile] : appProfiles
        persistence.saveSettings(settings)
    }

    public func resetToDefaults() {
        let fresh = persistence.resetToDefaults()
        let defaultProf = AppProfile.defaultProfile
        self.appProfiles = [defaultProf]
        self.activeProfile = defaultProf
        UserDefaults.standard.removeObject(forKey: "stash_appProfiles")
        self.settings = fresh
        ScreenManager.shared.reconfigureOverlays()
    }
}
