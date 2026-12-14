//
//  SuperwallPurchaseClient.swift
//  Scaffold
//

import Combine
import Foundation
import os
import SuperwallKit

/// `PurchaseClient` backed by Superwall, which owns purchasing, restores and entitlement
/// state end to end — there is no custom `PurchaseController`.
///
/// Constructed only when `AppConfig.superwallAPIKey` is present; without a key the
/// composition root keeps `NoOpPurchaseClient` and this type is never instantiated, so an
/// unconfigured clone never reaches the SDK.
final class SuperwallPurchaseClient: PurchaseClient {
    private let apiKey: String
    private let entitlementIdentifier: String?

    /// - Parameter entitlementIdentifier: The dashboard entitlement that unlocks the gate.
    ///   `nil` accepts any active entitlement, which is right for a single-tier app and
    ///   cannot silently mismatch the dashboard. An app with tiers passes the identifier —
    ///   a typo there reads as "no subscribers", which looks exactly like a working paywall
    ///   nobody buys.
    nonisolated init(apiKey: String, entitlementIdentifier: String? = nil) {
        self.apiKey = apiKey
        self.entitlementIdentifier = entitlementIdentifier
    }

    /// Configuration happens here rather than in `init` so tests and previews can construct
    /// the client without booting the SDK: `Superwall.configure` installs a process-wide
    /// singleton that cannot be torn down again, and starts preloading paywalls at once.
    func start() {
        let options = SuperwallOptions()
        // The SDK's defaults for this alert are English literals.
        options.paywalls.restoreFailed.title = String(localized: "No subscription found")
        options.paywalls.restoreFailed.message =
            String(localized: "We couldn't find an active subscription for your account.")
        options.paywalls.restoreFailed.closeButtonTitle = String(localized: "OK")
        // Set both ways rather than leaning on the SDK default, which moved from `.info` to
        // `.warn` in 4.20: Debug keeps request-level detail, Release logs only problems.
        #if DEBUG
            options.logging.level = .info
        #else
            options.logging.level = .warn
        #endif
        Superwall.configure(apiKey: apiKey, options: options)
    }

    /// Superwall reports `.unknown` until it has both the device's transactions and the
    /// product-to-entitlement mapping from its config. A first launch with no network can
    /// stay there indefinitely, and `.unknown` is not "not a subscriber" — so it is waited
    /// on, then thrown, never mapped to an answer.
    func entitlement() async throws -> Entitlement {
        guard Superwall.isInitialized else {
            Log.purchases.fault("Entitlement read before start()")
            throw Self.unconfirmed
        }
        let identifier = entitlementIdentifier
        // The publisher's replay can trail the stored value while the SDK drains emissions.
        if let known = Self.entitlement(for: Superwall.shared.subscriptionStatus, identifier: identifier) {
            return known
        }
        // The SDK publishes from background threads, and `compactMap`'s closure inherits
        // this type's main-actor isolation, so delivery moves to main before it runs.
        let answers = Superwall.shared.$subscriptionStatus
            .receive(on: DispatchQueue.main)
            .compactMap { Self.entitlement(for: $0, identifier: identifier) }
            .timeout(.seconds(10), scheduler: DispatchQueue.main)
            .values
        for await answer in answers {
            return answer
        }
        try Task.checkCancellation()
        Log.purchases.error("Subscription status still unknown after 10 seconds")
        throw Self.unconfirmed
    }

    /// `.restored` means the request succeeded, not that anything came back, so the
    /// caller still reads entitlement afterwards.
    func restore() async throws {
        guard Superwall.isInitialized else {
            Log.purchases.fault("Restore before start()")
            throw Self.restoreFailed
        }
        if case let .failed(error) = await Superwall.shared.restorePurchases() {
            throw error ?? Self.restoreFailed
        }
    }

    /// `nil` for `.unknown`: the one status that is not an answer.
    ///
    /// Pure and `nonisolated` so the mapping the gate's safety rests on is testable
    /// without configuring the SDK.
    nonisolated static func entitlement(
        for status: SubscriptionStatus,
        identifier: String?,
    ) -> Entitlement? {
        switch status {
        case .unknown:
            return nil
        case .inactive:
            return .notSubscribed
        case let .active(entitlements):
            let unlocks = entitlements.contains { entitlement in
                entitlement.isActive && (identifier == nil || entitlement.id == identifier)
            }
            return unlocks ? .subscribed : .notSubscribed
        }
    }

    private static var unconfirmed: ScaffoldError {
        ScaffoldError(
            message: String(localized: "We couldn't confirm your subscription. Check your connection and try again."),
        )
    }

    private static var restoreFailed: ScaffoldError {
        ScaffoldError(message: String(localized: "Your purchases couldn't be restored. Please try again."))
    }
}
