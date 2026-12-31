import AppKit
import Combine
import SwiftUI
import MacStashCore

extension ScreenManager {
    // MARK: - Cursor Radial Palette


    public func toggleCursorPalette() {
        if appState.isCursorPalettePresented {
            dismissCursorPalette()
        } else {
            showCursorPalette()
        }
    }

    public func showCursorPalette() {
        let mouse = NSEvent.mouseLocation
        let side: CGFloat = 284
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vis = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let clampedX = min(max(mouse.x - side / 2, vis.minX + 12), max(vis.minX + 12, vis.maxX - side - 12))
        let clampedY = min(max(mouse.y - side / 2, vis.minY + 12), max(vis.minY + 12, vis.maxY - side - 12))
        let rect = NSRect(x: clampedX, y: clampedY, width: side, height: side)

        if cursorPalettePanel == nil {
            let panel = MacStashInteractivePanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowsKeyWindow = false
            let hosting = InteractiveHostingView(rootView: CursorPaletteView(appState: appState))
            hosting.circularHitTestRadius = 128
            panel.contentView = hosting
            cursorPalettePanel = panel
            paletteObserver = appState.$isCursorPalettePresented
                .receive(on: DispatchQueue.main)
                .sink { [weak self] presented in
                    if !presented {
                        self?.cursorPalettePanel?.orderOut(nil)
                        self?.cursorPalettePanel?.ignoresMouseEvents = true
                    }
                }
        }

        cursorPalettePanel?.ignoresMouseEvents = false
        cursorPalettePanel?.setFrame(rect, display: true)
        cursorPalettePanel?.orderFrontRegardless()
        appState.isCursorPalettePresented = true
        HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
    }

    public func dismissCursorPalette() {
        cursorPalettePanel?.orderOut(nil)
        cursorPalettePanel?.ignoresMouseEvents = true
        appState.isCursorPalettePresented = false
    }

    // MARK: - Radial App Launcher (Launchy-Style)


    func updateRadialLauncherSelection(for mouseLoc: NSPoint, launcherFrame: NSRect, emitHaptics: Bool) {
        let offset = CGPoint(x: mouseLoc.x - launcherFrame.midX, y: launcherFrame.midY - mouseLoc.y)
        let newSel = RadialWheelGeometry.selectedSlotIndex(
            cursorOffset: offset,
            count: appState.radialLauncher.activeItems.count,
            deadZoneRadius: appState.radialLauncher.config.deadZoneRadiusPoints
        )
        if newSel != appState.radialLauncher.selectedIndex {
            appState.radialLauncher.selectedIndex = newSel
            if emitHaptics && newSel != nil {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            }
        }
    }

    func handleModifierOnlyLauncherTrigger(_ event: NSEvent) {
        let s = appState.settings
        guard s.isRadialLauncherEnabled,
              !s.radialLauncherShortcut.isEmpty,
              expectedTriggerKeyCode(for: s.radialLauncherShortcut) == nil else {
            wasLauncherModifierComboHeld = false
            return
        }
        let expected = expectedModifierFlags(for: s.radialLauncherShortcut)
        let current = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if current.isEmpty {
            launcherModifierCooldownSuppress = false
        }
        let isComboHeld = !expected.isEmpty && current == expected
        if isComboHeld && !wasLauncherModifierComboHeld && !launcherModifierCooldownSuppress {
            wasLauncherModifierComboHeld = true
            toggleRadialLauncher()
        } else if !isComboHeld {
            wasLauncherModifierComboHeld = false
        }
    }

    public func toggleRadialLauncher() {
        if appState.radialLauncher.isPresented {
            dismissRadialLauncher()
        } else {
            showRadialLauncher()
        }
    }

    public func showRadialLauncher() {
        let launcher = appState.radialLauncher
        guard launcher.config.isEnabled else { return }

        launcher.prepareForPresentation()
        let diameter = launcher.panelDiameter
        let mouse = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vis = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        let anchor: CGPoint = launcher.config.placement == .screenCenter
            ? CGPoint(x: vis.midX, y: vis.midY)
            : mouse
        let origin = RadialWheelGeometry.clampedWheelOrigin(anchorCenter: anchor, wheelDiameter: diameter, visibleFrame: vis)
        let rect = NSRect(x: origin.x, y: origin.y, width: diameter, height: diameter)

        if radialLauncherPanel == nil {
            let panel = MacStashInteractivePanel(
                contentRect: rect,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.allowsKeyWindow = false
            let hosting = InteractiveHostingView(rootView: RadialLauncherView(appState: appState))
            hosting.circularHitTestRadius = launcher.config.wheelRadiusPoints + 24.0
            panel.contentView = hosting
            radialLauncherPanel = panel
            radialLauncherObserver = launcher.$isPresented
                .receive(on: DispatchQueue.main)
                .sink { [weak self] presented in
                    if !presented {
                        self?.radialLauncherPanel?.orderOut(nil)
                        self?.radialLauncherPanel?.ignoresMouseEvents = true
                        self?.isRadialLauncherHoldActive = false
                    }
                }
        } else if let hosting = radialLauncherPanel?.contentView as? InteractiveHostingView<RadialLauncherView> {
            hosting.circularHitTestRadius = launcher.config.wheelRadiusPoints + 24.0
        }

        isRadialLauncherHoldActive = (launcher.config.triggerStyle == .holdAndRelease)
        lastLauncherMouseLocation = mouse
        isLauncherKeyboardDriving = false
        radialLauncherPanel?.ignoresMouseEvents = false
        radialLauncherPanel?.setFrame(rect, display: true)
        radialLauncherPanel?.orderFrontRegardless()
        launcher.isPresented = true
        updateRadialLauncherSelection(for: mouse, launcherFrame: rect, emitHaptics: false)
        HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
        updateWatchdogTimerState()
    }

    public func dismissRadialLauncher() {
        isRadialLauncherHoldActive = false
        lastLauncherMouseLocation = nil
        isLauncherKeyboardDriving = false
        radialLauncherPanel?.orderOut(nil)
        radialLauncherPanel?.ignoresMouseEvents = true
        appState.radialLauncher.isPresented = false
        appState.radialLauncher.clearFilter()
        updateWatchdogTimerState()
    }

    func handleLauncherHoldReleaseIfNeeded(_ event: NSEvent) {
        guard isRadialLauncherHoldActive && appState.radialLauncher.isPresented else { return }
        let expectedFlags = expectedModifierFlags(for: appState.settings.radialLauncherShortcut)
        let currentFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])

