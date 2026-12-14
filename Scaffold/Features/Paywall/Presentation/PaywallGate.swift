//
//  PaywallGate.swift
//  Scaffold
//

import SwiftUI

/// Wraps content that requires an active subscription.
///
/// Four behaviours are why this is a reusable type rather than an `if` around a view:
///
/// - Gated content renders only in `.entitled`. A failed entitlement read shows a retry,
///   never the content. Superwall's own `register(placement:feature:)` can be configured
///   the other way — a non-gated paywall, or no campaign match, runs the feature block —
///   which suits a soft upsell and is the wrong default for content someone pays for.
/// - A failure offers a way forward instead of dead-ending.
/// - `hardPaywall` sends a dismissal back to the upsell screen rather than into the app.
/// - Entitlement is read through `PurchaseClient`, never `Superwall.shared`, so the whole
///   decision is testable without the SDK.
///
/// Wrapping the entire app in a `hardPaywall` gate requires a configured API key; with none
/// there is nothing to sell and nothing underneath, so the gate falls back to the
/// dismissible presentation. The template does not wrap its root view.
struct PaywallGate<Content: View>: View {
    @State private var viewModel: PaywallGateViewModel
    @State private var isPaywallPresented = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private let content: () -> Content

    init(viewModel: PaywallGateViewModel, @ViewBuilder content: @escaping () -> Content) {
        _viewModel = State(initialValue: viewModel)
        self.content = content
    }

    var body: some View {
        PaywallGateStateView(
            state: viewModel.state,
            isPaywallAvailable: viewModel.isPaywallAvailable,
            showPaywall: { isPaywallPresented = true },
            refresh: { await viewModel.refresh() },
            restore: { await viewModel.restore() },
            content: content,
        )
        // Each return to the foreground re-reads, which is when an Ask to Buy approval, a
        // purchase on another device, a refund or an expiry shows up.
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await viewModel.refresh()
        }
        .onChange(of: viewModel.state, initial: true) { _, state in
            // Presentation follows state rather than a tap: a purchase completing inside the
            // paywall closes it, and a failed read replaces it with the retry screen instead
            // of leaving a paywall the user cannot act on.
            isPaywallPresented = state == .notEntitled && viewModel.isPaywallAvailable
        }
        .modifier(
            PaywallPresentation(
                isPresented: $isPaywallPresented,
                isHardPaywall: viewModel.isHardPaywallActive,
                onDismiss: paywallDismissed,
                paywall: { PaywallSheet(viewModel: viewModel, close: { isPaywallPresented = false }) },
            ),
        )
        .accessibilityIdentifier("PaywallGate")
    }

    private func paywallDismissed() {
        guard viewModel.exitsOnPaywallDismissal else { return }
        dismiss()
    }
}

/// Renders one state. A separate `View` type rather than a computed property so it forms
/// its own invalidation boundary and takes only the state it reads.
private struct PaywallGateStateView<Content: View>: View {
    let state: PaywallGateViewState
    let isPaywallAvailable: Bool
    let showPaywall: () -> Void
    let refresh: () async -> Void
    let restore: () async -> Void
    @ViewBuilder let content: () -> Content

    var body: some View {
        switch state {
        case .loading:
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityIdentifier("paywallGateLoading")
        case .entitled:
            content()
        case .notEntitled:
            PaywallUpsellView(isPaywallAvailable: isPaywallAvailable, showPaywall: showPaywall, restore: restore)
        case let .failed(error):
            PaywallGateFailureView(error: error, retry: refresh)
        }
    }
}

/// The floor of the gate: shown beneath the paywall and after it is dismissed. For a hard
/// paywall there is nothing below this.
private struct PaywallUpsellView: View {
    @Environment(\.theme) private var theme

    let isPaywallAvailable: Bool
    let showPaywall: () -> Void
    let restore: () async -> Void

