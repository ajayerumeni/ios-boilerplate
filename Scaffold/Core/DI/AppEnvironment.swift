//
//  AppEnvironment.swift
//  Scaffold
//

import Foundation

/// The composition root: maps build-time configuration onto one implementation of each
/// cross-cutting client.
///
/// The mapping is total — every key is either present, selecting the vendor client, or
/// absent, selecting the no-op one — and it is the single place that decision is made.
/// Scattering `if apiKey != nil` across call sites is how a clone with no keys ends up
/// talking to a vendor anyway.
///
/// Nothing here starts an SDK. Selection and initialisation are deliberately separate:
/// constructing an `AppEnvironment` opens no connection, reads no device identifiers and
/// schedules no timers, which is what lets tests build the real clients to assert wiring.
nonisolated struct AppEnvironment: Sendable {
    let config: AppConfig
    let analyticsClient: any AnalyticsClient
    let featureFlagClient: any FeatureFlagClient
    let crashReporter: any CrashReporter
    let keyValueStore: any KeyValueStore
    let purchaseClient: any PurchaseClient
    /// Not a vendor, so a clone with no keys still schedules reminders. Only
    /// `DISABLE_INTEGRATIONS` swaps it for the no-op, which keeps test runs off the system prompt.
    let notificationScheduler: any NotificationScheduling
    /// `nil` until `API_BASE_URL` is set, which is what puts the repository on sample data.
    let httpClient: HTTPClient?

    /// Whether there is anything to sell. Distinct from entitlement: a build with no
    /// Superwall key has no paywall to present, so a hard paywall would be a dead end
    /// with no exit. The gate downgrades to a dismissible presentation in that case.
    let isPurchasingConfigured: Bool

    init(config: AppConfig) {
        self.config = config
        let postHog = Self.makePostHogClient(config: config)
        analyticsClient = postHog ?? NoOpAnalyticsClient()
        featureFlagClient = postHog ?? NoOpFeatureFlagClient()
        crashReporter = Self.makeCrashReporter(config: config)
        keyValueStore = UserDefaultsKeyValueStore(appGroupID: config.appGroupID)
        purchaseClient = Self.makePurchaseClient(config: config, analytics: analyticsClient)
        notificationScheduler = config.areIntegrationsDisabled
            ? NoOpNotificationScheduler()
            : UserNotificationScheduler()
        httpClient = config.apiBaseURL.map { HTTPClient(baseURL: $0, userAgent: DeviceInfo.current().userAgent) }
        isPurchasingConfigured = config.superwallAPIKey != nil
    }

    /// One PostHog instance serves analytics and flags, so both read the same identity.
    private static func makePostHogClient(config: AppConfig) -> PostHogAnalyticsClient? {
        guard let projectToken = config.postHogAPIKey else { return nil }
        return PostHogAnalyticsClient(projectToken: projectToken, host: config.postHogHost)
    }

    /// Superwall forwards its paywall and transaction events through `analytics`.
    private static func makePurchaseClient(config: AppConfig, analytics: any AnalyticsClient) -> any PurchaseClient {
        guard let apiKey = config.superwallAPIKey else {
            return NoOpPurchaseClient()
        }
        return SuperwallPurchaseClient(apiKey: apiKey, analytics: analytics)
    }

    private static func makeCrashReporter(config: AppConfig) -> any CrashReporter {
        guard let dsn = config.sentryDSN else {
            return NoOpCrashReporter()
        }
        return SentryCrashReporter(dsn: dsn)
    }
}
