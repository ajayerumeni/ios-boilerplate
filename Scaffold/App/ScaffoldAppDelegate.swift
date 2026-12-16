//
//  ScaffoldAppDelegate.swift
//  Scaffold
//

import FactoryKit
import UIKit
import UserNotifications

final class ScaffoldAppDelegate: NSObject, UIApplicationDelegate {
    /// `UNUserNotificationCenter.delegate` is weak; this keeps the handler alive.
    private var notificationTapHandler: NotificationTapHandler?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil,
    ) -> Bool {
        // Vendor SDKs start here rather than in their initialisers, so constructing the
        // composition root stays free of side effects and tests can build the real clients
        // without booting anything. With no keys configured these resolve to no-ops and
        // nothing starts at all.
        //
        // Order matters:
        // - the crash reporter goes first, so a crash in any later start is itself reported;
        // - the usage-data choice reaches Superwall before it configures, and PostHog after
        //   it starts, because PostHog's opt-out needs a configured SDK;
        // - analytics starts before purchases, which hands Superwall PostHog's distinct id.
        let container = Container.shared
        let store = container.keyValueStore()
        let crashReporter = container.crashReporter()
        let analytics = container.analyticsClient()
        let purchases = container.purchaseClient()
        let installID = InstallIdentity(store: store).id()
        let sharesUsageData = SettingsViewModel.isSharingUsageData(in: store)

        crashReporter.start()
        purchases.setAnalyticsEnabled(sharesUsageData)
        analytics.start(installID: installID)
        analytics.setCollectionEnabled(sharesUsageData)
        purchases.start(installID: installID)
        container.reviewPrompter().recordLaunch()

        // No SDK links a Sentry issue to a PostHog person on iOS, so the join key is
        // set by hand. Searching Sentry by this tag finds the session replay and funnel
        // for the person who crashed.
        crashReporter.setTag("posthog.distinct_id", value: analytics.distinctID)

        // Assigned before launch finishes, or a tap that launched the app is never delivered.
        let router = container.appRouter()
        let tapHandler = NotificationTapHandler { url in
            if let link = DeepLink(url: url) {
                router.open(link)
            }
        }
        notificationTapHandler = tapHandler
        UNUserNotificationCenter.current().delegate = tapHandler
        return true
    }
}
