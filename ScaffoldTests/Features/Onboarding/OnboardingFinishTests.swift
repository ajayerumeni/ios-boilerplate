//
//  OnboardingFinishTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// The notification step, the paywall step and what "onboarded" means at launch.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct OnboardingFinishTests {
    private let harness = OnboardingHarness()

    // MARK: - Notification permission

    @Test func `turning notifications on asks, reports the grant and moves on`() async {
        let notifications = FakeNotificationScheduler(grant: true)
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 4), notifications: notifications)

        await viewModel.enableNotifications()

        #expect(notifications.requested)
        #expect(viewModel.currentStep.id == .paywall)
        #expect(harness.analytics.events.contains(harness.permission(granted: true, choice: "enable")))
    }

    @Test func `a denied prompt is reported as not granted and still moves on`() async {
        let notifications = FakeNotificationScheduler(grant: false)
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 4), notifications: notifications)

        await viewModel.enableNotifications()

        #expect(notifications.requested)
        #expect(viewModel.currentStep.id == .paywall)
        #expect(harness.analytics.events.contains(harness.permission(granted: false, choice: "enable")))
    }

    @Test func `not now never shows the system prompt`() {
        let notifications = FakeNotificationScheduler()
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 4), notifications: notifications)

        viewModel.declineNotifications()

        #expect(!notifications.requested)
        #expect(viewModel.currentStep.id == .paywall)
        #expect(harness.analytics.events.contains(harness.permission(granted: false, choice: "not_now")))
    }

    @Test func `the permission is not an answer`() async {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 4))

        await viewModel.enableNotifications()

        #expect(viewModel.paywallParams.isEmpty)
        #expect(harness.analytics.registered.isEmpty)
        #expect(harness.purchases.attributes.isEmpty)
    }

    @Test func `the permission buttons do nothing on another step`() async {
        let notifications = FakeNotificationScheduler()
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 1), notifications: notifications)

        await viewModel.enableNotifications()
        viewModel.declineNotifications()

        #expect(!notifications.requested)
        #expect(viewModel.currentStep.id == .goal)
        #expect(harness.analytics.events.isEmpty)
    }

    // MARK: - Finishing

    @Test(arguments: [
        (PaywallOutcome.purchased, "purchased"),
        (PaywallOutcome.restored, "restored"),
        (PaywallOutcome.declined, "declined"),
        (PaywallOutcome.unavailable, "unavailable"),
    ])
    func `every paywall outcome finishes the flow`(outcome: PaywallOutcome, reported: String) {
        harness.now = Date(timeIntervalSince1970: 1000)
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 5))
        viewModel.didAppear()
        harness.now = Date(timeIntervalSince1970: 1090)

        viewModel.paywallClosed(outcome)

        #expect(viewModel.isFinished)
        #expect(harness.finishCount == 1)
        #expect(OnboardingViewModel.isComplete(in: harness.store))
        #expect(harness.storedProgress?.completedAt == Date(timeIntervalSince1970: 1090))
        #expect(
            harness.analytics.events.last == AnalyticsEvent(
                .onboardingCompleted,
                properties: ["flow_version": "test-1", "duration_s": "90", "paywall_outcome": reported],
            ),
        )
    }

    @Test func `a second close does not finish twice`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 5))

        viewModel.paywallClosed(.declined)
        viewModel.paywallClosed(.purchased)

        #expect(harness.finishCount == 1)
        #expect(harness.analytics.eventNames.count(where: { $0 == .onboardingCompleted }) == 1)
    }

    @Test func `nothing moves once finished`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 5))
        viewModel.paywallClosed(.declined)

        viewModel.advance()

        #expect(viewModel.currentStep.id == .paywall)
        #expect(harness.finishCount == 1)
    }

    @Test func `a paywall close on another step is ignored`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 1))

        viewModel.paywallClosed(.declined)

        #expect(!viewModel.isFinished)
        #expect(harness.finishCount == 0)
        #expect(!OnboardingViewModel.isComplete(in: harness.store))
    }

    @Test func `a flow without a paywall finishes after its last step`() {
        let viewModel = harness.makeViewModel(flow: OnboardingHarness.requiredTextFlow)

        viewModel.answer("SAM10")

        #expect(viewModel.isFinished)
        #expect(harness.finishCount == 1)
        #expect(harness.analytics.events.last?.name == .onboardingCompleted)
        #expect(harness.analytics.events.last?.properties["paywall_outcome"] == nil)
    }

    @Test func `is not complete before finishing`() {
        #expect(!OnboardingViewModel.isComplete(in: harness.store))

        harness.makeViewModel().advance()

        #expect(!OnboardingViewModel.isComplete(in: harness.store))
    }

    @Test func `stays complete when the flow version changes`() {
        harness.makeViewModel(stored: harness.progress(at: 5)).paywallClosed(.declined)

        let newFlow = OnboardingFlow(version: "test-2", steps: OnboardingHarness.flow.steps)
        _ = harness.makeViewModel(flow: newFlow)

        #expect(OnboardingViewModel.isComplete(in: harness.store))
    }

    // MARK: - The shipped flow

    @Test func `the standard flow has unique steps and ends at the onboarding paywall`() {
        let steps = OnboardingFlow.standard.steps

        #expect(!OnboardingFlow.standard.version.isEmpty)
        #expect(Set(steps.map(\.id)).count == steps.count)
        #expect(steps.last?.kind == .paywall(.onboardingComplete))
    }

    @Test func `every standard choice step offers distinct options`() {
        for step in OnboardingFlow.standard.steps {
            guard case let .singleChoice(options) = step.kind else { continue }
            #expect(options.count >= 2, "\(step.id)")
            #expect(Set(options.map(\.id)).count == options.count, "\(step.id)")
        }
    }
}
