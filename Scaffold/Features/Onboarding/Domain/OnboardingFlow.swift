//
//  OnboardingFlow.swift
//  Scaffold
//

import Foundation

/// The first-run flow: an ordered list of steps and a version.
///
/// Steps are data so that changing the questions is an edit here, with no new screen to
/// build or test. The screens come from `OnboardingStep.Kind`; add a kind only for an
/// interaction none of the existing ones covers.
nonisolated struct OnboardingFlow: Equatable, Sendable {
    /// Sent with every onboarding event as `flow_version`, so a funnel can be split by
    /// version. Change it whenever steps are added, removed or reordered: a stored position
    /// from another version restarts the flow from its first step, because the same index
    /// would now point at a different question.
    let version: String
    /// Never empty. End with a `.paywall` step to sell at the end of onboarding; without one
    /// the flow finishes after its last step.
    let steps: [OnboardingStep]
}

nonisolated extension OnboardingFlow {
    /// EXAMPLE CONTENT: replace the copy, the goal options and the version with your app's
    /// own before shipping. Keep the parts that do a job:
    ///
    /// - `source` is the self-reported attribution answer. It is sent to Superwall as
    ///   `self_reported_source`, for the installs Apple Ads attribution cannot see.
    /// - `creatorCode` is sent as `creator_code`, for per-creator conversion. It is shown to
    ///   everyone and is optional, rather than appearing only after a creator platform is
    ///   picked as the source: people who came from a creator often answer "Friend or
    ///   family" or "Other", a conditional step would lose exactly those codes, and a fixed
    ///   step list keeps back, resume and progress plain index arithmetic. The cost is one
    ///   Skip tap for everyone else.
    /// - `notifications` primes the permission before the system prompt, which iOS shows
    ///   once per install.
    /// - `paywall` presents the `onboarding_complete` campaign with the answers as params.
    static let standard = OnboardingFlow(
        version: "1",
        steps: [
            OnboardingStep(
                id: .welcome,
                title: "Welcome",
                subtitle: "A few quick questions so the app fits the way you use it. It takes less than a minute.",
                systemImage: "sparkles",
                kind: .info,
            ),
            OnboardingStep(
                id: .goal,
                title: "What's your main goal?",
                subtitle: "We'll shape your first week around it.",
                kind: .singleChoice([
                    OnboardingOption(id: "habit", title: "Build a daily habit", systemImage: "repeat"),
                    OnboardingOption(
                        id: "progress",
                        title: "Track my progress",
                        systemImage: "chart.line.uptrend.xyaxis",
                    ),
                    OnboardingOption(id: "learn", title: "Learn something new", systemImage: "book"),
                    OnboardingOption(id: "exploring", title: "Just exploring", systemImage: "binoculars"),
                ]),
            ),
            OnboardingStep(
                id: .source,
                title: "How did you hear about us?",
                subtitle: "It helps us find more people like you.",
                kind: .singleChoice([
                    OnboardingOption(id: "tiktok", title: "TikTok", systemImage: "music.note"),
                    OnboardingOption(id: "instagram", title: "Instagram", systemImage: "camera"),
                    OnboardingOption(id: "youtube", title: "YouTube", systemImage: "play.rectangle"),
                    OnboardingOption(id: "friend_or_family", title: "Friend or family", systemImage: "person.2"),
                    OnboardingOption(id: "app_store_search", title: "App Store search", systemImage: "magnifyingglass"),
                    OnboardingOption(id: "other", title: "Other", systemImage: "ellipsis.circle"),
                ]),
            ),
            OnboardingStep(
                id: .creatorCode,
                title: "Have a creator code?",
                subtitle: "If a creator sent you here, enter their code so they get the credit.",
                kind: .textEntry(placeholder: "Creator code", isOptional: true),
            ),
            OnboardingStep(
                id: .notifications,
                title: "Turn on reminders",
                subtitle: "A nudge at the time you choose keeps you on track. You can change this anytime in Settings.",
                kind: .notificationPriming,
            ),
            OnboardingStep(
                id: .paywall,
                title: "You're all set",
                subtitle: "Let's get you started.",
                systemImage: "checkmark.seal",
                kind: .paywall(.onboardingComplete),
            ),
        ],
    )
}
