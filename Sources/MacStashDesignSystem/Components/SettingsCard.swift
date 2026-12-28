import SwiftUI
import AppKit

/// Calm Pro-macOS grouped inset card with tinted glyph badge and hairline optical borders.
public struct SettingsCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    public let title: String
    public let systemImage: String
    public let accentColor: Color
    public let trailingText: String?
    public let content: () -> Content

    public init(
        title: String,
        systemImage: String,
        accentColor: Color = .accentColor,
        trailingText: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.accentColor = accentColor
        self.trailingText = trailingText
        self.content = content
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(accentColor)
                    .frame(width: 22, height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .fill(accentColor.opacity(colorScheme == .dark ? 0.16 : 0.12))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .strokeBorder(accentColor.opacity(0.24), lineWidth: 0.7)
                    )

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.primary)

                Spacer()

                if let trailingText {
                    Text(trailingText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(DSSurface.pillChipFill(for: colorScheme))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(DSBorder.subtle(for: colorScheme), lineWidth: 0.6)
                        )
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(DSSurface.cardFill(for: colorScheme))
            )
            .overlay(
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(DSBorder.hairline(for: colorScheme), lineWidth: 0.75)

                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: DSBorder.specularTop(for: colorScheme), location: 0.0),
                                    .init(color: Color.clear, location: 0.22)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.5
                        )
                }
            )
        }
    }
}
