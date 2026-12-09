import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct MenuBarExtraView: View {
    @ObservedObject var appState: AppState
    public var onOpenSettings: () -> Void
    public var onOpenGuide: () -> Void
    public var onDismissPopover: () -> Void
    public var onContentSizeChanged: () -> Void

    public init(
        appState: AppState,
        onOpenSettings: @escaping () -> Void,
        onOpenGuide: @escaping () -> Void = {},
        onDismissPopover: @escaping () -> Void = {},
        onContentSizeChanged: @escaping () -> Void = {}
    ) {
        self.appState = appState
        self.onOpenSettings = onOpenSettings
        self.onOpenGuide = onOpenGuide
        self.onDismissPopover = onDismissPopover
        self.onContentSizeChanged = onContentSizeChanged
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 1. Header Strip
            MenuBarHeaderAndContextCard(
                appState: appState,
                onOpenSettings: onOpenSettings,
                onOpenGuide: onOpenGuide
            )

            // 2. Now Playing Mini-Card (when media is active)
            MenuBarNowPlayingCard(appState: appState)

            // 3. Hardware Control Card (Audio, Displays with maxHeight: 165, Keyboard)
            MenuBarHardwareCard(appState: appState)

            // 5. Modular Quick Utilities Grid
            MenuBarModulesGrid(
                appState: appState,
                onDismissPopover: onDismissPopover,
                onContentSizeChanged: onContentSizeChanged
            )

            Divider()
                .opacity(0.6)

            // 6. Footer Actions (Updates, Guide, Settings, Quit)
            MenuBarFooterBar(
                appState: appState,
                onOpenSettings: onOpenSettings,
                onOpenGuide: onOpenGuide
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(width: 328)
        .macStashTheme(appState.resolvedColorScheme)
        .onAppear {
            appState.refreshHardwareAsync()
        }
    }
}
