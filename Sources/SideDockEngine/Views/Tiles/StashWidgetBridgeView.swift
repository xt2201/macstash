import MacStashCore
import SideDockCore
import SideDockWidgets
import SwiftUI

extension WidgetKind {
    nonisolated var stashWidgetKindID: String? {
        switch self {
        case .stashClock: return "clock"
        case .stashPomodoro: return "pomodoro"
        case .stashFileShelf: return "fileShelf"
        case .stashClipboard: return "clipboard"
        case .stashQuickNote: return "quickNote"
        case .stashScreenshot: return "screenshot"
        case .stashColorPicker: return "colorPicker"
        case .stashUnitConverter: return "unitConverter"
        case .stashBookmarks: return "bookmarks"
        default: return nil
        }
    }

    nonisolated var isStashCustomWidget: Bool {
        stashWidgetKindID != nil
    }
}

struct StashWidgetTileContentView: View {
    let widget: WidgetTile
    let cornerRadius: CGFloat
    let renderedSpan: TileSpan
    let isWithinStack: Bool
    let isExpanded: Bool

    @Environment(\.widgetTextScale) private var textScale

    private var widgetSize: WidgetSize {
        if isExpanded {
            return .large
        }
        switch renderedSpan {
        case .one: return .small
        case .two: return .medium
        case .three, .four: return .large
        }
    }

    private var configurationData: Data? {
        guard let encoded = widget.settings["configJSON"]?.stringValue else { return nil }
        return encoded.data(using: .utf8)
    }

