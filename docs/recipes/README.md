# Recipes

Capabilities only some apps need, with the steps to add each to an app built on this
starter. Every recipe plugs into a seam the starter already has, so it is a checklist, not a
design exercise.

| Recipe | Seam it uses |
|---|---|
| [Widgets](widgets.md) | `APP_GROUP_ID` + `UserDefaultsKeyValueStore(appGroupID:)` |
| [Remote push](push-notifications.md) | `NotificationScheduling`, `NotificationTapHandler`, `ScaffoldAppDelegate` |
| [HealthKit](healthkit.md) | `Core/` protocol + no-op, `AppEnvironment` |
| [Universal links and new routes](deep-links.md) | `DeepLink`, `AppRouter`, `RootView` |
| [Age assurance](age-assurance.md) | `Core/` protocol + no-op, `AppEnvironment` |

Not here on purpose: **watchOS**. If an app needs it, it is a product decision large
enough to plan on its own.
