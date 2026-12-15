//
//  AppEnvironmentTests.swift
//  ScaffoldTests
//

import Foundation
import SuperwallKit
import Testing
@testable import Scaffold

/// Guards the invariant that makes a fresh clone safe: with no keys configured, every
/// client is a no-op and no vendor SDK is ever constructed.
///
/// The assertions are on concrete types rather than on behaviour because behaviour is
/// precisely what must not happen — a test that "proved" PostHog was wired by capturing
/// an event would have to start PostHog to do it. Every real client defers SDK
/// initialisation past `init`, so constructing one here reaches no vendor.
struct AppEnvironmentTests {
    private static let unconfigured = AppConfig(superwallAPIKey: nil, sentryDSN: nil, postHogAPIKey: nil)

    /// Reflects over the stored properties so a client added later is covered without
    /// editing this test. Only the properties named here are exempt.
    @Test func `no keys holds only no-op vendor clients`() {
        // The notification scheduler is a system service, not a vendor: a clone with no keys
        // still schedules reminders. `DISABLE_INTEGRATIONS` is what swaps it, pinned below.
        let notVendorClients: Set = [
            "config", "keyValueStore", "httpClient", "isPurchasingConfigured", "notificationScheduler",
        ]
        let environment = AppEnvironment(config: Self.unconfigured)

        let clients = Mirror(reflecting: environment).children.filter { !notVendorClients.contains($0.label ?? "") }

        #expect(clients.isEmpty == false)
        for client in clients {
            #expect(String(describing: type(of: client.value)).hasPrefix("NoOp"), "\(client.label ?? "")")
        }
        #expect(environment.isPurchasingConfigured == false)
        #expect(environment.httpClient == nil)
    }

    /// Hosted unit tests run inside the app, and Debug reads `Secrets.xcconfig`. The test
    /// plan sets `DISABLE_INTEGRATIONS` so a keyed clone's `make test` boots no vendor.
    @Test func `the test host resolves no vendor key`() {
        let config = AppConfig()

        #expect(config.superwallAPIKey == nil)
        #expect(config.sentryDSN == nil)
        #expect(config.postHogAPIKey == nil)
    }

    @Test func `DISABLE_INTEGRATIONS resolves configured vendor keys and the API base URL to nil`() throws {
        let bundle = try TemporaryBundle(infoPlist: [
            AppConfig.Key.apiBaseURL.rawValue: "https://api.example.com",
            AppConfig.Key.superwallAPIKey.rawValue: "pk_example",
            AppConfig.Key.sentryDSN.rawValue: "https://k@o0.ingest.sentry.io/0",
            AppConfig.Key.postHogAPIKey.rawValue: "phc_example",
        ])
        defer { bundle.remove() }

        let enabled = AppConfig(bundle: bundle.bundle, processEnvironment: [:])
        let disabled = AppConfig(bundle: bundle.bundle, processEnvironment: ["DISABLE_INTEGRATIONS": "1"])

        #expect(enabled.apiBaseURL != nil)
        #expect(enabled.superwallAPIKey != nil && enabled.sentryDSN != nil && enabled.postHogAPIKey != nil)
        #expect(disabled.apiBaseURL == nil)
        #expect(disabled.superwallAPIKey == nil)
        #expect(disabled.sentryDSN == nil)
        #expect(disabled.postHogAPIKey == nil)
    }

    /// A test run must never reach the system notification prompt.
    @Test func `DISABLE_INTEGRATIONS selects the no-op notification scheduler`() {
        let enabled = AppEnvironment(config: Self.unconfigured)
        let disabled = AppEnvironment(config: AppConfig(
            superwallAPIKey: nil,
            sentryDSN: nil,
            postHogAPIKey: nil,
            areIntegrationsDisabled: true,
        ))

        #expect(enabled.notificationScheduler is UserNotificationScheduler)
        #expect(disabled.notificationScheduler is NoOpNotificationScheduler)
        #expect(AppConfig(processEnvironment: ["DISABLE_INTEGRATIONS": "1"]).areIntegrationsDisabled)
    }

    /// An unset xcconfig variable reaches Info.plist as `""`, not as a missing key.
    @Test func `empty and whitespace-only plist values read as unconfigured`() throws {
        let bundle = try TemporaryBundle(infoPlist: [
            AppConfig.Key.apiBaseURL.rawValue: "",
            AppConfig.Key.superwallAPIKey.rawValue: " ",
            AppConfig.Key.sentryDSN.rawValue: "",
            AppConfig.Key.postHogAPIKey.rawValue: " \n",
            AppConfig.Key.postHogHost.rawValue: "",
            AppConfig.Key.appGroupID.rawValue: "\t",
        ])
        defer { bundle.remove() }

        let config = AppConfig(bundle: bundle.bundle, processEnvironment: [:])

        #expect(config.apiBaseURL == nil)
        #expect(config.superwallAPIKey == nil)
        #expect(config.sentryDSN == nil)
        #expect(config.postHogAPIKey == nil)
        #expect(config.postHogHost == AppConfig.postHogDefaultHost)
        #expect(config.appGroupID == nil)
    }

    @Test func `a Superwall key selects the Superwall purchase client`() {
        let config = AppConfig(superwallAPIKey: "pk_example", sentryDSN: nil, postHogAPIKey: nil)
        let environment = AppEnvironment(config: config)

        #expect(environment.purchaseClient is SuperwallPurchaseClient)
        #expect(environment.isPurchasingConfigured)
        #expect(!Superwall.isInitialized)
    }

    /// Flags and events must share one identity, so they come from one instance.
    @Test func `a PostHog key serves flags and analytics from the same instance`() {
        let environment = AppEnvironment(config: AppConfig(
            superwallAPIKey: nil,
            sentryDSN: nil,
            postHogAPIKey: "phc_example",
        ))

        let analytics = environment.analyticsClient as? PostHogAnalyticsClient
        let flags = environment.featureFlagClient as? PostHogAnalyticsClient
        #expect(analytics != nil)
        #expect(analytics === flags)
    }

    @Test func `a Sentry DSN selects the Sentry crash reporter`() {
        let config = AppConfig(
            superwallAPIKey: nil,
            sentryDSN: "https://examplePublicKey@o0.ingest.sentry.io/0",
            postHogAPIKey: nil,
        )

        #expect(AppEnvironment(config: config).crashReporter is SentryCrashReporter)
    }

    /// Each key is read independently: configuring one vendor must not switch on another.
    @Test func `configuring one vendor leaves the other no-op`() {
        let config = AppConfig(superwallAPIKey: nil, sentryDSN: nil, postHogAPIKey: "phc_example")
        let environment = AppEnvironment(config: config)

        #expect(environment.analyticsClient is PostHogAnalyticsClient)
        #expect(environment.crashReporter is NoOpCrashReporter)
    }
}

/// A bundle on disk with only the given Info.plist entries.
private struct TemporaryBundle {
    let bundle: Bundle
    private let directory: URL

    init(infoPlist: [String: String]) throws {
        directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: infoPlist, format: .xml, options: 0)
            .write(to: directory.appending(path: "Info.plist"))
        bundle = try #require(Bundle(url: directory))
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
    }
}
