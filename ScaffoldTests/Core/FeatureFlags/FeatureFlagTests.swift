//
//  FeatureFlagTests.swift
//  ScaffoldTests
//

import Testing
@testable import Scaffold

/// The app module defaults to `MainActor` isolation, which `FeatureFlag` and the no-op
/// client inherit; the test target has no such default, so it opts in.
@MainActor
struct FeatureFlagTests {
    /// The unconfigured clone always reads the default written next to the flag.
    @Test func `the no-op client answers every flag with its default`() {
        let client = NoOpFeatureFlagClient()

        for flag in FeatureFlag.allCases {
            #expect(client.isEnabled(flag) == flag.defaultValue)
        }
    }

    /// Before the first flags response on a fresh install the SDK has nothing cached, which
    /// is what an unstarted client sees. Every declared default is `false` today, the same
    /// as the SDK's own fallback, so the `distinctID` check carries this test: reading a flag
    /// must not set the SDK up, and an empty distinct ID is how PostHog reports it has not been.
    @Test func `an unstarted PostHog client answers every flag with its default`() {
        let client = PostHogAnalyticsClient(projectToken: "phc_test", host: "http://localhost")

        for flag in FeatureFlag.allCases {
            #expect(client.isEnabled(flag) == flag.defaultValue)
        }
        #expect(client.distinctID?.isEmpty == true)
    }
}
