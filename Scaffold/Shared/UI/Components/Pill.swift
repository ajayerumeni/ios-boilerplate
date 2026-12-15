//
//  Pill.swift
//  Scaffold
//

import SwiftUI

/// A small capsule label: "Recommended", "Free trial", "Save 40%". Information, not a
/// control, so it takes no action and no identifier.
struct Pill: View {
    @Environment(\.theme) private var theme

    private let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(theme.font.caption)
            .foregroundStyle(theme.color.accent)
            .padding(.horizontal, theme.spacing.sm)
            .padding(.vertical, theme.spacing.xs)
            .background(theme.color.accentMuted, in: .capsule)
    }
}

// MARK: - Previews

#Preview("Pill") {
    PillPreview()
}

#Preview("Pill — dark") {
    PillPreview()
        .preferredColorScheme(.dark)
}

#Preview("Pill — large type") {
    PillPreview()
        .dynamicTypeSize(.accessibility3)
}

private struct PillPreview: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: theme.spacing.md) {
            Pill("Recommended")
            Pill("Free trial")
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color.surface)
    }
}
