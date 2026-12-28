import SwiftUI
import AppKit
import MacStashCore

public struct ShortcutsTab: View {
    @ObservedObject var appState: AppState

    public init(appState: AppState) {
        self.appState = appState
    }

    private var detectedConflicts: [ShortcutConflict] {
        ShortcutValidator.auditConflicts(
            shortcuts: [
                (appState.localized("shortcuts.screenshotShelf"), appState.settings.screenshotShelfShortcut),
                (appState.localized("shortcuts.cursorPalette"), appState.settings.cursorPaletteShortcut),
                (appState.localized("shortcuts.radialLauncher"), appState.settings.radialLauncherShortcut),
                (appState.localized("shortcuts.secondDock"), appState.settings.secondDockShortcut)
            ],
            language: appState.effectiveLanguage
        )
    }

    public var body: some View {
        let conflicts = detectedConflicts

        VStack(alignment: .leading, spacing: 18) {
            // Section 1: Interactive Global Hotkeys
            SettingsCard(
                title: appState.localized("shortcuts.globalHotkeys"),
                systemImage: "keyboard.fill",
                accentColor: .indigo
            ) {
                HStack {
                    Spacer()
                    Button(appState.localized("shortcuts.resetDefault")) {
                        appState.settings.screenshotShelfShortcut = Defaults.ScreenshotShelf.defaultShortcut
                        appState.settings.cursorPaletteShortcut = "Option+Space"
                        appState.settings.radialLauncherShortcut = Defaults.RadialLauncher.defaultShortcut
                        appState.settings.secondDockShortcut = Defaults.SecondDock.defaultShortcut
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }

                hotkeyRow(
                    title: appState.localized("shortcuts.screenshotShelf"),
                    subtitle: appState.localized("shortcuts.screenshotShelfDesc"),
                    shortcut: $appState.settings.screenshotShelfShortcut,
                    defaultValue: Defaults.ScreenshotShelf.defaultShortcut
                )

                Divider()

                hotkeyRow(
                    title: appState.localized("shortcuts.cursorPalette"),
                    subtitle: appState.localized("shortcuts.cursorPaletteDesc"),
                    shortcut: $appState.settings.cursorPaletteShortcut,
                    defaultValue: "Option+Space"
                )

                Divider()

                    hotkeyRow(
                        title: appState.localized("shortcuts.radialLauncher"),
                        subtitle: appState.localized("shortcuts.radialLauncherDesc"),
                        shortcut: $appState.settings.radialLauncherShortcut,
                        defaultValue: Defaults.RadialLauncher.defaultShortcut,
                        allowModifierOnly: true
                    )

                Divider()

                hotkeyRow(
                    title: appState.localized("shortcuts.secondDock"),
                    subtitle: appState.localized("shortcuts.secondDockDesc"),
                    shortcut: $appState.settings.secondDockShortcut,
                    defaultValue: Defaults.SecondDock.defaultShortcut
                )
            }

            // Section 2: Conflict Analysis
            SettingsCard(
                title: appState.localized("shortcuts.conflictAnalysis"),
                systemImage: conflicts.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
                accentColor: conflicts.isEmpty ? .green : .orange
            ) {
                if conflicts.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(appState.localized("shortcuts.noConflicts"))
                            .font(.system(size: 12.5, weight: .medium))
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                            Text(appState.localized("shortcuts.conflictDetected"))
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.orange)
                        }

                        ForEach(conflicts) { conflict in
                            HStack(spacing: 8) {
                                Text(conflict.actionKey)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Spacer()
                                Text(conflict.reason)
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.orange.opacity(0.1))
                            )
                        }
                    }
                }

                Text(appState.localized("shortcuts.conflictHint"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            // Section 3: Built-in & Second Dock Reference
            SettingsCard(
                title: appState.localized("shortcuts.referenceTitle"),
                systemImage: "command.square.fill",
                accentColor: .teal
            ) {
                referenceRow(title: appState.localized("shortcuts.dockProfiles"), tokens: ["⌃", "⌥", "1–8"])
                Divider()
                referenceRow(title: appState.localized("shortcuts.openSettings"), tokens: ["⌘", ","])
                Divider()
                referenceRow(title: appState.localized("shortcuts.openGuide"), tokens: ["⌘", "?"])
                Divider()
                referenceRow(title: appState.localized("shortcuts.dismissOverlay"), tokens: ["⎋", appState.localized("shortcuts.escKey")])
            }
        }
    }

    private func hotkeyRow(
        title: String,
        subtitle: String,
        shortcut: Binding<String>,
        defaultValue: String,
        allowModifierOnly: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            ShortcutRecorderView(
                shortcut: shortcut,
                defaultValue: defaultValue,
                recordLabel: appState.localized("shortcuts.record"),
                pressKeysLabel: appState.localized("shortcuts.pressKeys"),
                clearLabel: appState.localized("shortcuts.clear"),
                allowModifierOnly: allowModifierOnly
            )
        }
    }

    private func referenceRow(title: String, tokens: [String]) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            HStack(spacing: 4) {
                ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                    Text(token)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.7)
                        )
                }
            }
        }
    }
}
