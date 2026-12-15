//
//  UserAttribute.swift
//  Scaffold
//

import Foundation

/// A fact about the user that campaigns can target and paywalls can read.
///
/// A closed set for the same reason as `AnalyticsEvent.Name`: an audience filter on the
/// dashboard names a key, and a key that drifts in code matches nobody without an error.
nonisolated enum UserAttribute: Hashable, Sendable {
    case selfReportedSource
    /// An onboarding answer. Pass `OnboardingStepID.rawValue`.
    case onboardingAnswer(String)

    /// The dashboard's name for the attribute.
    var key: String {
        switch self {
        case .selfReportedSource: "self_reported_source"
        case let .onboardingAnswer(stepID): "onboarding_\(stepID)"
        }
    }
}

/// The value types an attribute can hold; the SDKs drop anything else without a word.
nonisolated enum AttributeValue: Equatable, Sendable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case date(Date)
}
