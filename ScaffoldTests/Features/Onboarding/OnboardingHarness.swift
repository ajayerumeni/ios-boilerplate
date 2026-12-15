//
//  OnboardingHarness.swift
//  ScaffoldTests
//

import Foundation
@testable import Scaffold

/// Everything an onboarding view model talks to, recorded, plus the events it should send.
///
/// The tests run against `flow` rather than `OnboardingFlow.standard`, whose copy and options
/// every app rewrites; the standard flow gets invariant checks instead.
@MainActor
final class OnboardingHarness {
    /// One step of each kind, in the standard order, so indexes in the tests read the same
    /// as the shipped flow's.
    static let flow = OnboardingFlow(
        version: "test-1",
        steps: [
            OnboardingStep(id: .welcome, title: "Welcome", kind: .info),
            OnboardingStep(
                id: .goal,
                title: "Goal",
                kind: .singleChoice([
                    OnboardingOption(id: "habit", title: "Habit"),
                    OnboardingOption(id: "learn", title: "Learn"),
                ]),
            ),
            OnboardingStep(
                id: .source,
                title: "Source",
                kind: .singleChoice([
                    OnboardingOption(id: "tiktok", title: "TikTok"),
                    OnboardingOption(id: "youtube", title: "YouTube"),
                    OnboardingOption(id: "friend_or_family", title: "Friend or family"),
                ]),
            ),
            OnboardingStep(id: .notifications, title: "Reminders", kind: .notificationPriming),
            OnboardingStep(id: .paywall, title: "Done", kind: .paywall(.onboardingComplete)),
        ],
    )

    /// A single choice step and no paywall.
    static let noPaywallFlow = OnboardingFlow(
        version: "test-no-paywall",
        steps: [
            OnboardingStep(
                id: .goal,
                title: "Goal",
                kind: .singleChoice([
                    OnboardingOption(id: "habit", title: "Habit"),
                    OnboardingOption(id: "learn", title: "Learn"),
                ]),
            ),
        ],
    )

    let store = InMemoryStore()
    let analytics = SpyAnalyticsClient()
    let purchases = FakePurchaseClient()
    let crashReporter = SpyCrashReporter()
    /// What the view model reads as the current time.
    var now = Date(timeIntervalSince1970: 0)
    private(set) var finishCount = 0

    var storedProgress: OnboardingProgress? {
        store.value(forKey: .onboardingProgress)
    }

    /// A view model over `flow`, resuming from `stored` when given, as a relaunch would.
    func makeViewModel(
        flow: OnboardingFlow = OnboardingHarness.flow,
        stored: OnboardingProgress? = nil,
        notifications: FakeNotificationScheduler = FakeNotificationScheduler(),
    ) -> OnboardingViewModel {
        if let stored {
            store.set(stored, forKey: .onboardingProgress)
        }
        return OnboardingViewModel(
            flow: flow,
            store: store,
            analytics: analytics,
            purchases: purchases,
            notifications: notifications,
            crashReporter: crashReporter,
            now: { self.now },
            onFinish: { self.finishCount += 1 },
        )
    }

    /// Stored progress on step `index` of `flow`, with nothing answered.
    func progress(at index: Int) -> OnboardingProgress {
        var progress = OnboardingProgress(flowVersion: Self.flow.version)
        progress.currentIndex = index
        return progress
    }

    // MARK: - Expected events

    func viewed(_ step: OnboardingStepID, at index: Int) -> AnalyticsEvent {
        AnalyticsEvent(.onboardingStepViewed, properties: stepProperties(step, at: index))
    }

    func answered(_ step: OnboardingStepID, at index: Int, answer: String) -> AnalyticsEvent {
        var properties = stepProperties(step, at: index)
        properties["answer"] = answer
        return AnalyticsEvent(.onboardingStepAnswered, properties: properties)
    }

    func permission(granted: Bool, choice: String) -> AnalyticsEvent {
        var properties = stepProperties(.notifications, at: 3)
        properties["granted"] = String(granted)
        properties["choice"] = choice
        return AnalyticsEvent(.notificationPermissionAnswered, properties: properties)
    }

    private func stepProperties(_ step: OnboardingStepID, at index: Int) -> [String: String] {
        ["step": step.rawValue, "index": String(index), "flow_version": Self.flow.version]
    }
}
