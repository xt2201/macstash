import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

struct TrackpadPadProfileEditorSection: View {
    @ObservedObject var appState: AppState
    @Binding var selectedProfileID: UUID

    private var profiles: [TrackpadPadProfile] {
        appState.settings.trackpadPadConfig.profiles
    }

    private var selectedIndex: Int? {
        profiles.firstIndex(where: { $0.id == selectedProfileID })
    }

    var body: some View {
        SettingsCard(
            title: appState.localized("trackpadPad.profiles.title"),
            systemImage: "square.grid.3x2.fill",
            accentColor: .teal
        ) {
            HStack(spacing: 8) {
                Picker("", selection: $selectedProfileID) {
                    ForEach(profiles) { profile in
                        let suffix = profile.bundleIdentifier.map { " (\($0))" } ?? ""
                        Text("\(profile.name)\(suffix)").tag(profile.id)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 260)

                Menu {
                    ForEach([TrackpadPadPresetKind.general, .coding, .media, .meeting]) { preset in
                        Button(preset.localizedLabel()) {
                            addPresetProfile(preset)
                        }
                    }
                    Divider()
                    Button(appState.localized("trackpadPad.profiles.attachApp")) {
                        attachProfileToApp()
                    }
                } label: {
                    Label(appState.localized("trackpadPad.profiles.add"), systemImage: "plus")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer()

                if let idx = selectedIndex, profiles[idx].bundleIdentifier != nil {
                    Button(role: .destructive) {
                        appState.settings.trackpadPadConfig.profiles.remove(at: idx)
                        if let first = appState.settings.trackpadPadConfig.profiles.first {
                            selectedProfileID = first.id
                        }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .buttonStyle(.borderless)
                }
            }

            if let idx = selectedIndex {
                let profileBinding = Binding<TrackpadPadProfile>(
                    get: { appState.settings.trackpadPadConfig.profiles[idx] },
                    set: { appState.settings.trackpadPadConfig.profiles[idx] = $0 }
                )

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    Text(appState.localized("trackpadPad.profiles.topButtons"))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.secondary)

                    ForEach(profileBinding.topButtons.indices, id: \.self) { btnIdx in
                        let btnBinding = Binding<TrackpadPadButtonSlot>(
                            get: { appState.settings.trackpadPadConfig.profiles[idx].topButtons[btnIdx] },
                            set: { appState.settings.trackpadPadConfig.profiles[idx].topButtons[btnIdx] = $0 }
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            TrackpadPadActionPicker(
                                label: "\(appState.localized("trackpadPad.profiles.button")) \(btnIdx + 1)",
                                action: Binding(
                                    get: { btnBinding.wrappedValue.action },
                                    set: { newAction in
                                        var slot = btnBinding.wrappedValue
                                        slot.action = newAction
                                        slot.symbolName = newAction.defaultSymbolName
                                        slot.title = newAction.shortDisplayName()
                                        btnBinding.wrappedValue = slot
                                    }
                                ),
                                localize: appState.localized
                            )
                        }
                        if btnIdx < profileBinding.topButtons.count - 1 {
                            Divider().opacity(0.45)
                        }
                    }
                }

                Divider()

                HStack {
                    Text(appState.localized("trackpadPad.profiles.leftSlider"))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Picker("", selection: profileBinding.leftSliderAction) {
                        Text(ControlAction.brightness.localizedDisplayName()).tag(ControlAction.brightness)
                        Text(ControlAction.volume.localizedDisplayName()).tag(ControlAction.volume)
                        Text(ControlAction.keyboardBrightness.localizedDisplayName()).tag(ControlAction.keyboardBrightness)
                        Text(ControlAction.none.localizedDisplayName()).tag(ControlAction.none)
                    }
                    .pickerStyle(.menu)
                    .frame(minWidth: 165, maxWidth: 220)
                }

                HStack {
                    Text(appState.localized("trackpadPad.profiles.rightSlider"))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Picker("", selection: profileBinding.rightSliderAction) {
                        Text(ControlAction.volume.localizedDisplayName()).tag(ControlAction.volume)
                        Text(ControlAction.brightness.localizedDisplayName()).tag(ControlAction.brightness)
                        Text(ControlAction.keyboardBrightness.localizedDisplayName()).tag(ControlAction.keyboardBrightness)
                        Text(ControlAction.none.localizedDisplayName()).tag(ControlAction.none)
                    }
                    .pickerStyle(.menu)
                    .frame(minWidth: 165, maxWidth: 220)
                }

                HStack {
                    Text(appState.localized("trackpadPad.profiles.bottomBar"))
                        .font(.system(size: 12, weight: .medium))
                    Spacer()
                    Picker("", selection: profileBinding.bottomBarAction) {
                        ForEach(TrackpadBottomBarAction.allCases) { item in
                            Label(item.localizedLabel(), systemImage: item.systemImageName).tag(item)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(minWidth: 165, maxWidth: 220)
                }
            }
        }
    }

    private func addPresetProfile(_ preset: TrackpadPadPresetKind) {
        let p = TrackpadPadProfile.preset(preset)
        appState.settings.trackpadPadConfig.profiles.append(p)
        selectedProfileID = p.id
    }

    private func attachProfileToApp() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK,
           let url = panel.url,
           let bundle = Bundle(url: url),
           let bundleID = bundle.bundleIdentifier {
            let name = url.deletingPathExtension().lastPathComponent
            let p = TrackpadPadProfile.preset(.custom, name: name, bundleIdentifier: bundleID)
            appState.settings.trackpadPadConfig.profiles.append(p)
            selectedProfileID = p.id
        }
    }
}
