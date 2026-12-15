//
//  OnboardingViewModel.swift
//  Scaffold
//

import Foundation

/// Walks an `OnboardingFlow`: records answers, reports the funnel, and finishes.
///
/// Every move is stored as it happens, so the stored progress is always the step on screen,
/// with the answers given so far. That is what lets a killed app resume, and what
/// `isComplete(in:)` reads at launch.
@Observable
final class OnboardingViewModel {
    let flow: OnboardingFlow
    private(set) var progress: OnboardingProgress
    /// Which way the last move went, so the next step slides in from the matching edge.
    private(set) var isMovingBack = false

    /// The index last reported as viewed. A step re-appearing, such as under a closing
    /// paywall, is not a second view.
    @ObservationIgnored private var viewedIndex: Int?
    @ObservationIgnored private var hasAppeared = false

    private let store: any KeyValueStore
    private let analytics: any AnalyticsClient
    private let purchases: any PurchaseClient
    private let notifications: any NotificationScheduling
    private let crashReporter: any CrashReporter
    private let now: () -> Date
    private let onFinish: () -> Void

    /// - Parameter onFinish: Runs once, after the finished state is stored. The root swaps
    ///   onboarding for the app here.
    init(
        flow: OnboardingFlow = .standard,
        store: any KeyValueStore,
        analytics: any AnalyticsClient,
        purchases: any PurchaseClient,
        notifications: any NotificationScheduling,
        crashReporter: any CrashReporter = NoOpCrashReporter(),
        now: @escaping () -> Date = { Date() },
        onFinish: @escaping () -> Void,
    ) {
        precondition(!flow.steps.isEmpty, "An onboarding flow needs at least one step.")
        self.flow = flow
        self.store = store
        self.analytics = analytics
        self.purchases = purchases
        self.notifications = notifications
        self.crashReporter = crashReporter
        self.now = now
        self.onFinish = onFinish
        progress = Self.resume(store.value(forKey: .onboardingProgress), in: flow, crashReporter: crashReporter)
    }

    /// Whether this install has finished onboarding, for the root to choose its first screen.
    ///
    /// Reads `completedAt` whatever the flow version, so shipping a new flow never sends
    /// people who already finished back through it.
    static func isComplete(in store: any KeyValueStore) -> Bool {
        store.value(forKey: .onboardingProgress)?.completedAt != nil
    }

    var currentIndex: Int {
        progress.currentIndex
    }

    var currentStep: OnboardingStep {
        flow.steps[progress.currentIndex]
    }

    var isFinished: Bool {
        progress.completedAt != nil
    }

    /// `nil` on the first step, which reads as a welcome rather than question one of five.
    var progressFraction: Double? {
        guard currentIndex > 0, flow.steps.count > 1 else { return nil }
        return Double(currentIndex) / Double(flow.steps.count - 1)
    }

    /// The paywall step has no way back: it finishes the flow on every outcome.
    var canGoBack: Bool {
        guard currentIndex > 0 else { return false }
        if case .paywall = currentStep.kind {
            return false
        }
        return true
    }

    /// Campaign rules and paywall copy read these as `params.<step id>`.
    var paywallParams: [String: String] {
        progress.answers
    }

    func answer(for id: OnboardingStepID) -> String? {
        progress.answers[id.rawValue]
    }

    func didAppear() {
        if !hasAppeared {
            hasAppeared = true
            analytics.screen(.onboarding)
        }
        if progress.startedAt == nil {
            progress.startedAt = now()
            persist()
        }
        trackViewIfNew()
    }

    /// Leaves a step that records nothing, such as `.info`.
    func advance() {
        move(to: currentIndex + 1)
    }

    /// Records the answer to a choice or text step and moves on. Empty text on an optional
    /// step counts as Skip; on a required one it is ignored.
    func answer(_ value: String) {
        let step = currentStep
        let answer: String
        switch step.kind {
        case let .singleChoice(options):
            guard options.contains(where: { $0.id == value }) else { return }
            answer = value
        case .textEntry:
            answer = Self.normalized(value, for: step.id)
            guard !answer.isEmpty else {
                skip()
                return
            }
        case .info, .notificationPriming, .paywall:
            return
        }
        record(answer, for: step)
        move(to: currentIndex + 1)
    }

    /// Passes an optional text step. An answer given on an earlier visit is dropped locally;
    /// what was already sent stays sent, because analytics and attributes only merge.
    func skip() {
        guard case let .textEntry(_, isOptional) = currentStep.kind, isOptional else { return }
        progress.answers[currentStep.id.rawValue] = nil
        move(to: currentIndex + 1)
    }

    func enableNotifications() async {
        let step = currentStep
        guard case .notificationPriming = step.kind else { return }
        let index = currentIndex
        let granted = await notifications.requestAuthorization()
        trackPermission(granted: granted, choice: "enable", step: step, index: index)
        // The prompt can outlive a tap on Back; the answer still counts, the move does not.
        guard currentIndex == index else { return }
        move(to: index + 1)
    }

    func declineNotifications() {
        guard case .notificationPriming = currentStep.kind else { return }
        trackPermission(granted: false, choice: "not_now", step: currentStep, index: currentIndex)
        move(to: currentIndex + 1)
    }

    func back() {
        guard canGoBack else { return }
        move(to: currentIndex - 1)
    }

