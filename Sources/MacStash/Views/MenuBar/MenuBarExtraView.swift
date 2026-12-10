import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

private struct PopoverContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 {
            value = next
        }
    }
}

public struct MenuBarExtraView: View {
    @ObservedObject var appState: AppState
    public var onOpenSettings: () -> Void
    public var onOpenGuide: () -> Void
    public var onDismissPopover: () -> Void
    public var onContentSizeChanged: (CGFloat) -> Void

    @State private var measuredContentHeight: CGFloat = 480

    public init(
        appState: AppState,
        onOpenSettings: @escaping () -> Void,
        onOpenGuide: @escaping () -> Void = {},
        onDismissPopover: @escaping () -> Void = {},
        onContentSizeChanged: @escaping (CGFloat) -> Void = { _ in }
    ) {
        self.appState = appState
        self.onOpenSettings = onOpenSettings
        self.onOpenGuide = onOpenGuide
        self.onDismissPopover = onDismissPopover
        self.onContentSizeChanged = onContentSizeChanged
    }

    private var maxPopoverHeight: CGFloat {
        let screen = NSApp.keyWindow?.screen ?? NSScreen.main ?? NSScreen.screens.first
        return max(240, (screen?.visibleFrame.height ?? 800) - 56)
    }

    public var body: some View {
        let targetHeight = min(max(120, ceil(measuredContentHeight)), maxPopoverHeight)

        ScrollView(.vertical, showsIndicators: measuredContentHeight > maxPopoverHeight) {
            VStack(alignment: .leading, spacing: 10) {
                // 1. Header Strip
                MenuBarHeaderAndContextCard(
                    appState: appState,
                    onOpenSettings: onOpenSettings,
                    onOpenGuide: onOpenGuide
                )

                // 2. Now Playing Mini-Card (when media is active)
                MenuBarNowPlayingCard(appState: appState)

                // 3. Hardware Control Card (Audio, Displays, Keyboard)
                MenuBarHardwareCard(appState: appState)

                // 4. Modular Quick Utilities Grid & Inline Keep Awake Drawer
                MenuBarModulesGrid(
                    appState: appState,
                    onDismissPopover: onDismissPopover,
                    onContentSizeChanged: {
                        onContentSizeChanged(measuredContentHeight)
                    }
                )

                Divider()
                    .opacity(0.6)

                // 5. Footer Actions (Updates, Guide, Settings, Quit)
                MenuBarFooterBar(
                    appState: appState,
                    onOpenSettings: onOpenSettings,
                    onOpenGuide: onOpenGuide
                )
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .frame(width: 328, alignment: .topLeading)
            .fixedSize(horizontal: false, vertical: true)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .preference(key: PopoverContentHeightKey.self, value: proxy.size.height)
                }
            )
        }
        .frame(width: 328, height: targetHeight, alignment: .top)
        .onPreferenceChange(PopoverContentHeightKey.self) { newHeight in
            guard newHeight > 40, abs(newHeight - measuredContentHeight) > 0.5 else { return }
            measuredContentHeight = newHeight
            onContentSizeChanged(newHeight)
        }
        .macStashTheme(appState.resolvedColorScheme)
        .onAppear {
            appState.refreshHardwareAsync()
        }
    }
}
