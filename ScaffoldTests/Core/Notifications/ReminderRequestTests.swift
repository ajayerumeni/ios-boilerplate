//
//  ReminderRequestTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
import UserNotifications
@testable import Scaffold

/// The request is the whole contract with the system: the trigger decides when a reminder
/// fires and whether it repeats, and the identifier decides what cancel can touch. Both are
/// pinned here without a notification center or a permission grant.
struct ReminderRequestTests {
    @Test func `a daily reminder repeats at its hour and minute`() {
        let (components, repeats) = ReminderRequest.matching(.daily(hour: 8, minute: 30))

        #expect(repeats)
        #expect(components == DateComponents(hour: 8, minute: 30))
    }

    @Test func `a monthly reminder repeats on its day, hour and minute`() {
        let (components, repeats) = ReminderRequest.matching(.monthly(day: 1, hour: 9, minute: 0))

        #expect(repeats)
        #expect(components == DateComponents(day: 1, hour: 9, minute: 0))
    }

    @Test func `a one-off reminder fires once at its components`() {
        let date = DateComponents(year: 2027, month: 1, day: 15, hour: 20, minute: 0)

        let (components, repeats) = ReminderRequest.matching(.once(date))

        #expect(repeats == false)
        #expect(components == date)
    }

    /// No time zone in the components is what keeps 8:00 at 8:00 after the user travels.
    @Test func `repeating reminders carry no time zone`() {
        #expect(ReminderRequest.matching(.daily(hour: 8, minute: 0)).components.timeZone == nil)
        #expect(ReminderRequest.matching(.monthly(day: 1, hour: 8, minute: 0)).components.timeZone == nil)
    }

    @Test func `the trigger is a calendar trigger that keeps the repeat flag`() {
        #expect(ReminderRequest.trigger(for: .daily(hour: 8, minute: 0)).repeats)
        #expect(ReminderRequest.trigger(for: .once(DateComponents(hour: 8))).repeats == false)
    }

    @Test func `the request is namespaced and carries title, body, sound and deep link`() throws {
        let link = try #require(URL(string: "scaffold://settings"))
        let reminder = LocalReminder(
            id: "daily",
            title: "Time for today's session",
            body: "Two minutes keeps the streak going.",
            schedule: .daily(hour: 19, minute: 0),
            deepLink: link,
        )

        let request = ReminderRequest.make(reminder)

        #expect(request.identifier == "app.reminder.daily")
        #expect(request.content.title == reminder.title)
        #expect(request.content.body == reminder.body)
        #expect(request.content.sound != nil)
        #expect(request.content.userInfo["deepLink"] as? String == "scaffold://settings")
        #expect(request.trigger is UNCalendarNotificationTrigger)
    }

    @Test func `a reminder without a deep link carries no user info`() {
        let reminder = LocalReminder(
            id: "monthly",
            title: "Title",
            body: "Body",
            schedule: .monthly(day: 1, hour: 9, minute: 0),
        )

        let request = ReminderRequest.make(reminder)

        #expect(request.content.userInfo.isEmpty)
    }

    /// Superwall's trial reminder shares the notification center; cancel and pending must
    /// never see it.
    @Test func `only this app's prefixed identifiers map back to app ids`() {
        #expect(ReminderRequest.appID(fromSystemID: "app.reminder.daily") == "daily")
        #expect(ReminderRequest.appID(fromSystemID: "com.superwall.ios-paywall-TRIAL_STARTED") == nil)
        #expect(ReminderRequest.appID(fromSystemID: "daily") == nil)
    }

    @Test func `app ids round-trip through the system identifier`() {
        #expect(ReminderRequest.appID(fromSystemID: ReminderRequest.systemID("weekly.review")) == "weekly.review")
    }
}
