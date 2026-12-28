import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct MenuBarHeaderAndContextCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    public var onOpenSettings: () -> Void
    public var onOpenGuide: () -> Void

    @State private var isGuideHovered: Bool = false
    @State private var isSettingsHovered: Bool = false

    public init(
        appState: AppState,
        onOpenSettings: @escaping () -> Void,
        onOpenGuide: @escaping () -> Void
    ) {
        self.appState = appState
        self.onOpenSettings = onOpenSettings
        self.onOpenGuide = onOpenGuide
    }

    public var body: some View {
        // Calm Pro-macOS Header Strip
        HStack(spacing: 8) {
            StashBrandLogoView(size: 22)

            HStack(spacing: 6) {
                Text("MacStash")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.primary)

                HStack(spacing: 4) {
                    Circle()
                        .fill(appState.isEnabled ? Color.green : Color.orange)
                        .frame(width: 5.5, height: 5.5)

                    Text(appState.isEnabled ? appState.localized("settings.statusActive") : appState.localized("settings.statusPaused"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(appState.isEnabled ? .green : .orange)
                }
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(
                    Capsule(style: .continuous)
                        .fill((appState.isEnabled ? Color.green : Color.orange).opacity(colorScheme == .dark ? 0.14 : 0.11))
                )
            }

            Spacer()

            Button(action: onOpenGuide) {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(isGuideHovered ? .primary : .secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(isGuideHovered ? DSSurface.pillChipFill(for: colorScheme) : Color.clear)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(isGuideHovered ? DSBorder.subtle(for: colorScheme) : Color.clear, lineWidth: 0.6)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { isGuideHovered = $0 }
            .help(appState.localized("menubar.userGuide"))
            .accessibilityLabel(appState.localized("menubar.userGuide"))

            Button(action: onOpenSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(isSettingsHovered ? .primary : .secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(isSettingsHovered ? DSSurface.pillChipFill(for: colorScheme) : Color.clear)
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(isSettingsHovered ? DSBorder.subtle(for: colorScheme) : Color.clear, lineWidth: 0.6)
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { isSettingsHovered = $0 }
            .help(appState.localized("menubar.quickSettings"))
            .accessibilityLabel(appState.localized("menubar.quickSettings"))

            Toggle("", isOn: $appState.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
                .accessibilityLabel(appState.localized("settings.enableHotCorners"))
        }
    }
}
