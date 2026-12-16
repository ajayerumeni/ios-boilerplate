//
//  AnalyticsClient.swift
//  Scaffold
//

import Foundation

/// A product analytics sink.
///
/// The protocol exists so tests can assert what a flow reports without a network
/// call or a vendor account, and so an unconfigured build reports nothing at all.
protocol AnalyticsClient: Sendable {
    /// Configures the underlying SDK. Safe to call once at launch.
    ///
    /// `installID` seeds the anonymous identity on a fresh install, so analytics and
    /// purchases name the same person before anyone signs in.
    func start(installID: UUID)
    func identify(userID: String, traits: [String: String])
    func track(_ event: AnalyticsEvent)
    /// A screen appearing. SwiftUI has no view controller to swizzle, so screens name
    /// themselves; the closed set is `AnalyticsScreen`.
    func screen(_ screen: AnalyticsScreen)
    /// Properties sent with every later event, merged into those already registered.
    /// Segmenting by an onboarding answer this way needs no person profile, which is the
    /// billed unit while `personProfiles` is `.identifiedOnly`.
    func register(_ properties: [String: String])
    func reset()
    /// A user-facing "share usage data" switch. Off means nothing is queued or sent
    /// until it is turned on again; the choice persists across launches.
    func setCollectionEnabled(_ isEnabled: Bool)
    /// The vendor's identifier for this install, for joining with other tools. `nil`
    /// when there is no vendor.
    var distinctID: String? { get }
}

/// A tracked event.
///
/// `name` is a closed set rather than a free string: an analytics schema that
/// anyone can add to silently is one nobody can query later.
///
/// `nonisolated` because purchase events are built from the paywall SDK's callbacks,
/// outside the main actor.
nonisolated struct AnalyticsEvent: Equatable, Sendable {
    let name: Name
    let properties: [String: String]

    init(_ name: Name, properties: [String: String] = [:]) {
        self.name = name
        self.properties = properties
    }

    /// There is no launch event: PostHog captures `Application Opened` itself.
    ///
    /// The paywall and transaction names follow the events Superwall emits, so a funnel
    /// reads close to the same in both dashboards; `SuperwallEventMappingTests` pins the
    /// mapping. Two are snake-cased where Superwall mixes cases: its `freeTrial_start` and
    /// `paywallResponseLoad_fail` arrive here as `free_trial_start` and
    /// `paywall_response_load_fail`.
    nonisolated enum Name: String, Sendable {
        case onboardingStepViewed = "onboarding_step_viewed"
        case onboardingStepAnswered = "onboarding_step_answered"
        case onboardingCompleted = "onboarding_completed"
        case notificationPermissionAnswered = "notification_permission_answered"
        case reviewRequested = "review_requested"
        case paywallOpened = "paywall_open"
        case paywallClosed = "paywall_close"
        case paywallDeclined = "paywall_decline"
        case transactionStarted = "transaction_start"
        case transactionCompleted = "transaction_complete"
        case transactionAbandoned = "transaction_abandon"
        case transactionFailed = "transaction_fail"
        case freeTrialStarted = "free_trial_start"
        case subscriptionStarted = "subscription_start"
        case purchasesRestored = "transaction_restore"
        case surveyResponded = "survey_response"
        case paywallLoadFailed = "paywall_response_load_fail"
        case attributionMatched = "attribution_match"
    }
}

/// Screens worth a funnel step. Same closed-set rule as `AnalyticsEvent.Name`.
nonisolated enum AnalyticsScreen: String, Sendable {
    case home = "Home"
    case onboarding = "Onboarding"
    case settings = "Settings"
}

/// Used whenever no analytics key is configured. Keeps a fresh clone green.
struct NoOpAnalyticsClient: AnalyticsClient {
    func start(installID: UUID) {}
    func identify(userID: String, traits: [String: String]) {}
    func track(_ event: AnalyticsEvent) {}
    func screen(_ screen: AnalyticsScreen) {}
    func register(_ properties: [String: String]) {}
    func reset() {}
    func setCollectionEnabled(_ isEnabled: Bool) {}
    var distinctID: String? {
        nil
    }
}
