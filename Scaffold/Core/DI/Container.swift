//
//  Container.swift
//  Scaffold
//

import FactoryKit
import Foundation

extension Container: @retroactive AutoRegistering {
    public func autoRegister() {
        // Every client below is a singleton unless it overrides the scope. Resolving the
        // composition root twice would build a second Sentry and a second PostHog.
        manager.defaultScope = .singleton
    }
}

extension Container {
    // MARK: Environment

    var appEnvironment: Factory<AppEnvironment> {
        Factory(self) { AppEnvironment(config: AppConfig()) }
    }

    var analyticsClient: Factory<any AnalyticsClient> {
        Factory(self) { self.appEnvironment().analyticsClient }
    }

    var featureFlagClient: Factory<any FeatureFlagClient> {
        Factory(self) { self.appEnvironment().featureFlagClient }
    }

    var crashReporter: Factory<any CrashReporter> {
        Factory(self) { self.appEnvironment().crashReporter }
    }

    var keyValueStore: Factory<any KeyValueStore> {
        Factory(self) { self.appEnvironment().keyValueStore }
    }

    var purchaseClient: Factory<any PurchaseClient> {
        Factory(self) { self.appEnvironment().purchaseClient }
    }

    var notificationScheduler: Factory<any NotificationScheduling> {
        Factory(self) { self.appEnvironment().notificationScheduler }
    }

    /// Main-actor isolated, as FactoryKit's own tests register a main-actor type: members of
    /// this extension are otherwise nonisolated, and so is the registration closure.
    @MainActor
    var appRouter: Factory<AppRouter> {
        Factory(self) { AppRouter() }
    }

    var reviewPrompter: Factory<ReviewPrompter> {
        Factory(self) { ReviewPrompter(store: self.keyValueStore()) }
    }

    // MARK: User

    var userRepository: Factory<any UserRepository> {
        Factory(self) { APIUserRepository(http: self.httpClient(), store: self.keyValueStore()) }
    }

    var httpClient: Factory<HTTPClient?> {
        Factory(self) { self.appEnvironment().httpClient }
    }
}
