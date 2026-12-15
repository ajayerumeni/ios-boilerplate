//
//  OnboardingStep.swift
//  Scaffold
//

import Foundation

/// Names a step for everything that outlives the copy: the stored answer, the analytics
/// `step` property, the `onboarding_<id>` super property and attribute, and the paywall
/// params.
///
/// A closed set for the same reason as `AnalyticsEvent.Name`: a dashboard filter names
/// these strings, so renaming one splits its history in two. Rename the copy freely; keep
/// the raw value.
nonisolated enum OnboardingStepID: String, CaseIterable, Sendable {
    case welcome
    case goal
    case source
    case creatorCode = "creator_code"
    case notifications
    case paywall
}

/// One screen of the first-run flow, described as data so an app edits the flow rather
/// than rebuilding the screens.
nonisolated struct OnboardingStep: Equatable, Sendable {
    let id: OnboardingStepID
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource?
    /// An SF Symbol shown above the title, where the step has room for one.
    let systemImage: String?
    let kind: Kind

    init(
        id: OnboardingStepID,
        title: LocalizedStringResource,
        subtitle: LocalizedStringResource? = nil,
        systemImage: String? = nil,
        kind: Kind,
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.kind = kind
    }

    nonisolated enum Kind: Equatable, Sendable {
        /// Copy and a Continue button. Records no answer.
        case info
        /// One option, recorded as its `id`.
        case singleChoice([OnboardingOption])
        /// Free text, trimmed. An optional step offers Skip, which records nothing.
        case textEntry(placeholder: LocalizedStringResource, isOptional: Bool)
        /// Explains reminders before the system prompt. Records the permission, not an answer.
        case notificationPriming
        /// Presents the campaign for the placement, with the answers as params, and finishes
        /// the flow whatever the outcome.
        case paywall(PaywallPlacement)
    }
}

/// An answer to a `singleChoice` step.
///
/// Hashable by `id` alone: the id is the answer, and the copy around it is translated and
/// rewritten without changing what was chosen.
nonisolated struct OnboardingOption: Identifiable, Hashable, Sendable {
    /// Stored, sent to analytics and set as an attribute. Lower snake case, and stable once
    /// shipped, for the reason `OnboardingStepID` gives.
    let id: String
    let title: LocalizedStringResource
    let systemImage: String?

    init(id: String, title: LocalizedStringResource, systemImage: String? = nil) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