    private static func stableUUID(for seed: String) -> UUID {
        var bytes = [UInt8](repeating: 0, count: 16)
        let utf8 = Array(seed.utf8)
        for (i, b) in utf8.enumerated() {
            bytes[i % 16] ^= b &+ UInt8(truncatingIfNeeded: i &* 31)
        }
        bytes[6] = (bytes[6] & 0x0F) | 0x40
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private var item: WidgetItem {
        let kindID = widget.kind.stashWidgetKindID ?? widget.kind.rawValue
        let seed = "\(kindID):\(widget.title):\(isExpanded ? "expanded" : "tile")"
        return WidgetItem(
            id: Self.stableUUID(for: seed),
            widgetKind: kindID,
            size: widgetSize,
            customTitle: widget.title,
            configurationData: configurationData
        )
    }

    var body: some View {
        Group {
            if isExpanded {
                ScrollView(.vertical, showsIndicators: false) {
                    WidgetRegistry.shared.makeExpandedView(for: item)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(14)
                }
            } else {
                WidgetRegistry.shared.makeWidgetView(for: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(renderedSpan == .one ? 4 : 6)
            }
        }
        .scaleEffect(isExpanded ? 1.0 : min(1.12, max(0.85, textScale)))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isWithinStack ? Color.clear : Color.primary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct StashWidgetSettingsEditorView: View {
    let tileID: String
    let widget: WidgetTile

    @State private var clockConfig: ClockConfig
    @State private var pomodoroConfig: PomodoroConfig
    @State private var bookmarksConfig: BookmarksConfig
    @State private var newBookmarkTitle: String = ""
    @State private var newBookmarkURL: String = ""

    init(tileID: String, widget: WidgetTile) {
        self.tileID = tileID
        self.widget = widget
        let data = widget.settings["configJSON"]?.stringValue?.data(using: .utf8) ?? Data()
        _clockConfig = State(initialValue: (try? JSONDecoder().decode(ClockConfig.self, from: data)) ?? ClockConfig())
        _pomodoroConfig = State(initialValue: (try? JSONDecoder().decode(PomodoroConfig.self, from: data)) ?? PomodoroConfig())
        _bookmarksConfig = State(initialValue: (try? JSONDecoder().decode(BookmarksConfig.self, from: data)) ?? BookmarksConfig())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch widget.kind {
            case .stashClock:
                Picker(LocalizationService.shared.localized("dock.widget.style"), selection: $clockConfig.style) {
                    ForEach(ClockStyle.allCases, id: \.self) { style in
                        Text(style.rawValue.capitalized).tag(style)
                    }
                }
                .onChange(of: clockConfig) { _, updated in save(updated) }

                Toggle(LocalizationService.shared.localized("dock.widget.clock24h"), isOn: $clockConfig.is24Hour)
                    .onChange(of: clockConfig) { _, updated in save(updated) }

                Toggle(LocalizationService.shared.localized("dock.widget.showSeconds"), isOn: $clockConfig.showSeconds)
                    .onChange(of: clockConfig) { _, updated in save(updated) }

                Picker(LocalizationService.shared.localized("dock.widget.timezone"), selection: $clockConfig.timeZoneIdentifier) {
                    ForEach(commonTimeZones, id: \.self) { tz in
                        Text(tz.replacingOccurrences(of: "_", with: " ")).tag(tz)
                    }
                }
                .onChange(of: clockConfig) { _, updated in save(updated) }

            case .stashPomodoro:
                Stepper(
                    String(format: LocalizationService.shared.localized("dock.widget.focusMinutes"), pomodoroConfig.focusMinutes),
                    value: $pomodoroConfig.focusMinutes,
                    in: 5...90,
                    step: 5
                )
                    .onChange(of: pomodoroConfig) { _, updated in save(updated) }
                Stepper(
                    String(format: LocalizationService.shared.localized("dock.widget.breakMinutes"), pomodoroConfig.shortBreakMinutes),
                    value: $pomodoroConfig.shortBreakMinutes,
                    in: 1...30,
                    step: 1
                )
                    .onChange(of: pomodoroConfig) { _, updated in save(updated) }

            case .stashBookmarks:
                ForEach(bookmarksConfig.bookmarks) { item in
                    HStack {
                        Image(systemName: item.systemIcon)
                            .foregroundStyle(.secondary)
                        Text(item.title)
                            .font(.subheadline)
                        Spacer()
                        Button(role: .destructive) {
                            bookmarksConfig.bookmarks.removeAll { $0.id == item.id }
                            save(bookmarksConfig)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                }

                Divider()

                TextField(LocalizationService.shared.localized("dock.widget.bookmarkTitle"), text: $newBookmarkTitle)
                    .textFieldStyle(.roundedBorder)
                TextField(LocalizationService.shared.localized("dock.widget.bookmarkURL"), text: $newBookmarkURL)
                    .textFieldStyle(.roundedBorder)
                Button(LocalizationService.shared.localized("dock.widget.addBookmark")) {
                    let cleanTitle = newBookmarkTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    var cleanURL = newBookmarkURL.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanTitle.isEmpty, !cleanURL.isEmpty else { return }
                    if !cleanURL.contains("://") {
                        cleanURL = "https://\(cleanURL)"
                    }
                    bookmarksConfig.bookmarks.append(BookmarkItem(title: cleanTitle, urlString: cleanURL, systemIcon: "globe"))
                    save(bookmarksConfig)
                    newBookmarkTitle = ""
                    newBookmarkURL = ""
                }
                .buttonStyle(.bordered)
                .disabled(newBookmarkTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                          newBookmarkURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            default:
                EmptyView()
            }
        }
    }

    private var commonTimeZones: [String] {
        var zones = [
            TimeZone.current.identifier,
            "UTC",
            "America/New_York",
            "America/Los_Angeles",
            "Europe/London",
            "Europe/Berlin",
            "Asia/Tokyo",
            "Asia/Ho_Chi_Minh",
            "Asia/Singapore",
            "Australia/Sydney"
        ]
        var seen = Set<String>()
        zones = zones.filter { seen.insert($0).inserted }
        return zones
    }

    private func save<T: Encodable>(_ value: T) {
        guard let data = try? JSONEncoder().encode(value),
              let str = String(data: data, encoding: .utf8) else {
            return
        }
        TileStore.shared.setWidgetSetting(tileID: tileID, key: "configJSON", value: .string(str))
    }
}
