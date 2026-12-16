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
    private let analytics: any AnalyticsClient
    private let entitlementIdentifier: String?

    /// Held here until `start(installID:)`: before `configure` there is no `Superwall.shared`
    /// to set it on, and the saved "share usage data" choice is read before that.
    private var eventTrackingBehavior: EventTrackingBehavior = .all

    /// Attributes set before `start(installID:)`, sent once the SDK exists.
    private var pendingAttributes: [UserAttribute: AttributeValue] = [:]

    /// - Parameter analytics: Receives the paywall and transaction events listed in
    ///   `analyticsEvent(for:)`, and supplies the identifier Superwall's PostHog integration
    ///   links to.
    /// - Parameter entitlementIdentifier: The dashboard entitlement that unlocks the gate.
    ///   `nil` accepts any active entitlement, which is right for a single-tier app and
    ///   cannot silently mismatch the dashboard. An app with tiers passes the identifier —
    ///   a typo there reads as "no subscribers", which looks exactly like a working paywall
    ///   nobody buys.
    nonisolated init(apiKey: String, analytics: any AnalyticsClient, entitlementIdentifier: String? = nil) {
        self.apiKey = apiKey
        self.analytics = analytics
        self.entitlementIdentifier = entitlementIdentifier
    }

    /// Configuration happens here rather than in `init` so tests and previews can construct
    /// the client without booting the SDK: `Superwall.configure` installs a process-wide
    /// singleton that cannot be torn down again, and starts preloading paywalls at once.
    func start(installID: UUID) {
        let options = SuperwallOptions()
        // The SDK's defaults for this alert are English literals.
        options.paywalls.restoreFailed.title = String(localized: "No subscription found")
        options.paywalls.restoreFailed.message =
            String(localized: "We couldn't find an active subscription for your account.")
        options.paywalls.restoreFailed.closeButtonTitle = String(localized: "OK")
        options.paywalls.notificationPermissionsDenied = Self.notificationPermissionsDenied()
        options.eventTrackingBehavior = eventTrackingBehavior
        // Set both ways rather than leaning on the SDK default, which moved from `.info` to
        // `.warn` in 4.20: Debug keeps request-level detail, Release logs only problems.
        #if DEBUG
            options.logging.level = .info
        #else
            options.logging.level = .warn
        #endif
        Superwall.configure(apiKey: apiKey, options: options)

        let superwall = Superwall.shared
        superwall.delegate = SuperwallEventForwarder(analytics: analytics)
        // A UUID-shaped user id becomes the StoreKit `appAccountToken`, so every App Store
        // transaction, and every server notification about it, carries the install id.
        superwall.identify(userId: installID.uuidString)
        // Superwall's dashboard PostHog integration sends renewals and refunds to this person,
        // so the link exists only while the user shares usage data.
        if eventTrackingBehavior == .all {
            superwall.setIntegrationAttribute(.posthogUserId, analytics.distinctID)
        }
        if !pendingAttributes.isEmpty {
            superwall.setUserAttributes(Self.superwallAttributes(pendingAttributes))
            pendingAttributes = [:]
        }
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

    func setAttributes(_ attributes: [UserAttribute: AttributeValue]) {
        guard Superwall.isInitialized else {
            pendingAttributes.merge(attributes) { _, new in new }
            return
        }
        Superwall.shared.setUserAttributes(Self.superwallAttributes(attributes))
    }

    /// Off is `.superwallOnly`, not `.none`: `.none` also stops Apple Ads attribution and
    /// the enrichment that audience rules read, and keeps nothing a user would miss.
    func setAnalyticsEnabled(_ isEnabled: Bool) {
        eventTrackingBehavior = isEnabled ? .all : .superwallOnly
        guard Superwall.isInitialized else { return }
        Superwall.shared.eventTrackingBehavior = eventTrackingBehavior
        Superwall.shared.setIntegrationAttribute(.posthogUserId, isEnabled ? analytics.distinctID : nil)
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

    /// The SDK shows this when a trial purchase asks for notification permission, for its
    /// trial-ending reminder, and the user refuses. Left `nil`, nothing is shown at all.
    private static func notificationPermissionsDenied() -> PaywallOptions.NotificationPermissionsDenied {
        let alert = PaywallOptions.NotificationPermissionsDenied()
        alert.title = String(localized: "Notifications are off")
        alert.message =
            String(localized: "To get a reminder before your free trial ends, turn on notifications in Settings.")
        alert.actionButtonTitle = String(localized: "Open Settings")
        alert.closeButtonTitle = String(localized: "Not now")
        return alert
    }

    /// `Date` goes as itself: the SDK sends it as ISO 8601 in UTC.
    private static func superwallAttributes(_ attributes: [UserAttribute: AttributeValue]) -> [String: Any?] {
        var converted: [String: Any?] = [:]
        for (attribute, value) in attributes {
            switch value {
            case let .string(string):
                converted[attribute.key] = string
            case let .int(int):
                converted[attribute.key] = int
            case let .bool(bool):
                converted[attribute.key] = bool
            case let .date(date):
                converted[attribute.key] = date
            }
        }
        return converted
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

// MARK: - Event forwarding

extension SuperwallPurchaseClient {
    /// The SDK events that reach analytics, and the names they arrive under. `nil` for every
    /// other event: the SDK emits dozens of lifecycle and loading events, and forwarding all
    /// of them would bill each one and bury the funnel.
    ///
    /// Pure and `nonisolated`, like `entitlement(for:identifier:)`, so the mapping is
    /// testable without the SDK running.
    nonisolated static func analyticsEvent(for event: SuperwallEvent) -> AnalyticsEvent? {
        paywallLifecycleEvent(for: event) ?? transactionEvent(for: event) ?? setupEvent(for: event)
    }

    private nonisolated static func paywallLifecycleEvent(for event: SuperwallEvent) -> AnalyticsEvent? {
        switch event {
        case let .paywallOpen(paywallInfo):
            paywallEvent(.paywallOpened, paywall: PaywallFields(paywallInfo))
        case let .paywallClose(paywallInfo):
            paywallEvent(.paywallClosed, paywall: PaywallFields(paywallInfo))
        case let .paywallDecline(paywallInfo):
            paywallEvent(.paywallDeclined, paywall: PaywallFields(paywallInfo))
        case let .surveyResponse(survey, selectedOption, _, paywallInfo):
            // The free-text "other" answer is left out: it can hold anything the user typed.
            paywallEvent(
                .surveyResponded,
                paywall: PaywallFields(paywallInfo),
                extra: ["survey_id": survey.id, "survey_option": selectedOption.title],
            )
        default:
            nil
        }
    }

    private nonisolated static func transactionEvent(for event: SuperwallEvent) -> AnalyticsEvent? {
        switch event {
        case let .transactionStart(product, paywallInfo):
            paywallEvent(.transactionStarted, paywall: PaywallFields(paywallInfo), productID: product.productIdentifier)
        case let .transactionComplete(_, product, _, paywallInfo):
            paywallEvent(
                .transactionCompleted,
                paywall: PaywallFields(paywallInfo),
                productID: product.productIdentifier,
            )
        case let .transactionAbandon(product, paywallInfo):
            paywallEvent(
                .transactionAbandoned,
                paywall: PaywallFields(paywallInfo),
                productID: product.productIdentifier,
            )
        case let .transactionFail(error, paywallInfo):
            failureEvent(error, paywall: PaywallFields(paywallInfo))
        case let .freeTrialStart(product, paywallInfo):
            paywallEvent(.freeTrialStarted, paywall: PaywallFields(paywallInfo), productID: product.productIdentifier)
        case let .subscriptionStart(product, paywallInfo):
            paywallEvent(
                .subscriptionStarted,
                paywall: PaywallFields(paywallInfo),
                productID: product.productIdentifier,
            )
        case let .transactionRestore(restoreType, paywallInfo):
            restoreEvent(restoreType, paywall: PaywallFields(paywallInfo))
        default:
            nil
        }
    }

    private nonisolated static func setupEvent(for event: SuperwallEvent) -> AnalyticsEvent? {
        switch event {
        case let .paywallResponseLoadFail(triggeredPlacementName):
            loadFailureEvent(placement: triggeredPlacementName)
        case let .attributionMatch(info):
            attributionEvent(info)
        case let .reviewRequested(count):
            AnalyticsEvent(.reviewRequested, properties: ["source": "paywall", "count": String(count)])
        default:
            nil
        }
    }

    /// A pending transaction is Ask to Buy waiting on a parent, not a failure to fix, so the
    /// two are told apart.
    private nonisolated static func failureEvent(_ error: TransactionError, paywall: PaywallFields) -> AnalyticsEvent {
        switch error {
        case .pending:
            paywallEvent(.transactionFailed, paywall: paywall, extra: ["reason": "pending"])
        case let .failure(_, product):
            paywallEvent(
                .transactionFailed,
                paywall: paywall,
                productID: product.productIdentifier,
                extra: ["reason": "failure"],
            )
        }
    }

    private nonisolated static func restoreEvent(_ restoreType: RestoreType, paywall: PaywallFields) -> AnalyticsEvent {
        let via = switch restoreType {
        case .viaPurchase: "purchase"
        case .viaRestore: "restore"
        }
        return paywallEvent(.purchasesRestored, paywall: paywall, extra: ["via": via])
    }

    private nonisolated static func loadFailureEvent(placement: String?) -> AnalyticsEvent {
        var properties: [String: String] = [:]
        properties["placement"] = placement
        return AnalyticsEvent(.paywallLoadFailed, properties: properties)
    }

    /// Paywall and product identifiers on every paywall event, so any step of the funnel
    /// can be broken down by paywall, placement and experiment variant.
    nonisolated static func paywallEvent(
        _ name: AnalyticsEvent.Name,
        paywall: PaywallFields,
        productID: String? = nil,
        extra: [String: String] = [:],
    ) -> AnalyticsEvent {
        var properties = extra
        properties["paywall_id"] = paywall.identifier
        properties["placement"] = paywall.placement
        properties["experiment_id"] = paywall.experimentID
        properties["variant_id"] = paywall.variantID
        properties["product_id"] = productID
        return AnalyticsEvent(name, properties: properties)
    }

    /// Non-matches are sent too: the share of installs with no attributable source is a
    /// number worth watching.
    nonisolated static func attributionEvent(_ info: AttributionMatchInfo) -> AnalyticsEvent {
        var properties = ["provider": info.provider.rawValue, "matched": String(info.matched)]
        properties["source"] = info.source
        properties["confidence"] = info.confidence?.rawValue
        properties["reason"] = info.reason
        return AnalyticsEvent(.attributionMatched, properties: properties)
    }

    /// What a `PaywallInfo` contributes to an event. A type of its own because the SDK's
    /// `PaywallInfo` has no public initialiser, which would leave the properties untestable.
    nonisolated struct PaywallFields: Equatable, Sendable {
        let identifier: String
        let placement: String?
        let experimentID: String?
        let variantID: String?

        init(identifier: String, placement: String? = nil, experimentID: String? = nil, variantID: String? = nil) {
            self.identifier = identifier
            self.placement = placement
            self.experimentID = experimentID
            self.variantID = variantID
        }

        init(_ info: PaywallInfo) {
            self.init(
                identifier: info.identifier,
                placement: info.presentedByPlacementWithName,
                experimentID: info.experiment?.id,
                variantID: info.experiment?.variant.id,
            )
        }
    }
}

/// Mirrors the allowlisted SDK events into `AnalyticsClient`.
///
/// Superwall holds its delegate strongly, so nothing else keeps this alive. Every
/// `SuperwallDelegate` method is `@MainActor`, which this type is by default.
private final class SuperwallEventForwarder: SuperwallDelegate {
    private let analytics: any AnalyticsClient

    init(analytics: any AnalyticsClient) {
        self.analytics = analytics
    }

    func handleSuperwallEvent(withInfo eventInfo: SuperwallEventInfo) {
        guard let event = SuperwallPurchaseClient.analyticsEvent(for: eventInfo.event) else { return }
        analytics.track(event)
    }
}
