//
//  LocalDay.swift
//  Scaffold
//

import Foundation

/// A calendar day as the user lived it: the Gregorian year, month and day in the time zone
/// they were in when it happened.
///
/// Store a `LocalDay` at the moment of the event, never a `Date` to convert later. A `Date`
/// read back after the user has flown to another time zone lands on a different day, and
/// adding 86,400 seconds misses midnight twice a year at DST changes. Day arithmetic here is
/// integer maths on the Gregorian calendar, with no time zone and no clock involved, so it
/// gives the same answer on every device.
nonisolated struct LocalDay: Codable, Hashable, Comparable, Sendable {
    let year: Int
    let month: Int
    let day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day `date` falls on in `calendar`'s time zone. Always counted in Gregorian terms,
    /// so a user whose system calendar is Japanese or Buddhist gets the same streak maths.
    init(_ date: Date, calendar: Calendar = .current) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        year = gregorian.component(.year, from: date)
        month = gregorian.component(.month, from: date)
        day = gregorian.component(.day, from: date)
    }

    /// Rolls over month and year ends and leap days; `days` may be negative.
    func adding(days: Int) -> LocalDay {
        LocalDay(dayNumber: dayNumber + days)
    }

    /// Whole days from this day to `other`: 1 for tomorrow, -1 for yesterday.
    func days(until other: LocalDay) -> Int {
        other.dayNumber - dayNumber
    }

    static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

nonisolated extension LocalDay {
    /// Days since 1970-01-01 on the proleptic Gregorian calendar: Howard Hinnant's
    /// `days_from_civil`. Pure integer maths, so it cannot fail the way `Calendar.date(from:)`
    /// can, and needs no time zone.
    private var dayNumber: Int {
        let shiftedYear = month <= 2 ? year - 1 : year
        let era = (shiftedYear >= 0 ? shiftedYear : shiftedYear - 399) / 400
        let yearOfEra = shiftedYear - era * 400
        let dayOfYear = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    /// The inverse of `dayNumber`: Hinnant's `civil_from_days`.
    fileprivate init(dayNumber: Int) {
        let shifted = dayNumber + 719_468
        let era = (shifted >= 0 ? shifted : shifted - 146_096) / 146_097
        let dayOfEra = shifted - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let shiftedMonth = (5 * dayOfYear + 2) / 153
        let month = shiftedMonth < 10 ? shiftedMonth + 3 : shiftedMonth - 9
        self.init(
            year: yearOfEra + era * 400 + (month <= 2 ? 1 : 0),
            month: month,
            day: dayOfYear - (153 * shiftedMonth + 2) / 5 + 1,
        )
    }
}
