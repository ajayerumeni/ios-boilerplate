//
//  NoOpNotificationSchedulerTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// The no-op is what every test run and every unconfigured build gets, so what it answers
/// decides whether a screen offers a prompt it cannot show.
@MainActor
struct NoOpNotificationSchedulerTests {
    @Test func `reports denied and never grants`() async {
        let scheduler = NoOpNotificationScheduler()

        #expect(await scheduler.authorization() == .denied)
        #expect(await scheduler.requestAuthorization() == false)
    }

    @Test func `schedules nothing`() async throws {
        let scheduler = NoOpNotificationScheduler()

        try await scheduler.schedule(
            LocalReminder(id: "daily", title: "Title", body: "Body", schedule: .daily(hour: 8, minute: 0)),
        )

        #expect(await scheduler.pendingIDs().isEmpty)
    }
}
