import SwiftUI
import AppKit
import MacStashCore

public struct ScreenshotShelfTab: View {
    @ObservedObject var appState: AppState
    @ObservedObject var manager: ScreenshotShelfManager

    public init(appState: AppState) {
        self.appState = appState
        self.manager = appState.screenshotShelf
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            folderSourceCard
            triggerAndPeekCard
            layoutAndPreviewCard
        }
        .onAppear {
            manager.refreshFolderDisplayState()
            if appState.settings.isScreenshotShelfEnabled && appState.settings.screenshotShelfConfig.isEnabled {
                manager.refresh(triggerAutoPeek: false)
            }
        }
    }

    // MARK: - Card 1: Folder Source

    private var folderSourceCard: some View {
        SettingsCard(
            title: appState.localized("shelf.settings.folderSection"),
            systemImage: "folder.fill",
            accentColor: .cyan
        ) {
            HStack(spacing: 8) {
                Text(appState.localized("shelf.settings.folderSource"))
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                accessStatusPill
            }

            VStack(alignment: .leading, spacing: 6) {
                Picker(
                    "",
                    selection: Binding(
                        get: { appState.settings.screenshotShelfConfig.useSystemScreencaptureFolder },
                        set: { useSystem in
                            if useSystem {
                                manager.resetToSystemFolder()
                            } else {
                                appState.settings.screenshotShelfConfig.useSystemScreencaptureFolder = false
                                if appState.settings.screenshotShelfConfig.customFolderPath == nil {
                                    manager.chooseCustomFolder()
                                }
                            }
                        }
                    )
                ) {
                    Text(appState.localized("shelf.settings.sourceSystem")).tag(true)
                    Text(appState.localized("shelf.settings.sourceCustom")).tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("shelf.settings.activeFolder"))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.secondary)

                Text(manager.resolvedFolderPath)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.05))
                    )

                Text("\(appState.localized("shelf.settings.systemDetected")) \(manager.systemDetectedPath)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                Button(appState.localized("shelf.settings.chooseFolder")) {
                    manager.chooseCustomFolder()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                if !appState.settings.screenshotShelfConfig.useSystemScreencaptureFolder {
                    Button(appState.localized("shelf.settings.resetSystem")) {
                        manager.resetToSystemFolder()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Spacer()

                Button(appState.localized("shelf.settings.openInFinder")) {
                    manager.openActiveFolderInFinder()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if case .permissionDenied = manager.accessState {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text(appState.localized("shelf.permission.subtitle"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(appState.localized("shelf.permission.openPrivacy")) {
                        manager.openFilesAndFoldersPrivacySettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }
        }
    }

    // MARK: - Card 2: Trigger & Auto-Peek

    private var triggerAndPeekCard: some View {
        SettingsCard(
            title: appState.localized("shelf.settings.triggerSection"),
            systemImage: "bolt.circle.fill",
            accentColor: .blue
        ) {
            Toggle(appState.localized("shelf.settings.enable"), isOn: $appState.settings.isScreenshotShelfEnabled)
                .font(.system(size: 13, weight: .semibold))

            Divider()

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.localized("shelf.settings.shortcut"))
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(appState.localized("shortcuts.screenshotShelfDesc"))
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                Spacer()
                ShortcutRecorderView(
                    shortcut: $appState.settings.screenshotShelfShortcut,
                    defaultValue: Defaults.ScreenshotShelf.defaultShortcut,
                    recordLabel: appState.localized("shortcuts.record"),
                    pressKeysLabel: appState.localized("shortcuts.pressKeys"),
                    clearLabel: appState.localized("shortcuts.clear")
                )
            }

            HStack {
                hotkeyStatusBadge
                Spacer()
                Button {
                    ScreenshotShelfPanelController.shared.showAtCursor()
                } label: {
                    Label(appState.localized("shelf.settings.openNow"), systemImage: "photo.stack.fill")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!appState.settings.isScreenshotShelfEnabled)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Toggle(
                    appState.localized("shelf.settings.autoPeek"),
                    isOn: $appState.settings.screenshotShelfConfig.autoPeekOnNewCapture
                )
                .font(.system(size: 12.5, weight: .semibold))

                Text(appState.localized("shelf.settings.autoPeekDesc"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .padding(.leading, 20)
            }

            if appState.settings.screenshotShelfConfig.autoPeekOnNewCapture {
                VStack(alignment: .leading, spacing: 6) {
                    Text(appState.localized("shelf.settings.autoPeekEdge"))
                        .font(.system(size: 12, weight: .medium))

                    Picker("", selection: $appState.settings.screenshotShelfConfig.autoPeekEdge) {
                        Text(appState.localized("shelf.settings.edgeLeft")).tag(EdgePosition.left)
                        Text(appState.localized("shelf.settings.edgeRight")).tag(EdgePosition.right)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                HStack(spacing: 12) {
                    Text(appState.localized("shelf.settings.autoPeekDuration"))
                        .font(.system(size: 12, weight: .medium))
                    Slider(
                        value: $appState.settings.screenshotShelfConfig.autoPeekDurationSeconds,
                        in: 3.0...10.0,
                        step: 1.0
                    )
                    Text("\(Int(appState.settings.screenshotShelfConfig.autoPeekDurationSeconds))s")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .frame(width: 34, alignment: .trailing)
                }
            }
        }
    }

    // MARK: - Card 3: Layout & Preview

    private var layoutAndPreviewCard: some View {
        SettingsCard(
            title: appState.localized("shelf.settings.behaviorSection"),
            systemImage: "rectangle.grid.2x2.fill",
            accentColor: .indigo
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("shelf.settings.defaultLayout"))
                    .font(.system(size: 12.5, weight: .medium))

                Picker("", selection: $appState.settings.screenshotShelfConfig.layoutMode) {
                    Text(appState.localized("shelf.action.layoutFilmstrip")).tag(ScreenshotShelfLayoutMode.filmstrip)
                    Text(appState.localized("shelf.action.layoutGrid")).tag(ScreenshotShelfLayoutMode.grid)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            Toggle(
                appState.localized("shelf.settings.hoverPreview"),
                isOn: $appState.settings.screenshotShelfConfig.hoverPreviewEnabled
            )
            .font(.system(size: 12.5, weight: .medium))

            Divider()

            HStack(spacing: 12) {
                Text(appState.localized("shelf.settings.maxItems"))
                    .font(.system(size: 12.5, weight: .medium))
                Slider(
                    value: Binding(
                        get: { Double(appState.settings.screenshotShelfConfig.maxItems) },
                        set: { appState.settings.screenshotShelfConfig.maxItems = Int($0.rounded()) }
                    ),
                    in: 12...72,
                    step: 6
                )
                Text("\(appState.settings.screenshotShelfConfig.maxItems)")
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }
        }
    }

    @ViewBuilder
    private var hotkeyStatusBadge: some View {
        let isRegistered = GlobalHotKeyService.shared.isRegistered(key: "screenshotShelf")
        let hasFailure = GlobalHotKeyService.shared.failedRegistrations["screenshotShelf"] != nil
        if isRegistered {
            StatusBadgePill(text: appState.localized("shelf.settings.hotkeyActive"), color: .green)
        } else if hasFailure {
            StatusBadgePill(text: appState.localized("shelf.settings.hotkeyConflict"), color: .orange)
        }
    }

    @ViewBuilder
    private var accessStatusPill: some View {
        switch manager.accessState {
        case .ready:
            StatusBadgePill(text: appState.localized("shelf.settings.accessGranted"), color: .green)
        case .permissionDenied:
            StatusBadgePill(text: appState.localized("shelf.settings.accessNeeded"), color: .orange)
        case .folderMissing:
            StatusBadgePill(text: appState.localized("shelf.settings.accessMissing"), color: .red)
        case .idle:
            StatusBadgePill(text: appState.localized("shelf.settings.accessNotChecked"), color: .secondary)
        }
    }
}
