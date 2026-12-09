import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem
import SideDockSystem

public struct MenuBarModulesGrid: View {
    @ObservedObject var appState: AppState
    @ObservedObject var sideDock: SideDockManager
    public var onDismissPopover: () -> Void

    private let columns = [
        GridItem(.flexible(minimum: 0), spacing: 6),
        GridItem(.flexible(minimum: 0), spacing: 6)
    ]

    public init(appState: AppState, onDismissPopover: @escaping () -> Void = {}) {
        self.appState = appState
        self.sideDock = appState.sideDock
        self.onDismissPopover = onDismissPopover
    }

    public var body: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            quickToggleTile(
                title: appState.localized("menubar.cornerDials"),
                icon: "circle.dashed",
                tint: .blue,
                isActive: appState.isCornerDialsEnabled
            ) {
                appState.isCornerDialsEnabled.toggle()
            }

            quickToggleTile(
                title: appState.localized("menubar.edgeSlider"),
                icon: "slider.vertical.3",
                tint: .indigo,
                isActive: appState.isEdgeSlidersEnabled
            ) {
                appState.isEdgeSlidersEnabled.toggle()
            }

            quickToggleTile(
                title: appState.localized("general.secondDock"),
                icon: "dock.rectangle",
                tint: .teal,
                isActive: sideDock.config.isDockVisible
            ) {
                sideDock.toggleDock()
            }

            KeepAwakeTile(keepAwake: appState.keepAwake)

            if appState.settings.isRadialLauncherEnabled {
                quickToggleTile(
                    title: appState.localized("menubar.launcher"),
                    icon: "circle.grid.hex.fill",
                    tint: .mint,
                    isActive: appState.radialLauncher.isPresented
                ) {
                    if appState.radialLauncher.isPresented {
                        ScreenManager.shared.dismissRadialLauncher()
                    } else {
                        onDismissPopover()
                        DispatchQueue.main.async {
                            ScreenManager.shared.showRadialLauncher()
                        }
                    }
                }
            }

            if appState.settings.isCursorPaletteEnabled {
                quickToggleTile(
                    title: appState.localized("menubar.cursorPalette"),
                    icon: "dial.medium.fill",
                    tint: .purple,
                    isActive: appState.isCursorPalettePresented
                ) {
                    if appState.isCursorPalettePresented {
                        ScreenManager.shared.dismissCursorPalette()
                    } else {
                        onDismissPopover()
                        DispatchQueue.main.async {
                            ScreenManager.shared.showCursorPalette()
                        }
                    }
                }
            }
        }
    }

    private func quickToggleTile(
        title: String,
        icon: String,
        tint: Color,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ModuleTileChrome(
                title: title,
                icon: icon,
                tint: tint,
                isActive: isActive,
                trailingStyle: .statusDot
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isActive ? "On" : "Off")
    }
}

private struct ModuleTileChrome: View {
    enum TrailingStyle {
        case statusDot
        case none
    }

