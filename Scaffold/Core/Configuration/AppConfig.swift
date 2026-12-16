//
//  AppConfig.swift
//  Scaffold
//

import Foundation

/// Build-time configuration, read from the Info.plist entries that xcconfig
/// substitutes into.
///
/// iOS has no runtime environment to read, so configuration is baked in at build
/// time. `Config/*.xcconfig` supplies the values; `Info.plist` carries them as
/// `$(VAR)` substitutions; this type reads them back.
///
/// Every integration key is optional. An absent or empty key selects the no-op
/// implementation of its client, so a fresh clone with no `Secrets.xcconfig`
/// builds, runs, and tests green without any vendor account.
///
/// This is not a secret store. Anything here ships inside the binary and is
/// recoverable with `strings`. Keys that authorize real spend or real data belong
/// behind a backend proxy with short-lived tokens — see `docs/configuration.md`.
nonisolated struct AppConfig: Sendable {
    let apiBaseURL: URL?
    let superwallAPIKey: String?
    let sentryDSN: String?
    let postHogAPIKey: String?
    let postHogHost: String
    /// Shared container for widgets and extensions. `nil` until an app needs one.
    let appGroupID: String?
    /// Public links and identifiers shown in Settings. A `nil` hides its row, so a clone
    /// without them never ships a dead link.
    let privacyPolicyURL: URL?
    let termsOfUseURL: URL?
    let supportEmail: String?
    /// The numeric App Store ID, for the write-a-review link. Known once the app record exists.
    let appStoreID: String?
    /// `DISABLE_INTEGRATIONS=1`: besides clearing the vendor keys, system services that
    /// would show a prompt (notifications) resolve to their no-op.
    let areIntegrationsDisabled: Bool

    static let postHogDefaultHost = "https://eu.i.posthog.com"

    /// `DISABLE_INTEGRATIONS=1` resolves every vendor key and the API base URL to `nil`.
    /// Hosted unit tests run inside the app, which reads Debug's `Secrets.xcconfig`, so
    /// without it a keyed clone's tests would boot every vendor and call the real backend.
    /// The test plan and the UI tests set it.
    init(bundle: Bundle = .main, processEnvironment: [String: String] = ProcessInfo.processInfo.environment) {
        let integrationsDisabled = processEnvironment["DISABLE_INTEGRATIONS"] == "1"
        func integrationValue(_ key: Key) -> String? {
            integrationsDisabled ? nil : Self.value(for: key, in: bundle)
        }
        self.init(
            apiBaseURL: integrationValue(.apiBaseURL).flatMap(URL.init(string:)),
            superwallAPIKey: integrationValue(.superwallAPIKey),
            sentryDSN: integrationValue(.sentryDSN),
            postHogAPIKey: integrationValue(.postHogAPIKey),
            postHogHost: Self.value(for: .postHogHost, in: bundle) ?? Self.postHogDefaultHost,
            appGroupID: Self.value(for: .appGroupID, in: bundle),
            privacyPolicyURL: Self.value(for: .privacyPolicyURL, in: bundle).flatMap(URL.init(string:)),
            termsOfUseURL: Self.value(for: .termsOfUseURL, in: bundle).flatMap(URL.init(string:)),
            supportEmail: Self.value(for: .supportEmail, in: bundle),
            appStoreID: Self.value(for: .appStoreID, in: bundle),
            areIntegrationsDisabled: integrationsDisabled,
        )
    }

    init(
        apiBaseURL: URL? = nil,
        superwallAPIKey: String?,
        sentryDSN: String?,
        postHogAPIKey: String?,
        postHogHost: String = AppConfig.postHogDefaultHost,
        appGroupID: String? = nil,
        privacyPolicyURL: URL? = nil,
        termsOfUseURL: URL? = nil,
        supportEmail: String? = nil,
        appStoreID: String? = nil,
        areIntegrationsDisabled: Bool = false,
    ) {
        self.apiBaseURL = apiBaseURL
        self.superwallAPIKey = superwallAPIKey
        self.sentryDSN = sentryDSN
        self.postHogAPIKey = postHogAPIKey
        self.postHogHost = postHogHost
        self.appGroupID = appGroupID
        self.privacyPolicyURL = privacyPolicyURL
        self.termsOfUseURL = termsOfUseURL
        self.supportEmail = supportEmail
        self.appStoreID = appStoreID
        self.areIntegrationsDisabled = areIntegrationsDisabled
    }

    /// Info.plist keys populated from xcconfig. Adding a case here means adding the
    /// matching entry to `Info.plist`, and to `Config/Shared.xcconfig` for a public value
    /// or `Config/Secrets.example.xcconfig` for a vendor key.
    enum Key: String {
        case apiBaseURL = "APIBaseURL"
        case superwallAPIKey = "SuperwallAPIKey"
        case sentryDSN = "SentryDSN"
        case postHogAPIKey = "PostHogAPIKey"
        case postHogHost = "PostHogHost"
        case appGroupID = "AppGroupID"
        case privacyPolicyURL = "PrivacyPolicyURL"
        case termsOfUseURL = "TermsOfUseURL"
        case supportEmail = "SupportEmail"
        case appStoreID = "AppStoreID"
    }

    /// Treats whitespace-only values as absent. An unset xcconfig variable
    /// substitutes to an empty string rather than removing the plist entry, so
    /// "present but empty" is the normal shape of "not configured".
    private static func value(for key: Key, in bundle: Bundle) -> String? {
        guard let raw = bundle.object(forInfoDictionaryKey: key.rawValue) as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
