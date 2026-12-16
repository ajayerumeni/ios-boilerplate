//
//  NotificationTapHandlerTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
import UserNotifications
@testable import Scaffold

/// A tap opens whatever URL the reminder carried, through the app's own URL handling. The
/// system's `UNNotificationResponse` cannot be built in a test, so the parse is pinned on
/// the `userInfo` it reads.
struct NotificationTapHandlerTests {
    @Test func `reads the deep link a reminder was scheduled with`() throws {
        let link = try #require(URL(string: "scaffold://settings"))
        let request = ReminderRequest.make(
            LocalReminder(
                id: "daily",
                title: "Title",
                body: "Body",
                schedule: .daily(hour: 8, minute: 0),
                deepLink: link,
            ),
        )

        #expect(NotificationTapHandler.deepLink(in: request.content.userInfo) == link)
    }

    /// Superwall's trial reminder carries no deep link; its tap just opens the app.
    @Test func `a notification without a deep link opens nothing`() {
        #expect(NotificationTapHandler.deepLink(in: [:]) == nil)
        #expect(NotificationTapHandler.deepLink(in: ["deepLink": 42]) == nil)
    }
}
