//
//  HomeView.swift
//  Scaffold
//

import SwiftUI

/// The starter's one real screen, and the reference for how a screen is built here: a thin
/// parent that composes sections, each section its own `View` with narrow inputs, and every
/// value read off `\.theme` rather than hardcoded.
struct HomeView: View {
    @Environment(\.theme) private var theme
    @State private var viewModel: HomeViewModel
    private let onOpenSettings: () -> Void

    init(viewModel: HomeViewModel, onOpenSettings: @escaping () -> Void = {}) {
        _viewModel = State(initialValue: viewModel)
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                HomeHeader(onOpenSettings: onOpenSettings)

                HomeStateView(state: viewModel.state)

                AsyncButton("Refresh") {
                    await viewModel.refresh()
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("refreshButton")
            }
            .frame(maxWidth: theme.layout.readableWidth, alignment: .leading)
            .padding(theme.spacing.xl)
            .frame(maxWidth: .infinity)
            // The container lives on the content, not on the `ScrollView`: making a
            // `ScrollView` an accessibility container files it under `scrollViews` rather
            // than `otherElements`, and the UI test looks for it in the latter.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("HomeView")
        }
        .background(theme.color.background)
        .scrollBounceBehavior(.basedOnSize)
        // The screen owns its own heading, so the navigation bar would only contribute an
        // empty strip above it.
        .toolbarVisibility(.hidden, for: .navigationBar)
        .onAppear { viewModel.didAppear() }
    }
}

// MARK: - Sections

private struct HomeHeader: View {
    @Environment(\.theme) private var theme
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            HStack {
                Text("Home")
                    .font(theme.font.screenTitle)
                    .foregroundStyle(theme.color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                // The frame and shape sit inside the label: on the button they would size the
                // layout but leave the tappable area the glyph's.
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(theme.font.sectionTitle)
                        .foregroundStyle(theme.color.textSecondary)
                        .frame(width: theme.layout.minimumHitTarget, height: theme.layout.minimumHitTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("settingsButton")
            }

            Text(
                "A worked example of the data layer: one repository that falls back to its cache, rendered through one state enum.",
            )
            .font(theme.font.body)
            .foregroundStyle(theme.color.textSecondary)
        }
    }
}

/// Renders one state. A separate `View` type rather than a computed property so it forms
/// its own invalidation boundary and takes only the state it reads.
private struct HomeStateView: View {
    let state: HomeViewState

    var body: some View {
        switch state {
        case .empty:
            StatusMessage(
                systemImage: "person.crop.circle.dashed",
                title: Text("Nothing loaded yet"),
                message: Text("Tap Refresh to pull the sample user through the stack."),
            )
            .card()
        case .loading:
            HomeUserCardPlaceholder()
        case let .data(userEmailTitle):
            if let userEmailTitle {
                HomeUserCard(email: userEmailTitle)
            } else {
                StatusMessage(
                    systemImage: "person.crop.circle.badge.questionmark",
                    title: Text("No user"),
                    message: Text("The request succeeded but came back without one."),
                )
                .card()
            }
        case let .failed(error):
            StatusMessage(
                systemImage: "exclamationmark.triangle",
                title: Text("Couldn't load"),
                message: Text(verbatim: error.message),
                isError: true,
            )
            .card()
        }
    }
}

/// The loaded state.
///
/// The label is "Example user", not "Signed in as": there is no authentication anywhere in
/// this starter, and copy that implies a session someone has to go and disprove is worse
/// than no copy. `APIUserRepository` returns a fixed address after a one-second sleep.
private struct HomeUserCard: View {
    @Environment(\.theme) private var theme

    let email: String

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text("Example user")
                .font(theme.font.caption)
                .foregroundStyle(theme.color.textSecondary)

            Text(email)
                .font(theme.font.body)
                .foregroundStyle(theme.color.textPrimary)
                .accessibilityIdentifier("userEmailLabel")
        }
        .card()
    }
}

/// The loading state, shaped like the card it is about to become so the layout does not
/// jump when the data lands.
///
/// Deliberately carries no accessibility identifier: a placeholder that answered to
/// `userEmailLabel` would let a UI test read redacted text as if it were the email.
private struct HomeUserCardPlaceholder: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            Text("Example user")
                .font(theme.font.caption)

            Text(verbatim: "placeholder@example.com")
                .font(theme.font.body)
        }
        .redacted(reason: .placeholder)
        .card()
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}

// MARK: - Previews

#Preview("Data") {
    NavigationStack {
        HomeView(viewModel: .preview(state: .data(userEmailTitle: "hello@example.com")))
    }
}

#Preview("Data — dark") {
    NavigationStack {
        HomeView(viewModel: .preview(state: .data(userEmailTitle: "hello@example.com")))
    }
    .preferredColorScheme(.dark)
}

#Preview("Loading") {
    NavigationStack {
        HomeView(viewModel: .preview(state: .loading))
    }
}

#Preview("Empty") {
    NavigationStack {
        HomeView(viewModel: .preview(state: .empty))
    }
}

#Preview("Empty — large type") {
    NavigationStack {
        HomeView(viewModel: .preview(state: .empty))
    }
    .dynamicTypeSize(.accessibility3)
}

#Preview("Error") {
    NavigationStack {
        HomeView(
            viewModel: .preview(
                state: .failed(PresentableError(message: "The Internet connection appears to be offline.")),
            ),
        )
    }
}
