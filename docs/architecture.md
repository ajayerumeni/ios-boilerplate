# Architecture

Feature-first, with Clean Architecture boundaries inside each feature. The rules agents
follow (dependency direction, where a new file goes, test layout) are in
[`AGENTS.md`](../AGENTS.md); this page is the layout and the reasoning behind it.

## Layout

```text
Scaffold/
├── App/                    entry point, app delegate, root view
│   └── Navigation/         DeepLink (URL parsing) and AppRouter (the one place a link becomes navigation)
├── Core/
│   ├── Analytics/          AnalyticsClient, PostHog
│   ├── Configuration/      AppConfig from xcconfig via Info.plist; BuildEnvironment
│   ├── CrashReporting/     CrashReporter, Sentry, the report(_:context:) funnel
│   ├── DI/                 AppEnvironment (the composition root) and the Factory container
│   ├── Device/             DeviceInfo
│   ├── Diagnostics/        Log, an os.Logger per category
│   ├── Errors/             ScaffoldError
│   ├── FeatureFlags/       FeatureFlagClient, the closed FeatureFlag set
│   ├── Identity/           InstallIdentity, the id analytics, Superwall and the App Store share
│   ├── Networking/         HTTPClient
│   ├── Notifications/      NotificationScheduling, its UserNotifications implementation, NotificationTapHandler
│   ├── Purchases/          PurchaseClient, the Superwall client, the closed PaywallPlacement set
│   ├── Reviews/            ReviewPrompter, the rating-prompt budget
│   └── Storage/            KeyValueStore, UserDefaults and Keychain backed
├── Features/
│   ├── Home/               Presentation/
│   ├── Onboarding/         Domain/, Presentation/
│   ├── Paywall/            Presentation/
│   ├── Settings/           Presentation/
│   └── User/               Data/, Domain/
├── Shared/
│   ├── Errors/             PresentableError
│   └── UI/
│       ├── Components/     AsyncButton, ChoiceList, ChoiceRow, FlowStep, StatusMessage
│       └── DesignSystem/   Theme, button styles, card, haptics
├── Assets.xcassets
├── Info.plist
├── Localizable.xcstrings
├── PrivacyInfo.xcprivacy
└── Scaffold.entitlements
```

`make feature NAME=<Feature> [LAYERS=…]` generates a new feature folder in this shape, with
its tests.

## A feature is a bounded context, not a screen

`Features/User/` has `Domain/` and `Data/` but no `Presentation/`, while `Features/Home/`
has only `Presentation/`. That asymmetry is deliberate, though it looks like a mistake.

A feature folder names a slice of the product's meaning. User identity is one; it has no
screen of its own and is consumed by Home. Home is another; it renders and owns no
persistence. A feature earns each folder independently. Treating a feature as a screen would
merge `User` into `Home`, coupling user identity to whichever screen needed it first.

## When a layer earns its place

Layers cost indirection, so each one is added when it holds something. `Features/User/` is
the default: a model and a repository protocol in `Domain/`, one implementation in `Data/`,
and the view model calling the repository directly. Grow it by this table as the feature
does.

| Layer | Add it when | Skip it when |
|---|---|---|
| View model | The screen coordinates async work, transforms domain data into presentation state, validates input, or holds behaviour worth testing | The view renders the inputs it is handed |
| Use case | Real business logic lives there: orchestration across repositories, validation, policy | It would only forward one call to one repository; the view model calls the repository |
| Repository | There is more than one source, or you want a test seam | Never: this is the seam that makes the rest testable |
| Entity + mapping | The wire or storage shape differs from the domain shape | The two are field-for-field identical |
| Separate data sources | A source has logic of its own: pagination, sync, a database | It is one call to `HTTPClient` or `KeyValueStore`; the repository holds it |

None of these is a rewrite later. A use case slots in between the view model and the
repository without either changing shape; an entity slots in behind the repository without
the domain noticing. That is why the protocol is the one layer kept from day one.

## Growing past the starter

The layout scales to a few dozen features without change. Local Swift packages for `Core/`
and `Shared/` become worth it once a second target (a widget, an App Clip) needs them or
incremental builds drag, and not before. File-system-synchronized groups already remove the
merge-conflict reason to reach for Tuist or XcodeGen.
