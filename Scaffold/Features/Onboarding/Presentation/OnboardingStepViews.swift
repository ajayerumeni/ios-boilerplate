//
//  OnboardingStepViews.swift
//  Scaffold
//

import Foundation
import SwiftUI

// MARK: - Step kinds

/// `.info`: copy, an optional symbol and Continue.
struct OnboardingInfoStep: View {
    let step: OnboardingStep
    let progress: Double?
    let onBack: (() -> Void)?
    let onContinue: () -> Void

    var body: some View {
        FlowStep(
            progress: progress,
            title: Text(step.title),
            subtitle: step.subtitle.map { Text($0) },
            onBack: onBack,
            hero: {
                if let systemImage = step.systemImage {
                    OnboardingSymbol(systemImage: systemImage)
                }
            },
            content: { EmptyView() },
            actions: {
                Button("Continue", action: onContinue)
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("onboardingContinueButton")
            },
        )
    }
}

/// `.singleChoice`: Continue stays disabled until something is chosen, so tapping through
/// cannot record an answer nobody gave.
struct OnboardingChoiceStep: View {
    let step: OnboardingStep
    let options: [OnboardingOption]
    let progress: Double?
    let onBack: (() -> Void)?
    let onAnswer: (String) -> Void

    /// Seeded from the stored answer, so coming back to a step shows what was chosen.
    @State private var selection: OnboardingOption?

    init(
        step: OnboardingStep,
        options: [OnboardingOption],
        answer: String?,
        progress: Double?,
        onBack: (() -> Void)?,
        onAnswer: @escaping (String) -> Void,
    ) {
        self.step = step
        self.options = options
        self.progress = progress
        self.onBack = onBack
        self.onAnswer = onAnswer
        _selection = State(initialValue: options.first { $0.id == answer })
    }

    var body: some View {
        FlowStep(
            progress: progress,
            title: Text(step.title),
            subtitle: step.subtitle.map { Text($0) },
            onBack: onBack,
            content: {
                // Rows answer to `choiceRow.<option id>` in UI tests; `ChoiceList` sets that.
                ChoiceList(options, selection: $selection) { option in
                    ChoiceRow(Text(option.title), systemImage: option.systemImage)
                }
            },
            actions: {
                Button("Continue") {
                    guard let selection else { return }
                    onAnswer(selection.id)
                }
                .buttonStyle(.primary)
                .disabled(selection == nil)
                .accessibilityIdentifier("onboardingContinueButton")
            },
        )
    }
}

/// `.notificationPriming`: what the reminder looks like, then the choice. The system prompt
/// appears only after Turn On, because iOS shows it once per install and an unexplained
/// prompt is usually declined.
struct OnboardingNotificationStep: View {
    let step: OnboardingStep
    let progress: Double?
    let onBack: (() -> Void)?
    let enable: () async -> Void
    let decline: () -> Void

    var body: some View {
        FlowStep(
            progress: progress,
            title: Text(step.title),
            subtitle: step.subtitle.map { Text($0) },
            onBack: onBack,
            hero: { OnboardingNotificationPreview() },
            content: { EmptyView() },
            actions: {
                AsyncButton("Turn on notifications") {
                    await enable()
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("enableNotificationsButton")

                Button("Not now", action: decline)
                    .buttonStyle(.tertiary)
                    .accessibilityIdentifier("notNowButton")
            },
        )
    }
}

/// `.paywall`: presents the campaign as soon as the step appears, over a closing message.
/// The message's Continue presents it again, so a presentation that never happened cannot
/// strand the user here.
struct OnboardingPaywallStep: View {
    @Environment(\.theme) private var theme

    let step: OnboardingStep
    let placement: PaywallPlacement
    let params: [String: String]
    let onResult: (PaywallOutcome) -> Void

    @State private var isPaywallPresented = false
    @State private var hasPresented = false

    /// Written out because the private state would otherwise make the memberwise one private.
    init(
        step: OnboardingStep,
        placement: PaywallPlacement,
        params: [String: String],
        onResult: @escaping (PaywallOutcome) -> Void,
    ) {
        self.step = step
        self.placement = placement
        self.params = params
        self.onResult = onResult
    }

    var body: some View {
        StatusMessage(
            systemImage: step.systemImage ?? "checkmark.seal",
            title: Text(step.title),
            message: step.subtitle.map { Text($0) },
        ) {
            Button("Continue") { isPaywallPresented = true }
                .buttonStyle(.primary)
                .accessibilityIdentifier("onboardingShowPaywallButton")
        }
        .padding(theme.spacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.color.background)
        .paywall(placement, params: params, isPresented: $isPaywallPresented, onResult: onResult)
        .onAppear {
            // Once per visit: a full-screen cover closing can fire `onAppear` again, and the
            // flow has already finished by then.
            guard !hasPresented else { return }
            hasPresented = true
            isPaywallPresented = true
        }
    }
}

// MARK: - Parts

private struct OnboardingSymbol: View {
    @Environment(\.theme) private var theme

    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(theme.font.screenTitle)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(theme.color.accent)
            .padding(theme.spacing.xl)
            .background(theme.color.accentMuted, in: .circle)
            .accessibilityHidden(true)
    }
}

/// A stand-in for the reminder the user is being asked to allow: showing one is clearer
/// than describing it. Example copy; match it to what the app actually sends.
private struct OnboardingNotificationPreview: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: theme.spacing.md) {
            Image(systemName: "bell.badge.fill")
                .font(theme.font.sectionTitle)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(theme.color.accent)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                Text("Reminder")
                    .font(theme.font.label)
                    .foregroundStyle(theme.color.textPrimary)

                Text("It's time for today's check-in.")
                    .font(theme.font.caption)
                    .foregroundStyle(theme.color.textSecondary)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}
