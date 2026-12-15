//
//  NotificationScheduling.swift
//  Scaffold
//

import Foundation

/// Whether the app may post notifications.
///
/// `provisional` is kept apart from `authorized`: provisional delivery is quiet, straight to
/// Notification Center, so a screen that offers "Turn on reminders" should still offer it.
nonisolated enum NotificationAuthorization: Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
}

/// A local notification the app schedules for itself: a daily nudge, a monthly check-in, a
/// one-off follow-up.
nonisolated struct LocalReminder: Equatable, Sendable {
    /// App-scoped, such as `"daily"`. The scheduler namespaces it, so the same id given again
    /// replaces the pending reminder instead of adding a second one.
    let id: String
    let title: String
    let body: String
    let schedule: Schedule
    /// Opened through the app's URL handling when the notification is tapped.
    let deepLink: URL?

    init(id: String, title: String, body: String, schedule: Schedule, deepLink: URL? = nil) {
        self.id = id
        self.title = title
        self.body = body
        self.schedule = schedule
        self.deepLink = deepLink
    }

    /// Wall-clock times in the device's current time zone, so a daily 8:00 reminder still
    /// fires at 8:00 after the user flies somewhere else.
    nonisolated enum Schedule: Equatable, Sendable {
        case daily(hour: Int, minute: Int)
        /// A `day` of 29, 30 or 31 is matched literally and skips the months without it.
        case monthly(day: Int, hour: Int, minute: Int)
        case once(DateComponents)
    }
}

/// Local notifications: permission, scheduling and cancelling.
///
/// The protocol is what keeps the system permission prompt out of tests: unit tests use a
/// fake, and UI tests run with integrations disabled, which resolves to the no-op.
protocol NotificationScheduling: Sendable {
    func authorization() async -> NotificationAuthorization
    /// Shows the system prompt the first time; afterwards answers without showing anything.
    /// `false` on denial or error. Call it from a priming screen the user tapped through, not
    /// at launch: the system asks once, and an unexplained prompt is usually declined.
    func requestAuthorization() async -> Bool
    func schedule(_ reminder: LocalReminder) async throws
    /// Removes only this app's reminders. Never "remove all": Superwall's trial-ending
    /// reminder lives in the same notification center.
    func cancel(ids: [String]) async
    /// The app-scoped ids of reminders still waiting to fire.
    func pendingIDs() async -> [String]
}

/// Used when integrations are disabled, so a test run never reaches the system prompt.
///
/// Reports `.denied` rather than `.notDetermined`, so no screen offers a prompt it cannot show.
struct NoOpNotificationScheduler: NotificationScheduling {
    func authorization() async -> NotificationAuthorization {
        .denied
    }

    func requestAuthorization() async -> Bool {
        false
    }

    func schedule(_ reminder: LocalReminder) async throws {}
    func cancel(ids: [String]) async {}
    func pendingIDs() async -> [String] {
        []
    }
}
