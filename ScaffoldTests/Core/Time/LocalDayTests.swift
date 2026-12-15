//
//  LocalDayTests.swift
//  ScaffoldTests
//

import Foundation
import Testing
@testable import Scaffold

/// Streaks are only as right as the day each action is filed under, and the cases that go
/// wrong are the ones a developer's own device never hits: the DST change, a minute either
/// side of midnight, a flight, the end of the year.
struct LocalDayTests {
    // MARK: - Which day a moment falls on

    @Test func `a minute either side of midnight are different days`() throws {
        let calendar = try Self.calendar("America/Los_Angeles")

        let before = try LocalDay(Self.date("2026-06-01T23:59:59-07:00"), calendar: calendar)
        let after = try LocalDay(Self.date("2026-06-02T00:00:00-07:00"), calendar: calendar)

        #expect(before == LocalDay(year: 2026, month: 6, day: 1))
        #expect(after == LocalDay(year: 2026, month: 6, day: 2))
        #expect(before.days(until: after) == 1)
    }

    /// Spring forward: 8 March 2026 in New York has 23 hours.
    @Test func `the short day of a DST change is still one day`() throws {
        let calendar = try Self.calendar("America/New_York")

        let morning = try LocalDay(Self.date("2026-03-08T00:30:00-05:00"), calendar: calendar)
        let night = try LocalDay(Self.date("2026-03-08T23:30:00-04:00"), calendar: calendar)
        let next = try LocalDay(Self.date("2026-03-09T00:30:00-04:00"), calendar: calendar)

        #expect(morning == LocalDay(year: 2026, month: 3, day: 8))
        #expect(night == morning)
        #expect(morning.days(until: next) == 1)
    }

    /// Fall back: 1 November 2026 in New York has 25 hours, so 24 hours after 00:30 is
    /// still the same day. Counting days in 86,400-second steps would call it the next one.
    @Test func `the long day of a DST change is still one day`() throws {
        let calendar = try Self.calendar("America/New_York")
        let start = try Self.date("2026-11-01T00:30:00-04:00")

        let day = LocalDay(start, calendar: calendar)
        let dayLater = LocalDay(start.addingTimeInterval(24 * 60 * 60), calendar: calendar)

        #expect(day == LocalDay(year: 2026, month: 11, day: 1))
        #expect(dayLater == day)
    }

    /// The same instant is a different day in Tokyo and in Los Angeles. A `LocalDay`
    /// recorded at the time keeps the day the user lived, wherever they read it later.
    @Test func `the same moment is a different day in another time zone`() throws {
        let moment = try Self.date("2026-06-01T20:00:00Z")

        let losAngeles = try LocalDay(moment, calendar: Self.calendar("America/Los_Angeles"))
        let tokyo = try LocalDay(moment, calendar: Self.calendar("Asia/Tokyo"))

        #expect(losAngeles == LocalDay(year: 2026, month: 6, day: 1))
        #expect(tokyo == LocalDay(year: 2026, month: 6, day: 2))
    }

    /// A Japanese calendar counts years by era; the day maths still has to be Gregorian.
    @Test func `a non-Gregorian system calendar still gives the Gregorian day`() throws {
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = try #require(TimeZone(identifier: "Asia/Tokyo"))

        let day = try LocalDay(Self.date("2026-12-15T12:00:00+09:00"), calendar: japanese)

        #expect(day == LocalDay(year: 2026, month: 12, day: 15))
    }

    // MARK: - Arithmetic

    @Test(arguments: [
        (LocalDay(year: 2026, month: 1, day: 31), LocalDay(year: 2026, month: 2, day: 1)),
        (LocalDay(year: 2026, month: 12, day: 31), LocalDay(year: 2027, month: 1, day: 1)),
        (LocalDay(year: 2027, month: 2, day: 28), LocalDay(year: 2027, month: 3, day: 1)),
        (LocalDay(year: 2028, month: 2, day: 28), LocalDay(year: 2028, month: 2, day: 29)),
        (LocalDay(year: 2028, month: 2, day: 29), LocalDay(year: 2028, month: 3, day: 1)),
        (LocalDay(year: 2100, month: 2, day: 28), LocalDay(year: 2100, month: 3, day: 1)),
        (LocalDay(year: 2000, month: 2, day: 28), LocalDay(year: 2000, month: 2, day: 29)),
    ])
    func `the next day rolls over months, years and leap days`(day: LocalDay, next: LocalDay) {
        #expect(day.adding(days: 1) == next)
        #expect(next.adding(days: -1) == day)
        #expect(day.days(until: next) == 1)
    }

    @Test func `days until counts whole days across years, negative going back`() {
        let start = LocalDay(year: 2028, month: 1, day: 1)
        let end = LocalDay(year: 2029, month: 1, day: 1)

        #expect(start.days(until: end) == 366)
        #expect(end.days(until: start) == -366)
        #expect(start.adding(days: 366) == end)
        #expect(start.days(until: start) == 0)
    }

    @Test func `orders by date, not by field`() {
        let december = LocalDay(year: 2026, month: 12, day: 31)
        let january = LocalDay(year: 2027, month: 1, day: 1)

        #expect(december < january)
        #expect([january, december].sorted() == [december, january])
    }

    /// It is what gets persisted, so its shape is part of the contract.
    @Test func `round-trips through JSON`() throws {
        let day = LocalDay(year: 2026, month: 12, day: 15)

        let data = try JSONEncoder().encode(day)

        #expect(try JSONDecoder().decode(LocalDay.self, from: data) == day)
    }

    // MARK: - Helpers

    private static func calendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: identifier))
        return calendar
    }

    /// An explicit offset, so the instant is unambiguous whatever the test machine's zone.
    private static func date(_ string: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: string))
    }
}
