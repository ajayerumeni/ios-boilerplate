//
//  StatusMessage.swift
//  Scaffold
//

import SwiftUI

/// Every state that is not the content: empty, failed, locked, unavailable. An icon, a
/// title, an optional message and optional actions, centred and capped at the readable
/// width.
///
/// One view because these states differ only in what they say, and giving each its own
/// layout is how they drift into slightly different screens. The system
/// `ContentUnavailableView` does the same job but ignores `theme.font`.
///
/// `title` and `message` are `Text` rather than strings so fixed copy goes through the string
/// catalog while a runtime error message stays verbatim: `Text("No user")` localizes,
/// `Text(error.message)` does not.
///
/// Actions sit `spacing.lg` below the text. Wrap several in a
/// `VStack(spacing: theme.spacing.sm)` so they read as one group.
struct StatusMessage<Actions: View>: View {
    @Environment(\.theme) private var theme

    private let systemImage: String
    private let title: Text
    private let message: Text?
    private let isError: Bool
    private let actions: Actions

    init(
        systemImage: String,
        title: Text,
        message: Text? = nil,
        isError: Bool = false,
        @ViewBuilder actions: () -> Actions,
    ) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.isError = isError
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: theme.spacing.lg) {
            StatusMessageText(systemImage: systemImage, title: title, message: message, isError: isError)

            actions
        }
        .frame(maxWidth: theme.layout.readableWidth)
        .frame(maxWidth: .infinity)
    }
}

extension StatusMessage where Actions == EmptyView {
    init(systemImage: String, title: Text, message: Text? = nil, isError: Bool = false) {
        self.init(systemImage: systemImage, title: title, message: message, isError: isError) {
            EmptyView()
        }
    }
}

private struct StatusMessageText: View {
    @Environment(\.theme) private var theme

    let systemImage: String
    let title: Text
    let message: Text?
    let isError: Bool

    var body: some View {
        VStack(spacing: theme.spacing.md) {
            Image(systemName: systemImage)
                .font(theme.font.screenTitle)
                .foregroundStyle(isError ? theme.color.danger : theme.color.accent)
                // Decorative: the title says what happened, and "warning triangle" read
                // aloud before it adds nothing.
                .accessibilityHidden(true)

            VStack(spacing: theme.spacing.sm) {
                title
                    .font(theme.font.sectionTitle)
                    .foregroundStyle(theme.color.textPrimary)

                if let message {
                    message
                        .font(theme.font.body)
                        .foregroundStyle(theme.color.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            // Title and message read as one stop, and as a heading so the rotor lands on
            // it. The actions stay separate elements; combining them would swallow the
            // buttons into a label.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

// MARK: - Previews

#Preview("Status message") {
    StatusMessagePreview()
}

#Preview("Status message — dark") {
    StatusMessagePreview()
        .preferredColorScheme(.dark)
}

#Preview("Status message — large type") {
    StatusMessagePreview()
        .dynamicTypeSize(.accessibility3)
}

private struct StatusMessagePreview: View {
    @Environment(\.theme) private var theme

    var body: some View {
        ScrollView {
            VStack(spacing: theme.spacing.xl) {
                StatusMessage(
                    systemImage: "tray",
                    title: Text("Nothing loaded yet"),
                    message: Text("Tap Refresh to pull the sample user through the stack."),
                )
                .card()

                StatusMessage(
                    systemImage: "exclamationmark.triangle",
                    title: Text("Couldn't load"),
                    message: Text(verbatim: "The Internet connection appears to be offline."),
                    isError: true,
                ) {
                    Button("Try again") {}
                        .buttonStyle(.primary)
                }
            }
            .padding(theme.spacing.xl)
        }
        .background(theme.color.background)
    }
}
