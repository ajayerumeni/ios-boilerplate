//
//  PaywallSheet.swift
//  Scaffold
//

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
        .accessibilityIdentifier("paywallUnavailable")
    }
}
