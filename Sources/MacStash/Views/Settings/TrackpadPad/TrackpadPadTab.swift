import SwiftUI
import MacStashCore
import MacStashDesignSystem

public struct TrackpadPadTab: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var coordinator = TrackpadPadCoordinator.shared
    @ObservedObject private var permissions = SystemPermissionService.shared
    @State private var selectedProfileID: UUID

    public init(appState: AppState) {
        self.appState = appState
        let initial = appState.settings.trackpadPadConfig.profiles.first?.id ?? TrackpadPadProfile.defaultGeneral.id
        self._selectedProfileID = State(initialValue: initial)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            masterAndTriggerCard
            behaviorCard
            TrackpadPadProfileEditorSection(appState: appState, selectedProfileID: $selectedProfileID)
            TrackpadGestureTrainerView(appState: appState, selectedProfileID: $selectedProfileID)
        }
        .onAppear {
            permissions.checkAllPermissions()
            if !appState.settings.trackpadPadConfig.profiles.contains(where: { $0.id == selectedProfileID }),
               let first = appState.settings.trackpadPadConfig.profiles.first {
                selectedProfileID = first.id
            }
        }
    }

    private var masterAndTriggerCard: some View {
        SettingsCard(
            title: appState.localized("trackpadPad.section.control"),
            systemImage: "hand.draw.fill",
            accentColor: .blue
        ) {
            Toggle(
                appState.localized("trackpadPad.enableToggle"),
                isOn: Binding(
                    get: { appState.settings.isTrackpadPadEnabled },
                    set: { val in
                        appState.settings.isTrackpadPadEnabled = val
                        appState.settings.trackpadPadConfig.isEnabled = val
                    }
                )
            )
            .font(.system(size: 13, weight: .semibold))

            HStack(spacing: 8) {
                StatusBadgePill(
                    text: coordinator.isMultitouchAvailable
                        ? "\(coordinator.connectedDeviceCount) \(appState.localized("trackpadPad.devicesConnected"))"
                        : appState.localized("trackpadPad.multitouchUnavailable"),
                    color: coordinator.connectedDeviceCount > 0 ? .green : .orange
                )

                StatusBadgePill(
                    text: permissions.isAccessibilityGranted
                        ? appState.localized("general.granted")
                        : appState.localized("general.notGranted"),
                    color: permissions.isAccessibilityGranted ? .green : .orange
                )

                Spacer()

                Button(appState.localized("trackpadPad.reconnect")) {
                    coordinator.reconnectHardware()
                }
                .controlSize(.small)
            }

            if !permissions.isAccessibilityGranted {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield.fill")
                        .foregroundColor(.orange)
                    Text("\(appState.localized("trackpadPad.permissionNote")) (\(permissions.accessibilitySystemSettingDisplayName))")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(appState.localized("general.openSettings")) {
                        permissions.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
                .padding(8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.orange.opacity(0.10))
                )
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("trackpadPad.triggerModifier"))
                    .font(.system(size: 12.5, weight: .medium))

                Picker("", selection: $appState.settings.trackpadPadConfig.triggerModifier) {
                    ForEach(TrackpadModifierTrigger.allCases) { mod in
                        Text(mod.symbolBadge).tag(mod)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Text(appState.localized("trackpadPad.shortcutSafeHint"))
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    private var behaviorCard: some View {
        SettingsCard(
            title: appState.localized("trackpadPad.section.behavior"),
            systemImage: "slider.horizontal.3",
            accentColor: .cyan
        ) {
            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("trackpadPad.sliderMode"))
                    .font(.system(size: 12.5, weight: .medium))

                Picker("", selection: $appState.settings.trackpadPadConfig.sliderMode) {
                    ForEach(TrackpadSliderMode.allCases) { mode in
                        Text(mode.localizedLabel()).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            Toggle(appState.localized("trackpadPad.showHUD"), isOn: $appState.settings.trackpadPadConfig.showHUD)
                .font(.system(size: 12.5, weight: .medium))

            Toggle(appState.localized("trackpadPad.hapticDetents"), isOn: $appState.settings.trackpadPadConfig.hapticDetentsEnabled)
                .font(.system(size: 12.5, weight: .medium))

            sliderRow(
                title: appState.localized("trackpadPad.hudOpacity"),
                value: $appState.settings.trackpadPadConfig.hudOpacity,
                range: 0.4...1.0
            )

            sliderRow(
                title: appState.localized("trackpadPad.gestureConfidence"),
                value: $appState.settings.trackpadPadConfig.gestureMinConfidence,
                range: 0.5...0.95
            )
        }
    }

    private func sliderRow(title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Slider(value: value, in: range)
                .frame(width: 190)
            Text("\(Int((value.wrappedValue * 100.0).rounded()))%")
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .frame(width: 40, alignment: .trailing)
        }
    }
}
