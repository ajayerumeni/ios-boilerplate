//
//  PurchaseClient.swift
//  Scaffold
//

import Foundation

/// Subscription entitlement and purchase state.
///
/// This protocol is the reason the paywall is testable: a real purchase cannot run
/// in CI, so every test drives entitlement through a fake conforming to this.
protocol PurchaseClient: Sendable {
    /// Configures the underlying SDK and identifies this install. Safe to call once at
    /// launch, after `AnalyticsClient.start(installID:)`, whose identifier it links to.
    func start(installID: UUID)

    /// Current entitlement. Throws when the answer is not known, which is not the same as
    /// `.notSubscribed`: collapsing the two either gives the product away to anyone offline
    /// or locks out a subscriber with no explanation.
    func entitlement() async throws -> Entitlement

    /// Restores prior purchases for this Apple ID. The client shows its own failure UI.
    func restore() async throws

    /// Merges attributes into those already set, for campaign audiences and paywall copy.
    func setAttributes(_ attributes: [UserAttribute: AttributeValue])

    /// The "share usage data" switch. Off stops what is optional — attribute updates and
    /// placement tracking — and keeps the paywall and transaction events that purchasing
    /// itself depends on. Callable before `start(installID:)`; applied when it runs.
    func setAnalyticsEnabled(_ isEnabled: Bool)
}

/// Whether the user currently has premium access.
enum Entitlement: Sendable {
    case subscribed
    case notSubscribed
}

/// Used whenever no Superwall key is configured.
///
/// Reports `notSubscribed` rather than granting access: an unconfigured build must
/// not silently unlock paid features.
struct NoOpPurchaseClient: PurchaseClient {
    func start(installID: UUID) {}
    func entitlement() async throws -> Entitlement {
        .notSubscribed
    }

    func restore() async throws {}
    func setAttributes(_ attributes: [UserAttribute: AttributeValue]) {}
    func setAnalyticsEnabled(_ isEnabled: Bool) {}
}
