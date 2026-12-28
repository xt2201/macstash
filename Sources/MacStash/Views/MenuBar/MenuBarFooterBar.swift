import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct MenuBarFooterBar: View {
    @ObservedObject var appState: AppState
    public var onOpenSettings: () -> Void
    public var onOpenGuide: () -> Void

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
        HStack(spacing: 8) {
            MenuBarActionPill(
                icon: "arrow.triangle.2.circlepath",
                title: appState.localized("menubar.checkForUpdates"),
                shortcut: nil,
                restTint: .secondary,
                hoverTint: .primary
            ) {
                appState.updater.checkForUpdates(silent: false)
            }

            Spacer(minLength: 4)

            MenuBarActionPill(
                icon: "power",
                title: appState.localized("menubar.quitShort"),
                shortcut: "⌘Q",
                restTint: .secondary,
                hoverTint: .red
            ) {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

private struct MenuBarActionPill: View {
    @Environment(\.colorScheme) private var colorScheme
    let icon: String
    let title: String
    let shortcut: String?
    let restTint: Color
    let hoverTint: Color
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        let activeTint = isHovered ? hoverTint : restTint
        Button(action: action) {
            HStack(spacing: 5.5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(activeTint)

                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(activeTint)
                    .lineLimit(1)

                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 9.5, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary.opacity(0.8))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(
                Capsule(style: .continuous)
                    .fill(isHovered ? DSSurface.pillChipFill(for: colorScheme) : Color.clear)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isHovered ? DSBorder.subtle(for: colorScheme) : Color.clear, lineWidth: 0.6)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