    var body: some View {
        PaywallGateScreen(accessibilityIdentifier: "paywallUpsell") {
            Image(systemName: "lock.fill")
                .font(theme.font.screenTitle)
                .foregroundStyle(theme.color.accent)

            Text("Premium feature")
                .font(theme.font.sectionTitle)
                .foregroundStyle(theme.color.textPrimary)
                .accessibilityAddTraits(.isHeader)

            if isPaywallAvailable {
                Text("Subscribe to unlock this.")
                    .font(theme.font.body)
                    .foregroundStyle(theme.color.textSecondary)

                VStack(spacing: theme.spacing.sm) {
                    Button("See plans", action: showPaywall)
                        .buttonStyle(.primary)
                        .accessibilityIdentifier("seePlansButton")

                    AsyncButton("Restore purchases") {
                        await restore()
                    }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("restorePurchasesButton")
                }
                .padding(.top, theme.spacing.sm)
            } else {
                // The unconfigured clone. Premium stays locked — an absent key must never
                // read as "everyone is a subscriber" — but the developer looking at this is
                // usually the one who has to fix it, so say what is missing. The key goes in
                // `Config/Secrets.xcconfig`; see `docs/configuration.md`.
                Text("Purchases aren't available in this build.")
                    .font(theme.font.body)
                    .foregroundStyle(theme.color.textSecondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
}

/// Shown when the entitlement read failed. Never renders gated content: the user might be a
/// subscriber, and might equally be someone in airplane mode.
private struct PaywallGateFailureView: View {
    @Environment(\.theme) private var theme

    let error: PresentableError
    let retry: () async -> Void

    var body: some View {
        PaywallGateScreen(accessibilityIdentifier: "paywallGateFailure") {
            Image(systemName: "exclamationmark.triangle")
                .font(theme.font.screenTitle)
                .foregroundStyle(theme.color.danger)

            Text("Couldn't check your subscription")
                .font(theme.font.sectionTitle)
                .foregroundStyle(theme.color.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .multilineTextAlignment(.center)

            Text(error.message)
                .font(theme.font.body)
                .foregroundStyle(theme.color.textSecondary)
                .multilineTextAlignment(.center)

            AsyncButton("Try again") {
                await retry()
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("retryEntitlementButton")
            .padding(.top, theme.spacing.sm)
        }
    }
}

/// The frame both full-screen states share: centred while the content fits, scrolling once
/// it does not. At the largest accessibility text sizes these screens outgrow the display,
/// and a fixed-height stack would push the retry and restore buttons out of reach.
///
/// `ViewThatFits` rather than a `GeometryReader` sizing a `ScrollView`: a gate placed inside
/// a parent `ScrollView` gets no height to read, and the reader would collapse to nothing.
private struct PaywallGateScreen<Content: View>: View {
    @Environment(\.theme) private var theme

    let accessibilityIdentifier: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            PaywallGateScreenStack(accessibilityIdentifier: accessibilityIdentifier, content: content)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            ScrollView {
                PaywallGateScreenStack(accessibilityIdentifier: accessibilityIdentifier, content: content)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(theme.color.background)
    }
}

private struct PaywallGateScreenStack<Content: View>: View {
    @Environment(\.theme) private var theme

    let accessibilityIdentifier: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: theme.spacing.md, content: content)
            .padding(theme.spacing.xl)
            // On the content, not the `ScrollView`, for the reason `HomeView` gives.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(accessibilityIdentifier)
    }
}

/// Chooses the presentation style. A hard paywall covers the screen; a soft one is a sheet
/// the user can swipe away.
private struct PaywallPresentation<PaywallContent: View>: ViewModifier {
    @Binding var isPresented: Bool
    let isHardPaywall: Bool
    let onDismiss: () -> Void
    @ViewBuilder let paywall: () -> PaywallContent

    /// Branching in a `body` normally churns view identity, which is safe here only because
    /// `isHardPaywall` is fixed for the lifetime of a gate.
    func body(content: Content) -> some View {
        if isHardPaywall {
            content.fullScreenCover(isPresented: $isPresented, onDismiss: onDismiss, content: paywall)
        } else {
            content.sheet(isPresented: $isPresented, onDismiss: onDismiss, content: paywall)
        }
    }
}

#Preview("Entitled") {
    PaywallGate(viewModel: .preview(state: .entitled)) {
        Text(verbatim: "Premium content")
    }
}

#Preview("Not entitled") {
    PaywallGate(viewModel: .preview(state: .notEntitled)) {
        Text(verbatim: "Premium content")
    }
}

#Preview("Not configured") {
    PaywallGate(viewModel: .preview(state: .notEntitled, hardPaywall: true, isPaywallAvailable: false)) {
        Text(verbatim: "Premium content")
    }
}

#Preview("Failed") {
    PaywallGate(
        viewModel: .preview(
            state: .failed(PresentableError(message: "The Internet connection appears to be offline.")),
        ),
    ) {
        Text(verbatim: "Premium content")
    }
}