    let title: String
    let icon: String
    let tint: Color
    let isActive: Bool
    let trailingStyle: TrailingStyle
    var useMonospacedDigits: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? tint : .secondary)
                .frame(width: 16)

            Group {
                if useMonospacedDigits {
                    Text(title)
                        .monospacedDigit()
                } else {
                    Text(title)
                }
            }
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundColor(isActive ? .primary : .secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .allowsTightening(true)

            Spacer(minLength: 2)

            if trailingStyle == .statusDot {
                Circle()
                    .fill(isActive ? tint : Color.secondary.opacity(0.3))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isActive ? tint.opacity(0.14) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isActive ? tint.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 0.8)
        )
        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct KeepAwakeTile: View {
    @ObservedObject var keepAwake: KeepAwakeManager
    @State private var isChevronHovered: Bool = false

    private func localized(_ key: String) -> String {
        LocalizationService.shared.localized(key)
    }

    private var displayTitle: String {
        guard keepAwake.isActive else { return localized("menubar.keepAwake") }
        if keepAwake.durationMinutes < 0 {
            return "\(localized("menubar.keepAwakeShort")) ∞"
        }
        return keepAwake.formattedRemaining
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left/main zone: instant click-to-toggle ON/OFF like Caffeine/KeepingYouAwake/Vorssaint
            Button(action: {
                keepAwake.toggle()
            }) {
                HStack(spacing: 6) {
                    Image(systemName: keepAwake.isActive ? "cup.and.saucer.fill" : "cup.and.saucer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(keepAwake.isActive ? .orange : .secondary)
                        .frame(width: 16)

                    Group {
                        if keepAwake.isActive {
                            Text(displayTitle)
                                .monospacedDigit()
                        } else {
                            Text(displayTitle)
                        }
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(keepAwake.isActive ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
                    .allowsTightening(true)

                    Spacer(minLength: 2)
                }
                .padding(.leading, 9)
                .padding(.trailing, 4)
                .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(keepAwake.isActive ? localized("general.turnOffKeepAwake") : localized("menubar.keepAwake"))

            Rectangle()
                .fill(keepAwake.isActive ? Color.orange.opacity(0.28) : Color.primary.opacity(0.08))
                .frame(width: 0.8, height: 18)

            // Right chevron zone: native AppKit NSMenu trigger for durations, sleep mode, and smart triggers
            ZStack {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundColor(isChevronHovered || keepAwake.isActive ? .orange : .secondary)

                KeepAwakeMenuTrigger(keepAwake: keepAwake, onHoverChanged: { isChevronHovered = $0 })
            }
            .frame(width: 24, height: 32)
            .background(isChevronHovered ? Color.primary.opacity(0.06) : Color.clear)
        }
        .frame(maxWidth: .infinity, minHeight: 32, maxHeight: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(keepAwake.isActive ? Color.orange.opacity(0.14) : Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(keepAwake.isActive ? Color.orange.opacity(0.35) : Color.primary.opacity(0.06), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(localized("menubar.keepAwake"))
        .accessibilityValue(keepAwake.isActive ? keepAwake.formattedRemaining : "Off")
    }
}

private struct KeepAwakeMenuTrigger: NSViewRepresentable {
    @ObservedObject var keepAwake: KeepAwakeManager
    var onHoverChanged: @MainActor (Bool) -> Void

    func makeNSView(context: Context) -> TriggerNSView {
        let view = TriggerNSView()
        view.keepAwake = keepAwake
        view.onHoverChanged = onHoverChanged
        return view
    }

    func updateNSView(_ nsView: TriggerNSView, context: Context) {
        nsView.keepAwake = keepAwake
        nsView.onHoverChanged = onHoverChanged
    }

    final class TriggerNSView: NSView {
        weak var keepAwake: KeepAwakeManager?
        var onHoverChanged: (@MainActor (Bool) -> Void)?
        private var trackingArea: NSTrackingArea?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            true
        }

        override func resetCursorRects() {
            super.resetCursorRects()
            addCursorRect(bounds, cursor: .pointingHand)
        }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let existing = trackingArea {
                removeTrackingArea(existing)
            }
            let area = NSTrackingArea(
                rect: bounds,
                options: [.mouseEnteredAndExited, .activeAlways],
                owner: self,
                userInfo: nil
            )
            addTrackingArea(area)
            trackingArea = area
        }

        override func mouseEntered(with event: NSEvent) {
            super.mouseEntered(with: event)
            onHoverChanged?(true)
        }

        override func mouseExited(with event: NSEvent) {
            super.mouseExited(with: event)
            onHoverChanged?(false)
        }

        override func mouseDown(with event: NSEvent) {
            presentMenu()
        }

        @objc private func handleMenuAction(_ sender: NSMenuItem) {
            guard let keepAwake, let tag = sender.representedObject as? String else { return }
            switch tag {
            case "off":
                keepAwake.deactivate()
            case "15":
                keepAwake.activate(minutes: 15)
            case "30":
                keepAwake.activate(minutes: 30)
            case "60":
                keepAwake.activate(minutes: 60)
            case "120":
                keepAwake.activate(minutes: 120)
            case "300":
                keepAwake.activate(minutes: 300)
            case "indefinite":
                keepAwake.activate(minutes: -1)
            case "mode_displayAndSystem":
                keepAwake.sleepMode = .displayAndSystem
            case "mode_systemOnly":
                keepAwake.sleepMode = .systemOnly
            case "trigger_ac":
                keepAwake.autoActivateOnACPower.toggle()
            case "trigger_display":
                keepAwake.autoActivateOnExternalDisplay.toggle()
            case "trigger_batteryGuard":
                keepAwake.batteryCutoffPercent = (keepAwake.batteryCutoffPercent > 0) ? 0 : 20
            default:
                break
            }
        }

        private func presentMenu() {
            guard let keepAwake else { return }
            let loc = LocalizationService.shared
            let menu = NSMenu()
            menu.autoenablesItems = false

            let offItem = NSMenuItem(
                title: loc.localized("menubar.keepAwakeOff"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            offItem.target = self
            offItem.representedObject = "off"
            offItem.isEnabled = keepAwake.isActive
            offItem.state = !keepAwake.isActive ? .on : .off
            menu.addItem(offItem)

            menu.addItem(NSMenuItem.separator())

            let presets: [(String, String, Int)] = [
                (loc.localized("menubar.keepAwake15m"), "15", 15),
                (loc.localized("menubar.keepAwake30m"), "30", 30),
                (loc.localized("menubar.keepAwake1h"), "60", 60),
                (loc.localized("menubar.keepAwake2h"), "120", 120),
                (loc.localized("menubar.keepAwake5h"), "300", 300),
                (loc.localized("menubar.keepAwakeIndefinite"), "indefinite", -1)
            ]

            for (title, tag, mins) in presets {
                let item = NSMenuItem(title: title, action: #selector(handleMenuAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = tag
                item.state = (keepAwake.isActive && keepAwake.durationMinutes == mins) ? .on : .off
                menu.addItem(item)
            }

            menu.addItem(NSMenuItem.separator())

            let modeHeader = NSMenuItem(title: loc.localized("keepAwake.sleepModeHeader"), action: nil, keyEquivalent: "")
            modeHeader.isEnabled = false
            menu.addItem(modeHeader)

            let displayAndSystemItem = NSMenuItem(
                title: loc.localized("keepAwake.modeDisplayAndSystem"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            displayAndSystemItem.target = self
            displayAndSystemItem.representedObject = "mode_displayAndSystem"
            displayAndSystemItem.state = keepAwake.sleepMode == .displayAndSystem ? .on : .off
            menu.addItem(displayAndSystemItem)

            let systemOnlyItem = NSMenuItem(
                title: loc.localized("keepAwake.modeSystemOnly"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            systemOnlyItem.target = self
            systemOnlyItem.representedObject = "mode_systemOnly"
            systemOnlyItem.state = keepAwake.sleepMode == .systemOnly ? .on : .off
            menu.addItem(systemOnlyItem)

            menu.addItem(NSMenuItem.separator())

            let triggerHeader = NSMenuItem(title: loc.localized("keepAwake.triggersHeader"), action: nil, keyEquivalent: "")
            triggerHeader.isEnabled = false
            menu.addItem(triggerHeader)

            let acItem = NSMenuItem(
                title: loc.localized("keepAwake.autoOnAC"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            acItem.target = self
            acItem.representedObject = "trigger_ac"
            acItem.state = keepAwake.autoActivateOnACPower ? .on : .off
            menu.addItem(acItem)

            let dispItem = NSMenuItem(
                title: loc.localized("keepAwake.autoOnDisplay"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            dispItem.target = self
            dispItem.representedObject = "trigger_display"
            dispItem.state = keepAwake.autoActivateOnExternalDisplay ? .on : .off
            menu.addItem(dispItem)

            let guardItem = NSMenuItem(
                title: loc.localized("keepAwake.batteryGuard"),
                action: #selector(handleMenuAction(_:)),
                keyEquivalent: ""
            )
            guardItem.target = self
            guardItem.representedObject = "trigger_batteryGuard"
            guardItem.state = keepAwake.batteryCutoffPercent > 0 ? .on : .off
            menu.addItem(guardItem)

            let origin = NSPoint(x: bounds.maxX - 190, y: -4)
            menu.popUp(positioning: nil, at: origin, in: self)
        }
    }
}
