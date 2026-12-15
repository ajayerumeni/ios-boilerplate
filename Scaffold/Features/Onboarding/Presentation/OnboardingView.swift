//
//  OnboardingView.swift
//  Scaffold
//

import SwiftUI

/// The first-run flow. A thin parent: it picks the view for the current step's kind and
/// moves between steps, and each kind is its own view in `OnboardingStepViews.swift`.
///
/// Steps replace each other with a transition rather than a navigation push, so there is no
/// stack to rebuild when a killed app resumes mid-flow, and no swipe that leaves a step
/// without going through `back()`.
struct OnboardingView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewModel: OnboardingViewModel

    init(viewModel: OnboardingViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        let step = viewModel.currentStep
        ZStack {
            Group {
                switch step.kind {
                case .info:
                    OnboardingInfoStep(
                        step: step,
                        progress: viewModel.progressFraction,
                        onBack: backAction,
                        onContinue: { viewModel.advance() },
                    )
                case let .singleChoice(options):
                    OnboardingChoiceStep(
                        step: step,
                        options: options,
                        answer: viewModel.answer(for: step.id),
                        progress: viewModel.progressFraction,
                        onBack: backAction,
                        onAnswer: { viewModel.answer($0) },
                    )
                case let .textEntry(placeholder, isOptional):
                    OnboardingTextEntryStep(
                        step: step,
                        placeholder: placeholder,
                        isOptional: isOptional,
                        answer: viewModel.answer(for: step.id),
                        progress: viewModel.progressFraction,
                        onBack: backAction,
                        onSubmit: { viewModel.answer($0) },
                        onSkip: { viewModel.skip() },
                    )
                case .notificationPriming:
                    OnboardingNotificationStep(
                        step: step,
                        progress: viewModel.progressFraction,
                        onBack: backAction,
                        enable: { await viewModel.enableNotifications() },
                        decline: { viewModel.declineNotifications() },
                    )
                case let .paywall(placement):
                    OnboardingPaywallStep(
                        step: step,
                        placement: placement,
                        params: viewModel.paywallParams,
                        onResult: { viewModel.paywallClosed($0) },
                    )
                }
            }
            // A container per step, named by the step's id rather than its copy, so a UI test
            // can wait for a step and scope its queries to it while the previous one leaves.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("onboardingStep.\(step.id.rawValue)")
            // A new identity per step: each starts with fresh state seeded from its stored
            // answer, and the change is what drives the transition.
            .id(step.id)
            .transition(stepTransition)
        }
        .animation(theme.motion.resolve(theme.motion.standard, reduceMotion: reduceMotion), value: step.id)
        .background(theme.color.background)
        .onAppear { viewModel.didAppear() }
    }

    /// `nil` hides the back button.
    private var backAction: (() -> Void)? {
        guard viewModel.canGoBack else { return nil }
        let viewModel = viewModel
        return { viewModel.back() }
    }

    /// The arriving step slides in from the side it is coming from; the leaving one only
    /// fades, which reads correctly whichever way the user went.
    private var stepTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let edge: Edge = viewModel.isMovingBack ? .leading : .trailing
        return .asymmetric(insertion: .move(edge: edge).combined(with: .opacity), removal: .opacity)
    }
}

// MARK: - Previews

#Preview("Welcome") {
    OnboardingView(viewModel: .preview(at: .welcome))
}

#Preview("Choice") {
    OnboardingView(viewModel: .preview(at: .source))
}

#Preview("Choice — dark") {
    OnboardingView(viewModel: .preview(at: .goal))
        .preferredColorScheme(.dark)
}

#Preview("Text entry") {
    OnboardingView(viewModel: .preview(at: .creatorCode))
}

#Preview("Notifications") {
    OnboardingView(viewModel: .preview(at: .notifications))
}
