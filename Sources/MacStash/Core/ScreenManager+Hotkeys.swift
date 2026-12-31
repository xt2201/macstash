import AppKit
import MacStashCore

extension ScreenManager {
    // MARK: - Global Hotkeys

    func setupGlobalHotkeys() {
        syncGlobalHotKeys()

        // Read-only fallback monitor for modifier-only triggers and non-Carbon shortcuts;
        // primary shortcuts are registered via Carbon GlobalHotKeyService so they consume keystrokes.
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalOrLocalKeyEvent(event)
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalOrLocalKeyEvent(event)
            }
            return event
        }
    }

    /// Registers zero-permission system-wide Carbon hotkeys so shortcuts like `Option+S`
    /// work without Accessibility prompts and consume the keystroke (never typing `ß`).
    public func syncGlobalHotKeys() {
        let s = appState.settings
        guard s.isEnabled else {
            GlobalHotKeyService.shared.unregisterAll()
            return
        }

        var bindings: [GlobalHotKeyService.Binding] = []

        if s.isScreenshotShelfEnabled, s.screenshotShelfConfig.isEnabled, !s.screenshotShelfShortcut.isEmpty {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "screenshotShelf",
                    numericID: 1,
                    shortcut: s.screenshotShelfShortcut
                ) {
                    ScreenshotShelfPanelController.shared.toggleAtCursor()
                }
            )
        }

        if s.isRadialLauncherEnabled, !s.radialLauncherShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.radialLauncherShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "radialLauncher",
                    numericID: 2,
                    shortcut: s.radialLauncherShortcut
                ) { [weak self] in
                    self?.toggleRadialLauncher()
                }
            )
        }

        if s.isCursorPaletteEnabled, !s.cursorPaletteShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.cursorPaletteShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "cursorPalette",
                    numericID: 3,
                    shortcut: s.cursorPaletteShortcut
                ) { [weak self] in
                    self?.toggleCursorPalette()
                }
            )
        }

        if !s.secondDockShortcut.isEmpty, !ShortcutChord.isModifierOnly(s.secondDockShortcut) {
            bindings.append(
                GlobalHotKeyService.Binding(
                    key: "secondDock",
                    numericID: 4,
                    shortcut: s.secondDockShortcut
                ) { [weak self] in
                    guard let self else { return }
                    self.appState.sideDock.toggleDock()
                    HapticManager.shared.performBoundaryClick(intensity: self.appState.effectiveHapticIntensity)
                }
            )
        }

        GlobalHotKeyService.shared.register(bindings: bindings)
    }

    func handleGlobalOrLocalKeyEvent(_ event: NSEvent) {
        if !appState.isEnabled {
            if event.type == .keyDown && event.keyCode == 53 {
                handleKeyEvent(event)
            } else {
                wasLauncherModifierComboHeld = false
            }
            return
        }
        if event.type == .flagsChanged {
            handleLauncherHoldReleaseIfNeeded(event)
            handleModifierOnlyLauncherTrigger(event)
            return
        }
        if event.type == .keyUp {
            handleLauncherHoldReleaseIfNeeded(event)
            return
        }
        handleKeyEvent(event)
    }

    func updateEdgeVisualizerState() {
        let rightHasMedia = appState.isRightSliderActive
            && ((appState.activeProfile.rightEdgeAction == .volume && appState.settings.edgeBarShowMediaControls)
                || appState.activeProfile.rightEdgeAction == .mediaPlayback)
        let leftHasMedia = appState.isLeftSliderActive
            && ((appState.activeProfile.leftEdgeAction == .volume && appState.settings.edgeBarShowMediaControls)
                || appState.activeProfile.leftEdgeAction == .mediaPlayback)
        let visualizerOn = appState.settings.edgeBarVisualizerEnabled && (rightHasMedia || leftHasMedia)
        NowPlayingManager.shared.setVisualizerActive(visualizerOn)
        if rightHasMedia || leftHasMedia {
            NowPlayingManager.shared.syncNow()
        } else {
            NowPlayingManager.shared.clearManualSessionPin()
        }
    }

    func handleKeyEvent(_ event: NSEvent) {
        if event.keyCode == 53 { // Escape clears filter or closes the topmost transient surface
            if appState.radialLauncher.isPresented {
                if !appState.radialLauncher.filterQuery.isEmpty {
                    appState.radialLauncher.clearFilter()
                    HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
                } else {
                    dismissRadialLauncher()
                }
            } else if appState.screenshotShelf.isPresented {
                ScreenshotShelfPanelController.shared.dismissShelf(force: true)
            } else if appState.screenshotShelf.activePeekItem != nil {
                ScreenshotShelfPanelController.shared.dismissEdgePeek()
            } else if appState.isCursorPalettePresented {
                dismissCursorPalette()
            } else if appState.activeCorner != nil {
                dismissActiveDial()
            } else if appState.isRightSliderActive || appState.isLeftSliderActive {
                if appState.isRightSliderActive {
                    dismissEdgeSlider(edge: .right)
                }
                if appState.isLeftSliderActive {
                    dismissEdgeSlider(edge: .left)
                }
            }
            return
        }

        if appState.radialLauncher.isPresented {
            if handleRadialLauncherKeyDown(event) {
                return
            }
            if isRadialLauncherHoldActive {
                launcherModifierCooldownSuppress = true
                dismissRadialLauncher()
            }
        }

        let s = appState.settings
        if !GlobalHotKeyService.shared.isRegistered(key: "screenshotShelf"),
           s.isScreenshotShelfEnabled, s.screenshotShelfConfig.isEnabled,
           !s.screenshotShelfShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.screenshotShelfShortcut) {
            if !event.isARepeat {
                ScreenshotShelfPanelController.shared.toggleAtCursor()
            }
            return
        }

        if appState.screenshotShelf.isPresented {
            if ScreenshotShelfPanelController.shared.handleKeyDown(event) {
                return
            }
        }

        if !GlobalHotKeyService.shared.isRegistered(key: "radialLauncher"),
           s.isRadialLauncherEnabled, !s.radialLauncherShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.radialLauncherShortcut) {
            if !event.isARepeat {
                toggleRadialLauncher()
            }
        } else if !GlobalHotKeyService.shared.isRegistered(key: "cursorPalette"),
           s.isCursorPaletteEnabled, !s.cursorPaletteShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.cursorPaletteShortcut) {
            toggleCursorPalette()
        } else if !GlobalHotKeyService.shared.isRegistered(key: "secondDock"),
           !s.secondDockShortcut.isEmpty,
           matchesConfiguredShortcut(event: event, shortcutString: s.secondDockShortcut) {
            if !event.isARepeat {
                appState.sideDock.toggleDock()
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
            }
        }

        if appState.sideDock.config.isDockVisible {
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if flags == [.control, .option] {
                let digitCodes: [UInt16: Int] = [
                    18: 0, 19: 1, 20: 2, 21: 3,
                    23: 4, 22: 5, 26: 6, 28: 7
                ]
                if let profileIdx = digitCodes[event.keyCode] {
                    appState.sideDock.selectProfile(at: profileIdx)
                    HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                }
            }
        }
    }

    func matchesConfiguredShortcut(event: NSEvent, shortcutString: String) -> Bool {
        let canonical = ShortcutValidator.canonicalize(shortcutString)
        let parts = canonical
            .split(separator: "+")
            .map(String.init)

        guard !parts.isEmpty else { return false }

        var expectedFlags: NSEvent.ModifierFlags = []
        var expectedKey: String? = nil

        for part in parts {
            switch part {
            case "option":
                expectedFlags.insert(.option)
            case "command":
                expectedFlags.insert(.command)
            case "shift":
                expectedFlags.insert(.shift)
            case "control":
                expectedFlags.insert(.control)
            default:
                expectedKey = part
            }
        }

        let eventFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard eventFlags == expectedFlags else { return false }

        guard let key = expectedKey else { return false }
        guard let expectedCode = keyCode(for: key) else { return false }

        return event.keyCode == expectedCode
    }

    func keyCode(for keyString: String) -> UInt16? {
        switch keyString.lowercased() {
        case "a": return 0
        case "s": return 1
        case "d": return 2
        case "f": return 3
        case "h": return 4
        case "g": return 5
        case "z": return 6
        case "x": return 7
        case "c": return 8
        case "v": return 9
        case "b": return 11
        case "q": return 12
        case "w": return 13
        case "e": return 14
        case "r": return 15
        case "y": return 16
        case "t": return 17
        case "1": return 18
        case "2": return 19
        case "3": return 20
        case "4": return 21
        case "6": return 22
        case "5": return 23
        case "9": return 25
        case "7": return 26
        case "8": return 28
        case "0": return 29
        case "o": return 31
        case "u": return 32
        case "i": return 34
        case "p": return 35
        case "l": return 37
        case "j": return 38
        case "k": return 40
        case "n": return 45
        case "m": return 46
        case "space": return 49
        case "tab": return 48
        case "return", "enter": return 36
        case "esc", "escape": return 53
        default: return nil
        }
    }

}