    /// The paywall step closed. Soft by default: every outcome finishes the flow.
    ///
    /// To make it hard, finish only on `.purchased`, `.restored` and `.unavailable`, and
    /// present the paywall again after `.declined`. Keep `.unavailable`: a build or storefront
    /// with nothing to sell would otherwise never leave onboarding. An outcome is what
    /// happened in the paywall, not what the user has, so anything paid still goes behind
    /// `PaywallGate`, which reads entitlement.
    func paywallClosed(_ outcome: PaywallOutcome) {
        guard case .paywall = currentStep.kind else { return }
        finish(paywallOutcome: outcome)
    }

    // MARK: - Private

    private func move(to index: Int) {
        guard !isFinished else { return }
        guard index < flow.steps.count else {
            finish(paywallOutcome: nil)
            return
        }
        isMovingBack = index < currentIndex
        progress.currentIndex = index
        persist()
        trackViewIfNew()
    }

    private func record(_ answer: String, for step: OnboardingStep) {
        progress.answers[step.id.rawValue] = answer
        var properties = stepProperties(for: step, at: currentIndex)
        properties["answer"] = answer
        analytics.track(AnalyticsEvent(.onboardingStepAnswered, properties: properties))
        // A super property rather than a person property: every later event can be split by
        // the answer without creating the person profile PostHog bills for.
        analytics.register(["onboarding_\(step.id.rawValue)": answer])
        purchases.setAttributes([Self.attribute(for: step.id): .string(answer)])
    }

    private func finish(paywallOutcome: PaywallOutcome?) {
        guard !isFinished else { return }
        let finishedAt = now()
        progress.completedAt = finishedAt
        persist()

        var properties = ["flow_version": flow.version]
        if let startedAt = progress.startedAt {
            properties["duration_s"] = String(max(0, Int(finishedAt.timeIntervalSince(startedAt).rounded())))
        }
        if let paywallOutcome {
            properties["paywall_outcome"] = paywallOutcome.analyticsValue
        }
        analytics.track(AnalyticsEvent(.onboardingCompleted, properties: properties))
        onFinish()
    }

    private func trackPermission(granted: Bool, choice: String, step: OnboardingStep, index: Int) {
        var properties = stepProperties(for: step, at: index)
        properties["granted"] = String(granted)
        properties["choice"] = choice
        analytics.track(AnalyticsEvent(.notificationPermissionAnswered, properties: properties))
    }

    private func trackViewIfNew() {
        guard viewedIndex != currentIndex else { return }
        viewedIndex = currentIndex
        analytics.track(
            AnalyticsEvent(.onboardingStepViewed, properties: stepProperties(for: currentStep, at: currentIndex)),
        )
    }

    private func stepProperties(for step: OnboardingStep, at index: Int) -> [String: String] {
        ["step": step.id.rawValue, "index": String(index), "flow_version": flow.version]
    }

    private func persist() {
        store.set(progress, forKey: .onboardingProgress)
    }

    /// The stored progress, if it still fits `flow`.
    ///
    /// Another version's index counts different steps, so it restarts from the first step,
    /// keeping the answers so earlier choices show as selected. An index out of range for
    /// the same version means the steps changed without a new `version`, which is a defect.
    private static func resume(
        _ stored: OnboardingProgress?,
        in flow: OnboardingFlow,
        crashReporter: any CrashReporter,
    ) -> OnboardingProgress {
        guard var progress = stored else {
            return OnboardingProgress(flowVersion: flow.version)
        }
        if progress.flowVersion != flow.version {
            progress.flowVersion = flow.version
            progress.currentIndex = 0
        } else if !flow.steps.indices.contains(progress.currentIndex) {
            crashReporter.report(
                ScaffoldError(
                    message: "Stored onboarding index \(progress.currentIndex) is outside flow version \(flow.version).",
                ),
                context: "Onboarding.resume",
            )
            progress.currentIndex = 0
        }
        return progress
    }

    /// Codes are typed in any case but belong to one creator, so `sam10` and `SAM10` must
    /// not split that creator's conversions in two.
    private static func normalized(_ text: String, for id: OnboardingStepID) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return id == .creatorCode ? trimmed.uppercased() : trimmed
    }

    /// Source and creator code have their own attribute keys, which audiences and the
    /// attribution docs name; every other answer is `onboarding_<step id>`.
    private static func attribute(for id: OnboardingStepID) -> UserAttribute {
        switch id {
        case .source: .selfReportedSource
        case .creatorCode: .creatorCode
        default: .onboardingAnswer(id.rawValue)
        }
    }
}

extension PaywallOutcome {
    fileprivate var analyticsValue: String {
        switch self {
        case .purchased: "purchased"
        case .restored: "restored"
        case .declined: "declined"
        case .unavailable: "unavailable"
        }
    }
}

nonisolated extension StorageKey where Value == OnboardingProgress {
    static var onboardingProgress: StorageKey<OnboardingProgress> {
        .init("onboarding.progress")
    }
}

extension OnboardingViewModel {
    /// A view model on `step` of the standard flow, for `#Preview`. Nothing it records
    /// leaves the preview.
    static func preview(at step: OnboardingStepID) -> OnboardingViewModel {
        let viewModel = OnboardingViewModel(
            store: UserDefaultsKeyValueStore(),
            analytics: NoOpAnalyticsClient(),
            purchases: NoOpPurchaseClient(),
            notifications: NoOpNotificationScheduler(),
            onFinish: {},
        )
        viewModel.progress.currentIndex = viewModel.flow.steps.firstIndex { $0.id == step } ?? 0
        return viewModel
    }
}
