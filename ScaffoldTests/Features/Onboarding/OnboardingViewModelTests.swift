//
//  OnboardingViewModelTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// Moving through the flow, recording answers, and resuming after a kill. Permission and
/// finishing are in `OnboardingFinishTests`.
@Suite(.timeLimit(.minutes(1)))
@MainActor
struct OnboardingViewModelTests {
    private let harness = OnboardingHarness()

    // MARK: - Starting and moving

    @Test func `starts on the first step with no progress bar and no way back`() {
        let viewModel = harness.makeViewModel()

        #expect(viewModel.currentStep.id == .welcome)
        #expect(viewModel.progressFraction == nil)
        #expect(!viewModel.canGoBack)
        #expect(!viewModel.isFinished)
    }

    @Test func `appearing records the screen and the first step once`() {
        let viewModel = harness.makeViewModel()

        viewModel.didAppear()
        viewModel.didAppear()

        #expect(harness.analytics.screens == [.onboarding])
        #expect(harness.analytics.events == [harness.viewed(.welcome, at: 0)])
    }

    @Test func `advance moves on, stores the position and records the new step`() {
        let viewModel = harness.makeViewModel()
        viewModel.didAppear()

        viewModel.advance()

        #expect(viewModel.currentStep.id == .goal)
        #expect(viewModel.progressFraction == 0.2)
        #expect(viewModel.canGoBack)
        #expect(!viewModel.isMovingBack)
        #expect(harness.storedProgress?.currentIndex == 1)
        #expect(harness.analytics.events == [harness.viewed(.welcome, at: 0), harness.viewed(.goal, at: 1)])
    }

    @Test func `back returns to the previous step with its answer and records it as viewed`() {
        let viewModel = harness.makeViewModel()
        viewModel.didAppear()
        viewModel.advance()
        viewModel.answer("learn")

        viewModel.back()

        #expect(viewModel.currentStep.id == .goal)
        #expect(viewModel.isMovingBack)
        #expect(viewModel.answer(for: .goal) == "learn")
        #expect(harness.storedProgress?.currentIndex == 1)
        #expect(harness.analytics.events.last == harness.viewed(.goal, at: 1))
    }

    @Test func `back does nothing on the first step`() {
        let viewModel = harness.makeViewModel()

        viewModel.back()

        #expect(viewModel.currentStep.id == .welcome)
        #expect(harness.storedProgress == nil)
    }

    @Test func `the paywall step has no way back`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 5))

        viewModel.back()

        #expect(!viewModel.canGoBack)
        #expect(viewModel.currentStep.id == .paywall)
        #expect(viewModel.progressFraction == 1)
    }

    // MARK: - Answers

    @Test func `a choice is stored, reported, registered and sent as an onboarding attribute`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 1))

        viewModel.answer("learn")

        #expect(viewModel.currentStep.id == .source)
        #expect(harness.storedProgress?.answers == ["goal": "learn"])
        #expect(harness.analytics.events.contains(harness.answered(.goal, at: 1, answer: "learn")))
        #expect(harness.analytics.registered == ["onboarding_goal": "learn"])
        #expect(harness.purchases.attributes == [.onboardingAnswer("goal"): .string("learn")])
    }

    @Test func `the source answer is sent as the self-reported source`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 2))

        viewModel.answer("tiktok")

        #expect(harness.analytics.registered == ["onboarding_source": "tiktok"])
        #expect(harness.purchases.attributes == [.selfReportedSource: .string("tiktok")])
    }

    @Test func `an option the step does not offer is ignored`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 1))

        viewModel.answer("not-an-option")

        #expect(viewModel.currentStep.id == .goal)
        #expect(harness.analytics.events.isEmpty)
        #expect(harness.purchases.attributes.isEmpty)
    }

    @Test func `an answer on a step that takes none is ignored`() {
        let viewModel = harness.makeViewModel()

        viewModel.answer("habit")

        #expect(viewModel.currentStep.id == .welcome)
        #expect(viewModel.paywallParams.isEmpty)
    }

    @Test func `a creator code is trimmed, upper-cased and sent as the creator code`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 3))

        viewModel.answer("  sam10 \n")

        #expect(viewModel.currentStep.id == .notifications)
        #expect(viewModel.answer(for: .creatorCode) == "SAM10")
        #expect(harness.analytics.registered == ["onboarding_creator_code": "SAM10"])
        #expect(harness.purchases.attributes == [.creatorCode: .string("SAM10")])
    }

    @Test func `skipping an optional step records nothing and drops an earlier answer`() {
        var stored = harness.progress(at: 3)
        stored.answers = ["creator_code": "SAM10"]
        let viewModel = harness.makeViewModel(stored: stored)

        viewModel.skip()

        #expect(viewModel.currentStep.id == .notifications)
        #expect(viewModel.answer(for: .creatorCode) == nil)
        #expect(!harness.analytics.eventNames.contains(.onboardingStepAnswered))
        #expect(harness.purchases.attributes.isEmpty)
    }

    @Test func `blank text on an optional step counts as skip`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 3))

        viewModel.answer("   ")

        #expect(viewModel.currentStep.id == .notifications)
        #expect(harness.purchases.attributes.isEmpty)
    }

    @Test func `blank text on a required step is ignored, and it cannot be skipped`() {
        let viewModel = harness.makeViewModel(flow: OnboardingHarness.requiredTextFlow)

        viewModel.answer(" ")
        viewModel.skip()

        #expect(viewModel.currentStep.id == .creatorCode)
        #expect(viewModel.answer(for: .creatorCode) == nil)
    }

    @Test func `the paywall gets the answers as params`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 1))

        viewModel.answer("habit")
        viewModel.answer("friend_or_family")
        viewModel.answer("sam10")

        #expect(viewModel.paywallParams == ["goal": "habit", "source": "friend_or_family", "creator_code": "SAM10"])
    }

    // MARK: - Resuming

    @Test func `a new view model resumes where the last one stopped, with its answers`() {
        let first = harness.makeViewModel()
        first.advance()
        first.answer("habit")
        first.answer("youtube")

        let resumed = harness.makeViewModel()

        #expect(resumed.currentStep.id == .creatorCode)
        #expect(resumed.answer(for: .goal) == "habit")
        #expect(resumed.answer(for: .source) == "youtube")
    }

    @Test func `progress from another flow version restarts at the first step and keeps the answers`() {
        var stored = OnboardingProgress(flowVersion: "old")
        stored.currentIndex = 4
        stored.answers = ["goal": "habit"]

        let viewModel = harness.makeViewModel(stored: stored)

        #expect(viewModel.currentStep.id == .welcome)
        #expect(viewModel.answer(for: .goal) == "habit")
        #expect(harness.crashReporter.captured.isEmpty)
    }

    @Test func `an index outside the same flow version restarts and is reported`() {
        let viewModel = harness.makeViewModel(stored: harness.progress(at: 42))

        #expect(viewModel.currentStep.id == .welcome)
        #expect(harness.crashReporter.captured.map(\.context) == ["Onboarding.resume"])
    }

    @Test func `the start time survives a relaunch`() {
        harness.now = Date(timeIntervalSince1970: 1000)
        harness.makeViewModel().didAppear()
        harness.now = Date(timeIntervalSince1970: 5000)

        harness.makeViewModel().didAppear()

        #expect(harness.storedProgress?.startedAt == Date(timeIntervalSince1970: 1000))
    }
}
