# HealthKit

Follows the starter's integration rule: a protocol and a `NoOp…` type in `Core/`, and a
branch in `AppEnvironment`.

## 1. Capability and strings

Signing & Capabilities → HealthKit. Then in `Info.plist`:

```xml
<key>NSHealthShareUsageDescription</key>
<string>Reads your step count to show daily progress.</string>
<key>NSHealthUpdateUsageDescription</key>
<string>Saves water you log so other apps can see it.</string>
```

Say exactly what is read and why. Review rejects vague strings.

## 2. Protocol

`Core/Health/HealthStore.swift`:

```swift
protocol HealthStore: Sendable {
    func requestAuthorization() async throws
    func steps(on day: Date) async throws -> Int
}

struct NoOpHealthStore: HealthStore {
    func requestAuthorization() async throws {}
    func steps(on day: Date) async throws -> Int { 0 }
}
```

`Core/Health/HKHealthStoreAdapter.swift` wraps `HKHealthStore`. Select the no-op when
`HKHealthStore.isHealthDataAvailable()` is false, which includes devices where an
enterprise policy restricts HealthKit.

## 3. Wire it

Add `healthStore` to `AppEnvironment` and `Container`. HealthKit has no key, so
`AppEnvironmentTests` lists `healthStore` with the other non-vendor properties such as
`keyValueStore`.

## 4. Privacy

Health data must never reach Sentry or PostHog. Never put a reading in an event
property, an error's context or a log line; the closed `AnalyticsEvent` set makes that a
review-time check. In App Store Connect, declare Health & Fitness → Health, linked to
the user if you sync it to your backend.

## 5. Background delivery

`HKObserverQuery` plus `enableBackgroundDelivery(for:frequency:withCompletion:)` wakes the
app on new samples. It needs the HealthKit Background Delivery entitlement
(`com.apple.developer.healthkit.background-delivery`); without it the call fails with an
authorization error. Start the observer queries in `ScaffoldAppDelegate`'s
`didFinishLaunchingWithOptions`, and call each update's completion handler once the
handler has read, written to the store and reloaded widget timelines: after three missed
calls HealthKit stops delivering. Test on a device; the simulator does not run background
queries.
