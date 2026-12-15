//
//  UserAttributeTests.swift
//  ScaffoldTests
//

import Testing
@testable import Scaffold

/// The keys are a contract with the dashboard: an audience filter names one, and a key that
/// drifts matches nobody without an error anywhere.
struct UserAttributeTests {
    @Test func `fixed attributes use the dashboard's names`() {
        #expect(UserAttribute.selfReportedSource.key == "self_reported_source")
        #expect(UserAttribute.creatorCode.key == "creator_code")
        #expect(UserAttribute.ageBracket.key == "age_bracket")
    }

    @Test func `an onboarding answer is keyed by its step`() {
        #expect(UserAttribute.onboardingAnswer("goal").key == "onboarding_goal")
    }
}
