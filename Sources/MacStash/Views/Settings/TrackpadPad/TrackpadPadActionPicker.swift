import SwiftUI
import AppKit
import MacStashCore

struct TrackpadPadActionPicker: View {
    let label: String
    @Binding var action: TrackpadPadAction
    let localize: (String) -> String

    private var actionKindBinding: Binding<String> {
        Binding(
            get: { action.kindIdentifier },
            set: { newKind in
                if newKind != action.kindIdentifier {
                    action = TrackpadPadAction.defaultAction(forKind: newKind)
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                Spacer()
                Picker("", selection: actionKindBinding) {
                    ForEach(TrackpadPadAction.simpleActionCases, id: \.kindIdentifier) { item in
                        Label(item.shortDisplayName(), systemImage: item.defaultSymbolName)
                            .tag(item.kindIdentifier)
                    }
                    Divider()
                    Label(localize("trackpadPad.action.launchApp"), systemImage: "app.badge.fill")
                        .tag("launchApp")
                    Label(localize("trackpadPad.action.openPathOrURL"), systemImage: "link")
                        .tag("openPathOrURL")
                    Label(localize("trackpadPad.action.sendKeyChord"), systemImage: "command")
                        .tag("sendKeyChord")
                }
                .pickerStyle(.menu)
                .frame(minWidth: 165, maxWidth: 220)
            }

            parameterFields
        }
    }

    @ViewBuilder
    private var parameterFields: some View {
        switch action {
        case .launchApp(let bundleID, let appName):
            HStack(spacing: 8) {
                TextField(
                    localize("trackpadPad.action.bundleIdPlaceholder"),
                    text: Binding(
                        get: { bundleID },
                        set: { action = .launchApp(bundleID: $0, appName: appName) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

                Button(localize("corners.browseApps")) {
                    chooseApp { chosenID, chosenName in
                        action = .launchApp(bundleID: chosenID, appName: chosenName)
                    }
                }
                .controlSize(.small)
            }
        case .openPathOrURL(let target, let customLabel):
            HStack(spacing: 8) {
                TextField(
                    "https://example.com or ~/Documents",
                    text: Binding(
                        get: { target },
                        set: { action = .openPathOrURL(target: $0, label: customLabel) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))

                TextField(
                    localize("trackpadPad.action.labelPlaceholder"),
                    text: Binding(
                        get: { customLabel },
                        set: { action = .openPathOrURL(target: target, label: $0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                .frame(width: 110)
            }
        case .sendKeyChord(let chord, let customLabel):
            HStack(spacing: 8) {
                TextField(
                    "Command+Shift+M",
                    text: Binding(
                        get: { chord },
                        set: { action = .sendKeyChord(chord: $0, label: customLabel) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11, design: .monospaced))

                TextField(
                    localize("trackpadPad.action.labelPlaceholder"),
                    text: Binding(
                        get: { customLabel },
                        set: { action = .sendKeyChord(chord: chord, label: $0) }
                    )
                )
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11))
                .frame(width: 110)
            }
        default:
            EmptyView()
        }
    }

    private func chooseApp(completion: @escaping (String, String) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url, let bundle = Bundle(url: url), let id = bundle.bundleIdentifier {
            let name = url.deletingPathExtension().lastPathComponent
            completion(id, name)
        }
    }
}
