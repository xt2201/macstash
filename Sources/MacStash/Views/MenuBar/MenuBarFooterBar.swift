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
                tint: .primary
            ) {
                appState.updater.checkForUpdates(silent: false)
            }

            Spacer(minLength: 4)

            MenuBarActionPill(
                icon: "power",
                title: appState.localized("menubar.quitShort"),
                shortcut: "⌘Q",
                tint: .red
            ) {
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

private struct MenuBarActionPill: View {
    let icon: String
    let title: String
    let shortcut: String?
    let tint: Color
    let action: () -> Void

    @State private var isHovered: Bool = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(tint)

                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(tint)
                    .lineLimit(1)

                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.08) : Color.primary.opacity(0.04))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
