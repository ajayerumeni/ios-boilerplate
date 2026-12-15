# Remote push

Local reminders ship. `NotificationScheduling` asks permission and schedules and cancels
reminders, and `NotificationTapHandler`, which `ScaffoldAppDelegate` sets as the notification
center's delegate, shows notifications in the foreground and opens a tapped notification's
link through `DeepLink`. This recipe adds pushes sent from your backend.

Start with APNs directly. A push provider (OneSignal, Firebase) is worth adding when
you need segmentation or a campaign UI, not before.

## 1. Capability

Signing & Capabilities → Push Notifications. Xcode adds `aps-environment` to
`MyApp.entitlements`. Also add Background Modes → Remote notifications if you send
silent pushes.

## 2. Permission

Use the existing ask, `NotificationScheduling.requestAuthorization()`, from a screen the user
tapped through, never at launch. Onboarding's notification step already calls it and tracks
`notificationPermissionAnswered`; its grant covers remote alerts too.

## 3. Register and hand the token to your backend

In `ScaffoldAppDelegate`:

```swift
func application(_ application: UIApplication,
                 didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    let token = deviceToken.map { String(format: "%02x", $0) }.joined()
    // POST to your backend. The token is per install; store it against the user.
}
```

Call `UIApplication.shared.registerForRemoteNotifications()` after authorization is
granted.

## 4. Taps

Do not set the notification center's delegate again: replacing `NotificationTapHandler`
breaks reminder taps and foreground presentation. Put the link in the payload as a URL
string under the `deepLink` key (`ReminderRequest.deepLinkKey`); the handler parses it with
`DeepLink` like any other URL, and a push without one just opens the app.

```json
{ "aps": { "alert": { "title": "…", "body": "…" } }, "deepLink": "myapp://settings" }
```

## 5. Sending

For a backend, the APNs HTTP/2 API with a `.p8` key is a few dozen lines in any
language. For manual testing, Xcode can drag an `.apns` file onto the simulator.
