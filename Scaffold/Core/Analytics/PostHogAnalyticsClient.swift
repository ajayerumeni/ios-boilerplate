//
//  PostHogAnalyticsClient.swift
//  Scaffold
//

import Foundation
import PostHog

/// `PostHogSDK` is not `Sendable` and locks its own state.
final nonisolated class PostHogAnalyticsClient: AnalyticsClient, FeatureFlagClient, Sendable {
    private let projectToken: String
    private let host: String
    private let environment: BuildEnvironment

    init(projectToken: String, host: String, environment: BuildEnvironment = .current) {
        self.projectToken = projectToken
        self.host = host
        self.environment = environment
    }

    // MARK: AnalyticsClient

    /// Calls made before this are ignored by the SDK, and flag reads answer the default.
    func start() {
        PostHogSDK.shared.setup(makeConfig())
        PostHogSDK.shared.register(["environment": environment.name])
    }

    func identify(userID: String, traits: [String: String]) {
        PostHogSDK.shared.identify(userID, userProperties: traits)
    }

    func track(_ event: AnalyticsEvent) {
        PostHogSDK.shared.capture(event.name.rawValue, properties: event.properties)
    }

    func screen(_ screen: AnalyticsScreen) {
        PostHogSDK.shared.screen(screen.rawValue)
    }

    func reset() {
        PostHogSDK.shared.reset()
    }

    func setCollectionEnabled(_ isEnabled: Bool) {
        if isEnabled {
            PostHogSDK.shared.optIn()
        } else {
            PostHogSDK.shared.optOut()
        }
    }

    var distinctID: String? {
        PostHogSDK.shared.getDistinctId()
    }

    // MARK: FeatureFlagClient

    /// Flags are cached on disk, so the declared default applies only before the first
    /// response on a fresh install, or for a key the server does not know.
    func isEnabled(_ flag: FeatureFlag) -> Bool {
        PostHogSDK.shared.isFeatureEnabled(flag.rawValue, defaultValue: flag.defaultValue)
    }

    // MARK: Setup

    private func makeConfig() -> PostHogConfig {
        let config = PostHogConfig(projectToken: projectToken, host: host)
        config.debug = environment == .development

        // A billing decision, so explicit: events are billed per event and anonymous ones
        // cost less, which holds until `identify` creates a person profile.
        config.personProfiles = .identifiedOnly
        // The UIKit swizzle sees `UIHostingController`, not screens. SwiftUI screens
        // report themselves through `AnalyticsClient.screen(_:)` instead.
        config.captureScreenViews = false
        // Surveys default to on; off until there is one to show.
        config.surveys = false
        // Leave `errorTrackingConfig.autoCapture` off: Sentry owns the crash signal handlers.
        return config
    }
}
