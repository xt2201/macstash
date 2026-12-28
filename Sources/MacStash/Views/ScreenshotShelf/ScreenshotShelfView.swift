import SwiftUI
import AppKit
import MacStashCore
import MacStashDesignSystem

public struct ScreenshotShelfView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var appState: AppState
    @ObservedObject var manager: ScreenshotShelfManager

    public let onClose: () -> Void
    public let onLayoutChanged: (ScreenshotShelfLayoutMode) -> Void
    public let onHoverItemChanged: (ScreenshotMediaItem, Bool) -> Void
    public let onDragBegan: () -> Void
    public let onDragMoved: (NSPoint) -> Void
    public let onDragEnded: (Bool) -> Void

    private let gridColumns = Array(repeating: GridItem(.fixed(108), spacing: 8), count: 5)

    public init(
        appState: AppState,
        manager: ScreenshotShelfManager,
        onClose: @escaping () -> Void,
        onLayoutChanged: @escaping (ScreenshotShelfLayoutMode) -> Void,
        onHoverItemChanged: @escaping (ScreenshotMediaItem, Bool) -> Void,
        onDragBegan: @escaping () -> Void,
        onDragMoved: @escaping (NSPoint) -> Void,
        onDragEnded: @escaping (Bool) -> Void
    ) {
        self.appState = appState
        self.manager = manager
        self.onClose = onClose
        self.onLayoutChanged = onLayoutChanged
        self.onHoverItemChanged = onHoverItemChanged
        self.onDragBegan = onDragBegan
        self.onDragMoved = onDragMoved
        self.onDragEnded = onDragEnded
    }

    public var body: some View {
        let currentItems = manager.filteredItems
        let panelWidth = Defaults.ScreenshotShelf.filmstripWidthPoints
        let panelHeight = manager.layoutMode == .grid
            ? Defaults.ScreenshotShelf.gridHeightPoints
            : Defaults.ScreenshotShelf.filmstripHeightPoints

        ZStack(alignment: .bottom) {
            VStack(spacing: 8) {
                headerBar(itemCount: currentItems.count)
                contentBody(items: currentItems)
            }
            .padding(12)
            .frame(width: panelWidth, height: panelHeight)
            .liquidGlass(cornerRadius: 18, tint: .cyan, specularIntensity: 1.0, causticOpacity: 0.14)

            if let toast = manager.toast {
                toastPillView(for: toast)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if manager.selectedIDs.count > 1 {
                statusToastPill(
                    text: String(format: appState.localized("shelf.selectedCount"), manager.selectedIDs.count),
                    icon: "square.stack.3d.up.fill",
                    tint: .accentColor,
                    isSpinning: false
                )
                .padding(.bottom, 10)
                .transition(.opacity)
            }
        }
        .animation(
            DSMotion.spring(
                response: 0.24,
                damping: 0.86,
                speedMultiplier: appState.settings.animationSpeedMultiplier,
                respectReduceMotion: appState.settings.respectReduceMotion
            ),
            value: manager.toast
        )
        .animation(
            DSMotion.spring(
                response: 0.24,
                damping: 0.86,
                speedMultiplier: appState.settings.animationSpeedMultiplier,
                respectReduceMotion: appState.settings.respectReduceMotion
            ),
            value: manager.layoutMode
        )
        .macStashTheme(appState.resolvedColorScheme)
    }

    // MARK: - Header

    private func headerBar(itemCount: Int) -> some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(ScreenshotFilterMode.allCases) { mode in
                    filterPill(mode: mode)
                }
            }

            Spacer(minLength: 4)

            Text("\(itemCount)")
                .font(.system(size: 10.5, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.primary.opacity(0.08)))

            Menu {
                Button {
                    manager.triggerQuickCapture(mode: .area)
                } label: {
                    Label(appState.localized("shelf.action.captureArea"), systemImage: "camera.viewfinder")
                }

                Button {
                    manager.triggerQuickCapture(mode: .window)
                } label: {
                    Label(appState.localized("shelf.action.captureWindow"), systemImage: "macwindow")
                }

                Button {
                    manager.triggerQuickCapture(mode: .record)
                } label: {
                    Label(appState.localized("shelf.action.recordScreen"), systemImage: "record.circle")
                }
            } label: {
                Image(systemName: "camera.viewfinder")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(appState.localized("shelf.action.captureArea"))
            .accessibilityLabel(appState.localized("shelf.action.captureArea"))

            headerIconButton(
                systemImage: manager.layoutMode == .filmstrip ? "square.grid.2x2" : "rectangle.split.3x1",
                help: appState.localized(manager.layoutMode == .filmstrip ? "shelf.action.layoutGrid" : "shelf.action.layoutFilmstrip"),
                isActive: manager.layoutMode == .grid
            ) {
                let next: ScreenshotShelfLayoutMode = (manager.layoutMode == .filmstrip) ? .grid : .filmstrip
                manager.layoutMode = next
                onLayoutChanged(next)
            }

            headerIconButton(
                systemImage: "folder",
                help: appState.localized("shelf.action.openFolder"),
                isActive: false
            ) {
                manager.openActiveFolderInFinder()
            }

            headerIconButton(
                systemImage: manager.isPinnedOpen ? "pin.fill" : "pin",
                help: appState.localized(manager.isPinnedOpen ? "shelf.action.unpinShelf" : "shelf.action.pinShelf"),
                isActive: manager.isPinnedOpen
            ) {
                manager.isPinnedOpen.toggle()
            }

            headerIconButton(
                systemImage: "xmark",
                help: appState.localized("shelf.action.close"),
                isActive: false
            ) {
                onClose()
            }
        }
        .frame(height: 28)
    }

    private func filterPill(mode: ScreenshotFilterMode) -> some View {
        let isSelected = manager.filterMode == mode
        let titleKey: String
        switch mode {
        case .all: titleKey = "shelf.filter.all"
        case .images: titleKey = "shelf.filter.images"
        case .videos: titleKey = "shelf.filter.videos"
        case .pinned: titleKey = "shelf.filter.pinned"
        }

        return Button {
            manager.filterMode = mode
            manager.focusedIndex = manager.filteredItems.isEmpty ? nil : 0
        } label: {
            Text(appState.localized(titleKey))
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundColor(isSelected ? .white : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.accentColor : DSSurface.pillChipFill(for: colorScheme))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? Color.clear : DSBorder.subtle(for: colorScheme), lineWidth: 0.6)
                )
        }
        .buttonStyle(.plain)
    }

    private func headerIconButton(
        systemImage: String,
        help: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isActive ? .white : .secondary)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isActive ? Color.accentColor : DSSurface.pillChipFill(for: colorScheme))
                )
                .overlay(
                    Circle()
                        .strokeBorder(isActive ? Color.clear : DSBorder.subtle(for: colorScheme), lineWidth: 0.6)
                )
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }

    // MARK: - Content

    @ViewBuilder
    private func contentBody(items: [ScreenshotMediaItem]) -> some View {
        switch manager.accessState {
        case .permissionDenied:
            statusBanner(
                icon: "lock.shield.fill",
                tint: .orange,
                title: appState.localized("shelf.permission.title"),
                subtitle: appState.localized("shelf.permission.subtitle"),
                primaryTitle: appState.localized("shelf.permission.openPrivacy"),
                primaryAction: { manager.openFilesAndFoldersPrivacySettings() },
                secondaryTitle: appState.localized("shelf.permission.chooseFolder"),
                secondaryAction: { manager.chooseCustomFolder() }
            )
        case .folderMissing:
            statusBanner(
                icon: "folder.badge.questionmark",
                tint: .red,
                title: appState.localized("shelf.folderMissing.title"),
                subtitle: appState.localized("shelf.folderMissing.subtitle"),
                primaryTitle: appState.localized("shelf.permission.chooseFolder"),
                primaryAction: { manager.chooseCustomFolder() },
                secondaryTitle: appState.localized("shelf.settings.resetSystem"),
                secondaryAction: { manager.resetToSystemFolder() }
            )
        case .idle, .ready:
            if items.isEmpty {
                emptyStateView
            } else if manager.layoutMode == .filmstrip {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 8) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                tileView(for: item, index: index)
                                    .id(item.id)
                            }
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 2)
                    }
                    .onChange(of: manager.focusedIndex) { _, newIdx in
                        if let newIdx, items.indices.contains(newIdx) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                proxy.scrollTo(items[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: true) {
                        LazyVGrid(columns: gridColumns, spacing: 8) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                tileView(for: item, index: index)
                                    .id(item.id)
                            }
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 2)
                    }
                    .onChange(of: manager.focusedIndex) { _, newIdx in
                        if let newIdx, items.indices.contains(newIdx) {
                            withAnimation(.easeOut(duration: 0.16)) {
                                proxy.scrollTo(items[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    private func tileView(for item: ScreenshotMediaItem, index: Int) -> some View {
        ScreenshotItemTileView(
            manager: manager,
            appState: appState,
            item: item,
            index: index,
            isSelected: manager.selectedIDs.contains(item.id),
            isFocused: manager.focusedIndex == index,
            isPinned: manager.isPinned(item),
            onHoverChanged: onHoverItemChanged,
            onDragBegan: onDragBegan,
            onDragMoved: onDragMoved,
            onDragEnded: onDragEnded
        )
    }

    private var emptyStateView: some View {
        HStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(.cyan)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.cyan.opacity(0.12)))

            VStack(alignment: .leading, spacing: 3) {
                Text(appState.localized("shelf.empty.title"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)
                Text(appState.localized("shelf.empty.subtitle"))
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Button {
                manager.triggerQuickCapture(mode: .area)
            } label: {
                Label(appState.localized("shelf.action.captureArea"), systemImage: "camera.viewfinder")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
    }

    private func statusBanner(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        primaryTitle: String,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String,
        secondaryAction: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(tint)
                .frame(width: 42, height: 42)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(tint.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 5) {
                Button(primaryTitle, action: primaryAction)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)

                Button(secondaryTitle, action: secondaryAction)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 6)
    }

    @ViewBuilder
    private func toastPillView(for toast: ScreenshotShelfManager.ShelfToast) -> some View {
        switch toast.style {
        case .processing:
            statusToastPill(text: toast.message, icon: "text.viewfinder", tint: .cyan, isSpinning: true)
        case .success:
            statusToastPill(text: toast.message, icon: "checkmark.circle.fill", tint: .green, isSpinning: false)
        case .warning:
            statusToastPill(text: toast.message, icon: "exclamationmark.triangle.fill", tint: .orange, isSpinning: false)
        case .error:
            statusToastPill(text: toast.message, icon: "xmark.octagon.fill", tint: .red, isSpinning: false)
        }
    }

    private func statusToastPill(text: String, icon: String, tint: Color, isSpinning: Bool) -> some View {
        HStack(spacing: 6) {
            if isSpinning {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(tint)
            }
            Text(text)
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(.primary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .frame(maxWidth: Defaults.ScreenshotShelf.filmstripWidthPoints - 36)
        .liquidGlass(cornerRadius: 14, tint: tint, specularIntensity: 0.9, causticOpacity: 0.16)
        .allowsHitTesting(false)
    }
}
