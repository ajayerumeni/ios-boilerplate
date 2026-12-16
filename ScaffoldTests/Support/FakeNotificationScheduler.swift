//
//  FakeNotificationScheduler.swift
//  ScaffoldTests
//

import Foundation
@testable import Scaffold

/// Stands in for the notification center, so no test reaches the system permission prompt.
///
/// `scheduled` and `cancelled` are logs of every call; `pendingIDs()` answers the way the
/// system would, with a re-scheduled id replacing the earlier one and cancelled ids gone.
@MainActor
final class FakeNotificationScheduler: NotificationScheduling {
    /// What `requestAuthorization()` answers, standing in for the user's tap on the prompt.
    var grant: Bool
    var status: NotificationAuthorization
    /// Thrown by `schedule(_:)` when set.
    var scheduleError: any Error?

    /// Whether the system prompt would have been shown.
    var requested: Bool {
        requestCount > 0
    }

    private(set) var requestCount = 0
    private(set) var scheduled: [LocalReminder] = []
    private(set) var cancelled: [String] = []
    private var pending: [String] = []

    init(grant: Bool = true, status: NotificationAuthorization = .notDetermined) {
        self.grant = grant
        self.status = status
    }

    func authorization() async -> NotificationAuthorization {
        status
    }

    func requestAuthorization() async -> Bool {
        requestCount += 1
        if status == .notDetermined {
            status = grant ? .authorized : .denied
        }
        return grant
    }

    func schedule(_ reminder: LocalReminder) async throws {
        if let scheduleError {
            throw scheduleError
        }
        scheduled.append(reminder)
        pending.removeAll { $0 == reminder.id }
        pending.append(reminder.id)
    }

    func cancel(ids: [String]) async {
        cancelled += ids
        pending.removeAll { ids.contains($0) }
    }

    func pendingIDs() async -> [String] {
        pending
    }
}
