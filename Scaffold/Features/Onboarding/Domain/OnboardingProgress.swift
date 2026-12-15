//
//  OnboardingProgress.swift
//  Scaffold
//

import Foundation

/// Where the user is in onboarding and what they have answered, stored after every change
/// so an app killed mid-flow resumes on the same step with the same answers.
nonisolated struct OnboardingProgress: Codable, Equatable, Sendable {
    /// The `OnboardingFlow.version` that `currentIndex` counts steps of.
    var flowVersion: String
    var currentIndex: Int
    /// Keyed by `OnboardingStepID.rawValue`: an option's `id`, or the text entered.
    var answers: [String: String]
    /// When the first step was first shown, kept across kills, so `duration_s` measures the
    /// whole first run.
    var startedAt: Date?
    /// Set once, when the flow finishes. Its presence is what "onboarded" means.
    var completedAt: Date?

    init(flowVersion: String) {
        self.flowVersion = flowVersion
        currentIndex = 0
        answers = [:]
        startedAt = nil
        completedAt = nil
    }
}
