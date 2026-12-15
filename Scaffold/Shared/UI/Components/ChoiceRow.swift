//
//  ChoiceRow.swift
//  Scaffold
//

import SwiftUI

/// The usual content of a ``ChoiceList`` row: an optional symbol, a title, an optional
/// subtitle and an optional ``Pill``. The list draws the border, fill and selection glyph,
/// so a row that needs a different shape is any other view passed to the list instead.
struct ChoiceRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let title: LocalizedStringKey
    private let subtitle: LocalizedStringKey?
    private let systemImage: String?
    private let badge: LocalizedStringKey?

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        systemImage: String? = nil,
        badge: LocalizedStringKey? = nil,
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.badge = badge
    }

    var body: some View {
        // At the accessibility sizes a symbol beside the text leaves the title a few
        // characters a line, so the symbol moves above it.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.sm))
            : AnyLayout(HStackLayout(spacing: theme.spacing.md))

        layout {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(theme.font.sectionTitle)
                    .foregroundStyle(theme.color.accent)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text(title)
                    .font(theme.font.body)
                    .foregroundStyle(theme.color.textPrimary)

                if let subtitle {
                    Text(subtitle)
                        .font(theme.font.caption)
                        .foregroundStyle(theme.color.textSecondary)
                }

                if let badge {
                    Pill(badge)
                        .padding(.top, theme.spacing.xs)
                }
            }
        }
        .multilineTextAlignment(.leading)
    }
}

// MARK: - Previews

// Preview copy goes through `String` so it stays out of the string catalog.

#Preview("Choice row") {
    ChoiceRowPreview()
}

#Preview("Choice row — dark") {
    ChoiceRowPreview()
        .preferredColorScheme(.dark)
}

#Preview("Choice row — large type") {
    ChoiceRowPreview()
        .dynamicTypeSize(.accessibility3)
}

private struct ChoiceRowPreview: View {
    @Environment(\.theme) private var theme

    private let title = "Every morning"
    private let subtitle = "A short reminder before the day starts."
    private let badge = "Popular"

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.lg) {
            ChoiceRow(LocalizedStringKey(title))

            ChoiceRow(
                LocalizedStringKey(title),
                subtitle: LocalizedStringKey(subtitle),
                systemImage: "sunrise",
                badge: LocalizedStringKey(badge),
            )
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color.surface)
    }
}
