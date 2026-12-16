//
//  PaywallSheet.swift
//  Scaffold
//

import os
import SuperwallKit
import SwiftUI

/// The remote-configured paywall.
///
/// This is the only place in the feature that touches the SDK, and it never produces
/// entitlement — a purchase or restore hands back to the view model, which re-reads through
/// `PurchaseClient`. Built only behind `isInitialized`: an unconfigured `Superwall.shared`
/// has no paywall to return.
///
/// Every exit closes the cover explicitly. `onRequestDismiss` replaces the SDK's own
/// dismissal, and a skipped or failed paywall renders nothing of its own — under a
/// `fullScreenCover` that would otherwise be a blank screen with no way out.
struct PaywallSheet: View {
    let viewModel: PaywallGateViewModel
    let close: () -> Void

    var body: some View {
        if Superwall.isInitialized {
            PaywallView(
                placement: viewModel.placement.rawValue,
                params: viewModel.params,
                onRequestDismiss: { _, result in
                    switch result {
                    case .purchased, .restored:
                        // Read before closing: the gate decides whether a dismissal also
                        // leaves it from the state at that moment, and a buyer must not be
                        // sent out of what they just paid for.
                        Task {
                            await viewModel.refresh()
                            close()
                        }
                    case .declined:
                        close()
                    }
                },
                onSkippedView: { reason in
                    PaywallUnavailableView(message: "No plans are available right now.", close: close)
                        .onAppear { viewModel.paywallSkipped(reason: reason.description) }
                },
                onErrorView: { error in
                    PaywallUnavailableView(
                        message: "Plans couldn't be loaded. Check your connection and try again.",
                        close: close,
                    )
                    .onAppear { viewModel.paywallFailedToLoad(error) }
                },
            )
        } else {
            PaywallUnavailableView(message: "Purchases aren't available in this build.", close: close)
        }
    }
}

/// How a paywall presented with `.paywall(_:params:isPresented:onResult:)` ended.
///
/// `.purchased` and `.restored` say what happened in the paywall, not what the user now has:
/// anything that unlocks content still reads `PurchaseClient.entitlement()`, which is the
/// only answer that holds after a refund, an expiry or an Ask to Buy still pending.
nonisolated enum PaywallOutcome: Equatable, Sendable {
    case purchased
    case restored
    case declined
    /// Nothing could be shown: no key in this build, no campaign match, or a load failure.
    case unavailable
}

extension View {
    /// Presents the campaign for `placement` full-screen. `onResult` runs once per
    /// presentation, after it closes.
    ///
    /// For a paywall that is a step rather than a lock, such as the end of onboarding or an
    /// upgrade row in Settings. Paid content goes behind `PaywallGate` instead, which reads
    /// entitlement itself and fails closed.
    ///
    /// - Parameter params: Campaign rule inputs, readable on the paywall as `params.<key>`.
    func paywall(
        _ placement: PaywallPlacement,
        params: [String: String] = [:],
        isPresented: Binding<Bool>,
        onResult: @escaping (PaywallOutcome) -> Void,
    ) -> some View {
        modifier(
            PaywallCoverModifier(
                placement: placement,
                params: params,
                isPresented: isPresented,
                onResult: onResult,
            ),
        )
    }
}

/// The outcome is held until the cover's `onDismiss`, so `onResult` runs after the paywall
/// has gone, never under it, and exactly once whichever way it closed.
private struct PaywallCoverModifier: ViewModifier {
    @Binding private var isPresented: Bool
    @State private var outcome: PaywallOutcome?

    private let placement: PaywallPlacement
    private let params: [String: String]
    private let onResult: (PaywallOutcome) -> Void

    init(
        placement: PaywallPlacement,
        params: [String: String],
        isPresented: Binding<Bool>,
        onResult: @escaping (PaywallOutcome) -> Void,
    ) {
        self.placement = placement
        self.params = params
        _isPresented = isPresented
        self.onResult = onResult
    }

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented, onDismiss: finish) {
            PaywallCover(placement: placement, params: params, close: close)
        }
    }

    private func close(_ outcome: PaywallOutcome) {
        self.outcome = outcome
        isPresented = false
    }

    /// A dismissal that did not come through `close`, such as the caller resetting the
    /// binding, counts as declined.
    private func finish() {
        let result = outcome ?? .declined
        outcome = nil
        onResult(result)
    }
}

private struct PaywallCover: View {
    let placement: PaywallPlacement
    let params: [String: String]
    let close: (PaywallOutcome) -> Void

    var body: some View {
        if Superwall.isInitialized {
            PaywallView(
                placement: placement.rawValue,
                params: params,
                onRequestDismiss: { _, result in
                    switch result {
                    case .purchased:
                        close(.purchased)
                    case .restored:
                        close(.restored)
                    case .declined:
                        close(.declined)
                    }
                },
                // A skip is the campaign's decision (a holdout, no audience match), not a
                // failure: the step moves on without showing anything. The gate's sheet keeps
                // its message, because a lock has to explain itself.
                onSkippedView: { reason in
                    Color.clear.onAppear {
                        logSkipped(reason: reason.description)
                        close(.unavailable)
                    }
                },
                onErrorView: { error in
                    PaywallUnavailableView(
                        message: "Plans couldn't be loaded. Check your connection and try again.",
                        close: { close(.unavailable) },
                    )
                    .onAppear { logFailed(error) }
                },
            )
        } else {
            PaywallUnavailableView(
                message: "Purchases aren't available in this build.",
                close: { close(.unavailable) },
            )
        }
    }

    /// Logged rather than reported, as in the gate: a holdout or an unmatched audience is the
    /// campaign working.
    private func logSkipped(reason: String) {
        let placement = placement.rawValue
        Log.purchases.notice("Paywall skipped for \(placement): \(reason)")
    }

    /// Logged only: with no view model here there is no crash reporter to send it to, and
    /// the user still gets a way out.
    private func logFailed(_ error: Error) {
        let placement = placement.rawValue
        let description = error.localizedDescription
        Log.purchases.error("Paywall for \(placement) failed to load: \(description)")
    }
}

private struct PaywallUnavailableView: View {
    @Environment(\.theme) private var theme

    let message: LocalizedStringKey
    let close: () -> Void

    var body: some View {
        VStack(spacing: theme.spacing.md) {
            Text(message)
                .font(theme.font.body)
                .foregroundStyle(theme.color.textSecondary)
                .multilineTextAlignment(.center)

            Button("Close", action: close)
                .buttonStyle(.secondary)
                .accessibilityIdentifier("closePaywallButton")
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color.background)
        // Without `.contain` the identifier lands on every child, and Close stops answering
        // to its own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywallUnavailable")
    }
}
