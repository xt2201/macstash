import SwiftUI
import AppKit
import UniformTypeIdentifiers
import MacStashCore
import MacStashDesignSystem

public struct RadialLauncherTab: View {
    @ObservedObject var appState: AppState
    @ObservedObject private var launcher = RadialLauncherManager.shared
    @State private var isDropTargeted: Bool = false
    @State private var statusMessage: String? = nil

    public init(appState: AppState) {
        self.appState = appState
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            previewCard
            triggerAndBehaviorCard
            geometryCard
            paletteCard
        }
    }

    // MARK: - 1. Live Wheel Preview

    private var previewCard: some View {
        SettingsCard(
            title: appState.localized("launcher.section.preview"),
            systemImage: "circle.grid.hex.fill",
            accentColor: .mint
        ) {
            let items = launcher.config.items
            let previewRadius: CGFloat = 86.0
            let previewRing: CGFloat = 58.0
            let previewIcon: CGFloat = max(20.0, launcher.config.iconSizePoints * 0.65)

            HStack(spacing: 20) {
                Spacer()
                ZStack {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: previewRadius * 2, height: previewRadius * 2)
                        .overlay(
                            Circle()
                                .strokeBorder(Color.mint.opacity(0.45), lineWidth: 1.0)
                        )

                    Circle()
                        .fill(Color.primary.opacity(0.08))
                        .frame(width: launcher.config.deadZoneRadiusPoints * 1.15, height: launcher.config.deadZoneRadiusPoints * 1.15)

                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        let offset = RadialWheelGeometry.slotCenter(index: index, count: items.count, ringRadius: previewRing)
                        Image(nsImage: launcher.icon(for: item))
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: previewIcon, height: previewIcon)
                            .clipShape(RoundedRectangle(cornerRadius: previewIcon * 0.22, style: .continuous))
                            .offset(x: offset.x, y: offset.y)
                    }
                }
                .frame(width: previewRadius * 2 + 16, height: previewRadius * 2 + 16)
                Spacer()
            }
        }
    }

    // MARK: - 2. Trigger & Behavior

    private var triggerAndBehaviorCard: some View {
        SettingsCard(
            title: appState.localized("launcher.section.trigger"),
            systemImage: "bolt.circle.fill",
            accentColor: .blue
        ) {
            Toggle(appState.localized("launcher.enableToggle"), isOn: $appState.settings.isRadialLauncherEnabled)
                .font(.system(size: 12.5, weight: .medium))

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("launcher.placement"))
                    .font(.system(size: 12.5, weight: .medium))
                Picker("", selection: $launcher.config.placement) {
                    Text(appState.localized("launcher.placement.cursor")).tag(RadialLauncherPlacement.cursor)
                    Text(appState.localized("launcher.placement.center")).tag(RadialLauncherPlacement.screenCenter)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("launcher.triggerStyle"))
                    .font(.system(size: 12.5, weight: .medium))
                Picker("", selection: $launcher.config.triggerStyle) {
                    Text(appState.localized("launcher.trigger.toggle")).tag(RadialLauncherTriggerStyle.toggle)
                    Text(appState.localized("launcher.trigger.hold")).tag(RadialLauncherTriggerStyle.holdAndRelease)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(appState.localized("launcher.defaultMode"))
                    .font(.system(size: 12.5, weight: .medium))
                Picker("", selection: $launcher.config.defaultMode) {
                    Text(appState.localized("launcher.mode.palette")).tag(RadialLauncherMode.customPalette)
                    Text(appState.localized("launcher.mode.running")).tag(RadialLauncherMode.runningApps)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Divider()

            Toggle(appState.localized("launcher.showRunningDots"), isOn: $launcher.config.showRunningIndicators)
                .font(.system(size: 12.5, weight: .medium))
            Toggle(appState.localized("launcher.showLabels"), isOn: $launcher.config.showLabelsOnHover)
                .font(.system(size: 12.5, weight: .medium))
            Toggle(appState.localized("launcher.hideAfterLaunch"), isOn: $launcher.config.hideAfterLaunch)
                .font(.system(size: 12.5, weight: .medium))
        }
    }

    // MARK: - 3. Wheel Geometry

    private var geometryCard: some View {
        SettingsCard(
            title: appState.localized("launcher.section.geometry"),
            systemImage: "ruler.fill",
            accentColor: .purple
        ) {
            sliderRow(
                title: appState.localized("launcher.wheelRadius"),
                value: $launcher.config.wheelRadiusPoints,
                range: Defaults.RadialLauncher.minWheelRadiusPoints...Defaults.RadialLauncher.maxWheelRadiusPoints
            )
            sliderRow(
                title: appState.localized("launcher.iconSize"),
                value: $launcher.config.iconSizePoints,
                range: Defaults.RadialLauncher.minIconSizePoints...Defaults.RadialLauncher.maxIconSizePoints
            )
            sliderRow(
                title: appState.localized("launcher.deadZone"),
                value: $launcher.config.deadZoneRadiusPoints,
                range: Defaults.RadialLauncher.minDeadZoneRadiusPoints...Defaults.RadialLauncher.maxDeadZoneRadiusPoints
            )
        }
    }

    private func sliderRow(title: String, value: Binding<CGFloat>, range: ClosedRange<CGFloat>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Spacer()
                Text("\(Int(round(value.wrappedValue))) pt")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: range, step: 2)
        }
    }

    // MARK: - 4. Custom App Palette

    private var paletteCard: some View {
        SettingsCard(
            title: appState.localized("launcher.section.palette"),
            systemImage: "square.grid.2x2.fill",
            accentColor: .orange
        ) {
            HStack(spacing: 8) {
                Menu(appState.localized("launcher.addApp")) {
                    let running = AppPickerHelper.runningUserApps()
                    ForEach(running) { entry in
                        Button(entry.name) {
                            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleIdentifier) {
                                launcher.addURLs([url])
                            }
                        }
                    }
                    Divider()
                    Button(appState.localized("corners.browseApp")) {
                        AppPickerHelper.browseForApplication { picked in
                            if let picked,
                               let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: picked.bundleIdentifier) {
                                launcher.addURLs([url])
                            }
                        }
                    }
                }
                .controlSize(.small)

                Button(appState.localized("launcher.addFileOrFolder")) {
                    pickFileOrFolder()
                }
                .controlSize(.small)

                Spacer()

                Button(appState.localized("launcher.resetDefaults")) {
                    launcher.resetPaletteToDefaults()
                }
                .controlSize(.small)
            }

            // Dropzone
            HStack {
                Image(systemName: "arrow.down.doc.fill")
                    .foregroundColor(.secondary)
                Text(appState.localized("launcher.dropHint"))
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 3]))
                    .foregroundColor(isDropTargeted ? .mint : .secondary.opacity(0.35))
            )
            .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                handleDrop(providers: providers)
            }

            // Item rows
            ForEach(Array(launcher.config.items.enumerated()), id: \.element.id) { index, item in
                itemRow(index: index, item: item)
            }

            Divider()

            HStack(spacing: 8) {
                Button(appState.localized("launcher.exportJSON")) {
                    exportPaletteJSON()
                }
                .controlSize(.small)

                Button(appState.localized("launcher.importJSON")) {
                    importPaletteJSON()
                }
                .controlSize(.small)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }
        }
    }

    private func itemRow(index: Int, item: RadialLauncherItem) -> some View {
        HStack(spacing: 8) {
            Image(nsImage: launcher.icon(for: item))
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))

            Text(item.displayName)
                .font(.system(size: 12.5, weight: .medium))
                .lineLimit(1)

            Spacer()

            TextField(appState.localized("launcher.keyPlaceholder"), text: Binding(
                get: { item.customShortcutKey ?? "" },
                set: { val in
                    let clean = String(val.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased()
                    if let idx = launcher.config.items.firstIndex(where: { $0.id == item.id }) {
                        launcher.config.items[idx].customShortcutKey = clean.isEmpty ? nil : clean
                    }
                }
            ))
            .textFieldStyle(.roundedBorder)
            .frame(width: 38)
            .multilineTextAlignment(.center)

            if item.kind == .app {
                Picker("", selection: Binding(
                    get: { item.launchBehavior },
                    set: { newBehavior in
                        if let idx = launcher.config.items.firstIndex(where: { $0.id == item.id }) {
                            launcher.config.items[idx].launchBehavior = newBehavior
                        }
                    }
                )) {
                    Text(appState.localized("launcher.behavior.standard")).tag(RadialLauncherBehavior.standard)
                    Text(appState.localized("launcher.behavior.hideOthers")).tag(RadialLauncherBehavior.hideOthers)
                    Text(appState.localized("launcher.behavior.toggleHide")).tag(RadialLauncherBehavior.toggleHideIfActive)
                }
                .labelsHidden()
                .frame(width: 148)
            }

            Button(action: { launcher.moveItem(id: item.id, direction: -1) }) {
                Image(systemName: "chevron.up")
            }
            .buttonStyle(.borderless)
            .disabled(index == 0)

            Button(action: { launcher.moveItem(id: item.id, direction: 1) }) {
                Image(systemName: "chevron.down")
            }
            .buttonStyle(.borderless)
            .disabled(index == launcher.config.items.count - 1)

            Button(action: { launcher.removeItem(id: item.id) }) {
                Image(systemName: "trash")
                    .foregroundColor(.red.opacity(0.8))
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 3)
    }

    private func pickFileOrFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            launcher.addURLs(panel.urls)
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        final class URLCollector: @unchecked Sendable {
            let lock = NSLock()
            var urls: [URL] = []
            func add(_ u: URL) {
                lock.lock()
                urls.append(u)
                lock.unlock()
            }
        }
        let collector = URLCollector()
        let group = DispatchGroup()
        for provider in providers {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let url { collector.add(url) }
                group.leave()
            }
        }
        group.notify(queue: .main) {
            if !collector.urls.isEmpty {
                launcher.addURLs(collector.urls)
            }
        }
        return true
    }

    private func exportPaletteJSON() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "macstash-radial-launcher.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try launcher.exportJSONData()
            try data.write(to: url, options: .atomic)
            statusMessage = appState.localized("about.exportSuccess")
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func importPaletteJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            try launcher.importJSONData(data)
            statusMessage = appState.localized("about.importSuccess")
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
