//
//  PaywallGateViewModel.swift
//  Scaffold
//

import Foundation
import os

/// Owns the entitlement decision behind `PaywallGate`.
///
/// Every path that can change entitlement — appearing, returning to the foreground, retry,
/// purchase, restore — ends in the same `refresh()`. One read is the only thing that can
/// produce `.entitled`, which keeps the rule "content unlocks exactly when a successful read
/// said so" in a single place.
@Observable
final class PaywallGateViewModel {
    private(set) var state: PaywallGateViewState = .loading

    /// When true, dismissing the paywall returns to the upsell screen rather than to the
    /// app. See `isHardPaywallActive` for the one case where it is ignored.
    let hardPaywall: Bool

    /// False when the build carries no store configuration, so there is no paywall to
    /// present. This affects presentation only — entitlement is unchanged and gated content
    /// stays locked either way.
    let isPaywallAvailable: Bool

    /// Which campaign decides the paywall this gate presents.
    let placement: PaywallPlacement

    /// Sent with the placement, for campaign rules and paywall copy to read.
    let params: [String: String]

    private let purchases: any PurchaseClient
    private let crashReporter: any CrashReporter

    init(
        purchases: any PurchaseClient,
        crashReporter: any CrashReporter = NoOpCrashReporter(),
        hardPaywall: Bool = false,
        isPaywallAvailable: Bool,
        placement: PaywallPlacement = .premiumFeature,
        params: [String: String] = [:],
    ) {
        self.purchases = purchases
        self.crashReporter = crashReporter
        self.hardPaywall = hardPaywall
        self.isPaywallAvailable = isPaywallAvailable
        self.placement = placement
        self.params = params
    }

    /// A hard paywall with nothing to sell is a dead end, so an unconfigured build gets the
    /// dismissible presentation instead. This is a concession on *navigation*, not on
    /// access: `state` can still only be `.entitled` after a successful read.
    var isHardPaywallActive: Bool {
        hardPaywall && isPaywallAvailable
    }

    /// Whether closing the paywall also leaves the gate. Only a soft gate still showing the
    /// upsell does: a hard paywall stays on its upsell, a buyer stays on what they paid for,
    /// and a failed read keeps its retry on screen.
    var exitsOnPaywallDismissal: Bool {
        !isHardPaywallActive && state == .notEntitled
    }

    /// Never passes back through `.loading`. A re-read must not flash a spinner over
    /// content already unlocked, and swapping out the screen would also tear down the
    /// button that started the read, which cancels it.
    func refresh() async {
        do {
            state = switch try await purchases.entitlement() {
            case .subscribed: .entitled
            case .notSubscribed: .notEntitled
            }
        } catch is CancellationError {
            // The read was abandoned, not answered; whatever was showing still stands.
        } catch {
            // Fail closed. A read that unlocked the app on error would hand the product to
            // anyone willing to go offline.
            state = .failed(PresentableError(error, reportedTo: crashReporter, context: "PaywallGate.refresh"))
        }
    }

    /// The campaign chose to show nothing — a holdout group, no audience match, or a
    /// placement missing from the dashboard. The last is a misconfiguration and the first
    /// two are not, but none is an error, so it is logged rather than reported.
    func paywallSkipped(reason: String) {
        let placement = placement.rawValue
        Log.purchases.notice("Paywall skipped for \(placement): \(reason)")
    }

    func paywallFailedToLoad(_ error: Error) {
        crashReporter.report(error, context: "PaywallGate.presentPaywall")
    }

    /// The gate's own restore affordance, for the screen shown when the paywall is dismissed.
    /// A failure leaves that screen as it is, because the client has already shown its own.
    func restore() async {
        do {
            try await purchases.restore()
        } catch {
            crashReporter.report(error, context: "PaywallGate.restore")
            return
        }
        await refresh()
    }
}

extension PaywallGateViewModel {
    /// Seeds a view model in a fixed state for `#Preview`.
    static func preview(
        state: PaywallGateViewState,
        hardPaywall: Bool = false,
        isPaywallAvailable: Bool = true,
    ) -> PaywallGateViewModel {
        let viewModel = PaywallGateViewModel(
            purchases: PreviewPurchaseClient(),
            hardPaywall: hardPaywall,
            isPaywallAvailable: isPaywallAvailable,
        )
        viewModel.state = state
        return viewModel
    }
}

/// Every read comes back cancelled, which `refresh()` ignores, so a preview keeps the
/// state it was seeded with when the gate reads on appearing.
private struct PreviewPurchaseClient: PurchaseClient {
    func start(installID: UUID) {}
    func entitlement() async throws -> Entitlement {
        throw CancellationError()
    }

    func restore() async throws {}
    func setAttributes(_ attributes: [UserAttribute: AttributeValue]) {}
    func setAnalyticsEnabled(_ isEnabled: Bool) {}
}
