//
//  ChoiceRow.swift
//  Scaffold
//

import SwiftUI

/// The usual content of a ``ChoiceList`` row: an optional symbol and a title. The list draws
/// the border, fill and selection glyph, so a row that needs more is any other view passed
/// to the list instead.
struct ChoiceRow: View {
    @Environment(\.theme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let title: Text
    private let systemImage: String?

    init(_ title: Text, systemImage: String? = nil) {
        self.title = title
        self.systemImage = systemImage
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

            title
                .font(theme.font.body)
                .foregroundStyle(theme.color.textPrimary)
        }
        .multilineTextAlignment(.leading)
    }
}

// MARK: - Previews

// Preview copy is `Text(verbatim:)` so it stays out of the string catalog.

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

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.lg) {
            ChoiceRow(Text(verbatim: "Every morning"))

            ChoiceRow(Text(verbatim: "Every morning"), systemImage: "sunrise")
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color.surface)
    }
}
