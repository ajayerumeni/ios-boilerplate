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

    /// An offline device is the network's failure, not the app's; capturing it would spend
    /// the crash reporter's quota on every foreground without a connection.
    @Test(arguments: [
        URLError.Code.notConnectedToInternet,
        .networkConnectionLost,
        .dataNotAllowed,
        .internationalRoamingOff,
        .cannotFindHost,
        .cannotConnectToHost,
        .dnsLookupFailed,
    ])
    func `a connectivity failure is not captured`(code: URLError.Code) {
        let spy = SpyCrashReporter()

        spy.report(URLError(code), context: "Home.refresh")

        #expect(spy.captured.isEmpty)
    }

    /// A hung or slow server is a real problem, unlike having no connection at all.
    @Test func `a timed-out request is still captured`() {
        let spy = SpyCrashReporter()

        spy.report(URLError(.timedOut), context: "Home.refresh")

        #expect(spy.captured.count == 1)
    }

    @Test func `a server error is still captured`() {
        let spy = SpyCrashReporter()

        spy.report(URLError(.badServerResponse), context: "Home.refresh")

        #expect(spy.captured.count == 1)
    }
}