        let modifierReleased = !expectedFlags.isEmpty && !expectedFlags.isSubset(of: currentFlags)
        let triggerKeyReleased: Bool = {
            guard event.type == .keyUp,
                  let triggerKey = expectedTriggerKeyCode(for: appState.settings.radialLauncherShortcut) else {
                return false
            }
            return event.keyCode == triggerKey
        }()

        if modifierReleased || triggerKeyReleased {
            if !isLauncherKeyboardDriving, let launcherFrame = radialLauncherPanel?.frame {
                updateRadialLauncherSelection(for: NSEvent.mouseLocation, launcherFrame: launcherFrame, emitHaptics: false)
            }
            let revealInFinder = currentFlags.contains(.command)
            _ = appState.radialLauncher.activateSelected(revealInFinder: revealInFinder)
            dismissRadialLauncher()
            HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
        }
    }

    func handleRadialLauncherKeyDown(_ event: NSEvent) -> Bool {
        let launcher = appState.radialLauncher
        let revealInFinder = event.modifierFlags.contains(.command)

        switch event.keyCode {
        case 48: // Tab
            isLauncherKeyboardDriving = true
            launcher.toggleMode()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        case 36, 49: // Return or Space
            if launcher.activateSelected(revealInFinder: revealInFinder) {
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                if launcher.config.hideAfterLaunch || isRadialLauncherHoldActive {
                    dismissRadialLauncher()
                }
            }
            return true
        case 51: // Backspace
            if launcher.backspaceFilter() {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
                return true
            }
            return false
        case 123, 126: // Left / Up
            isLauncherKeyboardDriving = true
            launcher.selectPrevious()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        case 124, 125: // Right / Down
            isLauncherKeyboardDriving = true
            launcher.selectNext()
            HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            return true
        default:
            break
        }

        let eventFlags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let allowedHoldFlags = isRadialLauncherHoldActive ? expectedModifierFlags(for: appState.settings.radialLauncherShortcut) : []
        let isCleanOrHoldModifier = eventFlags.isEmpty || (!allowedHoldFlags.isEmpty && eventFlags == allowedHoldFlags)

        let digitMap: [UInt16: Int] = [18: 0, 19: 1, 20: 2, 21: 3, 23: 4, 22: 5, 26: 6, 28: 7, 25: 8]
        if let idx = digitMap[event.keyCode], isCleanOrHoldModifier {
            if launcher.activateItem(at: idx, revealInFinder: revealInFinder) {
                HapticManager.shared.performBoundaryClick(intensity: appState.effectiveHapticIntensity)
                if launcher.config.hideAfterLaunch || isRadialLauncherHoldActive {
                    dismissRadialLauncher()
                }
            }
            return true
        }

        if isCleanOrHoldModifier, let letter = letterForKeyCode(event.keyCode) {
            isLauncherKeyboardDriving = true
            if launcher.handleTypedCharacter(letter) {
                HapticManager.shared.performDetentTick(intensity: appState.effectiveHapticIntensity)
            }
            return true
        }

        return false
    }

    func letterForKeyCode(_ code: UInt16) -> String? {
        let map: [UInt16: String] = [
            0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x",
            8: "c", 9: "v", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y",
            17: "t", 31: "o", 32: "u", 34: "i", 35: "p", 37: "l", 38: "j", 40: "k",
            45: "n", 46: "m"
        ]
        return map[code]
    }

    func expectedModifierFlags(for shortcutString: String) -> NSEvent.ModifierFlags {
        let parts = ShortcutValidator.canonicalize(shortcutString).split(separator: "+").map(String.init)
        var flags: NSEvent.ModifierFlags = []
        for part in parts {
            switch part {
            case "option": flags.insert(.option)
            case "command": flags.insert(.command)
            case "shift": flags.insert(.shift)
            case "control": flags.insert(.control)
            default: break
            }
        }
        return flags
    }

    func expectedTriggerKeyCode(for shortcutString: String) -> UInt16? {
        let parts = ShortcutValidator.canonicalize(shortcutString).split(separator: "+").map(String.init)
        for part in parts where !["option", "command", "shift", "control"].contains(part) {
            return keyCode(for: part)
        }
        return nil
    }
}
