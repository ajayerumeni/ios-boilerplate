//
//  UserNotificationScheduler.swift
//  Scaffold
//

import Foundation
import os
import UserNotifications

/// `NotificationScheduling` over `UNUserNotificationCenter`.
///
/// The center is fetched per call rather than stored: `UNUserNotificationCenter` is not
/// `Sendable`, and a fresh reference is never shared state, so nothing here has to cross an
/// isolation boundary.
final class UserNotificationScheduler: NotificationScheduling {
    /// Nonisolated so the composition root can build it; it touches nothing until called.
    nonisolated init() {}

    func authorization() async -> NotificationAuthorization {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch status {
        case .notDetermined:
            return .notDetermined
        case .provisional:
            return .provisional
        // `.ephemeral` is an App Clip's time-limited grant: full delivery while it lasts.
        case .authorized, .ephemeral:
            return .authorized
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }

    /// The same options Superwall's trial reminder asks for, so whichever prompt comes first
    /// covers both and the user is asked once.
    func requestAuthorization() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Log.app.error("Notification authorization failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    func schedule(_ reminder: LocalReminder) async throws {
        try await UNUserNotificationCenter.current().add(ReminderRequest.make(reminder))
    }

    func cancel(ids: [String]) async {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: ids.map(ReminderRequest.systemID))
    }

    func pendingIDs() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests()
            .compactMap { ReminderRequest.appID(fromSystemID: $0.identifier) }
    }
}

/// The `LocalReminder` to `UNNotificationRequest` mapping, kept pure so the triggers are
/// tested without a notification center or a permission grant.
nonisolated enum ReminderRequest {
    /// Every request this app schedules carries it, which is what lets cancel and pending
    /// leave Superwall's `com.superwall.`-prefixed trial reminder alone.
    static let identifierPrefix = "app.reminder."
    /// The `userInfo` key `NotificationTapHandler` reads the URL string from.
    static let deepLinkKey = "deepLink"

    static func make(_ reminder: LocalReminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        if let deepLink = reminder.deepLink {
            content.userInfo = [deepLinkKey: deepLink.absoluteString]
        }
        return UNNotificationRequest(
            identifier: systemID(reminder.id),
            content: content,
            trigger: trigger(for: reminder.schedule),
        )
    }

    /// Calendar triggers rather than time intervals: components with no time zone follow the
    /// device's current one, so a reminder keeps its wall-clock time across DST and travel.
    /// A repeating request also counts once against the system's pending-request limit.
    static func trigger(for schedule: LocalReminder.Schedule) -> UNCalendarNotificationTrigger {
        let (components, repeats) = matching(schedule)
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
    }

    /// Only the fields that must match: an hour and minute match every day, adding a day of
    /// the month matches once a month.
    static func matching(_ schedule: LocalReminder.Schedule) -> (components: DateComponents, repeats: Bool) {
        switch schedule {
        case let .daily(hour, minute):
            (DateComponents(hour: hour, minute: minute), true)
        case let .monthly(day, hour, minute):
            (DateComponents(day: day, hour: hour, minute: minute), true)
        case let .once(components):
            (components, false)
        }
    }

    static func systemID(_ appID: String) -> String {
        identifierPrefix + appID
    }

    /// `nil` for a request this app did not schedule.
    static func appID(fromSystemID systemID: String) -> String? {
        guard systemID.hasPrefix(identifierPrefix) else { return nil }
        return String(systemID.dropFirst(identifierPrefix.count))
    }
}
