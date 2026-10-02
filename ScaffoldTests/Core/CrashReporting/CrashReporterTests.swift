//
//  CrashReporterTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// `report(_:context:)` is the funnel every caught error goes through, so what it
/// forwards and what it drops is pinned here.
@MainActor
struct CrashReporterTests {
    @Test func `a caught error is captured with the context naming where it happened`() {
        let spy = SpyCrashReporter()

        spy.report(ScaffoldError(message: "boom"), context: "Home.refresh")

        #expect(spy.captured.map(\.context) == ["Home.refresh"])
    }

    @Test func `cancellation is not a defect and is not captured`() {
        let spy = SpyCrashReporter()

        spy.report(CancellationError(), context: "Home.refresh")
        spy.report(URLError(.cancelled), context: "Home.refresh")

        #expect(spy.captured.isEmpty)
    }

    @Test func `a timed-out request is still captured`() {
        let spy = SpyCrashReporter()

        spy.report(URLError(.timedOut), context: "Home.refresh")

        #expect(spy.captured.count == 1)
    }
}
