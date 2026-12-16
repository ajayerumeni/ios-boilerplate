//
//  NotificationTapHandler.swift
//  Scaffold
//

import Foundation
import UserNotifications

/// The notification center's delegate: shows notifications while the app is in the
/// foreground, and opens a tapped reminder's deep link.
///
/// Assign it to `UNUserNotificationCenter.current().delegate` in
/// `application(_:didFinishLaunchingWithOptions:)` and keep a strong reference: the center
/// holds its delegate weakly, and a tap that launches the app is delivered before launch ends.
///
/// The class is `nonisolated` and implements only the `async` requirements, on purpose. The
/// system may call the delegate off the main thread. A main-actor-isolated delegate would
/// either trap in the completion-handler variants, whose Swift 6 isolation check fails on a
/// background queue, or have to send the non-`Sendable` `UNNotificationResponse` across to
/// the main actor. As written, the methods run wherever the system calls them, read the
/// response there, and only the `Sendable` `URL` hops to the main actor through `open`.
final nonisolated class NotificationTapHandler: NSObject, UNUserNotificationCenterDelegate {
    private let open: @MainActor (URL) -> Void

    init(open: @escaping @MainActor (URL) -> Void) {
        self.open = open
        super.init()
    }

    /// Without this a notification arriving while the app is open is dropped silently,
    /// Superwall's trial reminder included.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let url = Self.deepLink(in: response.notification.request.content.userInfo) else { return }
        await open(url)
    }

    /// `nil` for a notification without one, such as Superwall's trial reminder, which then
    /// just opens the app.
    static func deepLink(in userInfo: [AnyHashable: Any]) -> URL? {
        guard let string = userInfo[ReminderRequest.deepLinkKey] as? String else { return nil }
        return URL(string: string)
    }
}
