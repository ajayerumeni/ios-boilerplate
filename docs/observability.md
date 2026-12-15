# Observability

Two vendors, one rule: **a rendered error is reported, and an unconfigured build reports
nothing.** Sentry owns crashes, hangs, performance and error-only session replay; PostHog
owns product analytics and feature flags, with its session replay left off. Neither starts
without a key.

## Sentry

Configured in [`Core/CrashReporting/SentryCrashReporter.swift`](../Scaffold/Core/CrashReporting/SentryCrashReporter.swift),
which sets only options that differ from the SDK's defaults:

| Option | Value | Why |
|---|---|---|
| `environment` | `development` / `production` from `BuildEnvironment` | A crash in a debug build is a different problem from one in the App Store build |
| `tracesSampleRate` | 0.2 | 100% of traffic is quota spent on data nobody reads |
| profiling | 10% of sessions, while a trace runs, plus app start | App start is where users feel slowness first |
| `enableMetricKit` | on | Adds Apple's CPU-exception, disk-write-exception and hang diagnostics |
| `swiftAsyncStacktraces` | on | Otherwise every `await` boundary looks like the runtime crashed |
| `enablePersistingTracesWhenCrashing` | on | Links the transaction in flight to the crash it ended in |
| `attachScreenshot` | on, masked | Shows the screen the error happened on |
| session replay | errors only, masked | The clip that explains a crash is worth storing; a scroll session is not |

Left at the SDK's defaults: the release name (`bundleID@version+build`), app hang tracking
(on; deprecated for removal in v10 in favour of MetricKit), out-of-memory reporting through
watchdog-termination tracking (on), view hierarchy (off) and `sendDefaultPii` (off). Sentry
still infers the client IP server-side; turn on Security & Privacy → Prevent Storing of IP
Addresses in the project.

### Reporting an error

```swift
} catch {
    state = .failed(PresentableError(error, reportedTo: crashReporter, context: "Home.refresh"))
}
```

The reporting initializer goes through `crashReporter.report(_:context:)`, which logs and
captures the error with the context as a `context` tag you can search on. It drops
`CancellationError` and cancelled `URLError`s, because a user leaving a screen mid-request is
not a defect, and logs but does not capture offline `URLError`s (no connection, host not
found), which nobody can fix. An error that is caught but not shown calls `report` directly.

### Symbols

`build.yml` uploads the archive's dSYMs with `sentry-cli debug-files upload --wait`. Sentry
matches them to crashes by debug ID, so they need no release name. Set three repository
secrets and the step runs; leave them unset and it is skipped:

| Secret | Where |
|---|---|
| `SENTRY_AUTH_TOKEN` | Settings → Developer Settings → Organization Tokens. Their permissions are fixed and cover CLI uploads |
| `SENTRY_ORG` | The org slug in the URL |
| `SENTRY_PROJECT` | The project slug |

## PostHog

Configured in [`Core/Analytics/PostHogAnalyticsClient.swift`](../Scaffold/Core/Analytics/PostHogAnalyticsClient.swift).
One instance serves `AnalyticsClient` and `FeatureFlagClient`, so a flag evaluated for
a user and an event tracked for that user agree on who the user is.

| Option | Value | Why |
|---|---|---|
| `personProfiles` | `.identifiedOnly` | Matches the SDK default, set explicitly because it is a billing decision: PostHog bills per event, and [anonymous events cost less](https://posthog.com/docs/data/anonymous-vs-identified-events) until `identify` creates a person profile |
| `captureScreenViews` | off | The UIKit swizzle sees `UIHostingController`, not screens. Call `analytics.screen(.home)` |
| `surveys` | off | On by default; off until there is a survey to show |
| registered property | `environment` | Every event is filterable by build environment |

Session replay and crash autocapture stay at their SDK default, off; Sentry owns crashes.
Every event already carries `$app_version` and `$app_build`.

Data shapes a dashboard has to match:

- `$locale` is language plus region (`de-CH`). `$app_language` is the language the app shows.
- `Application Opened`, `Installed` and `Updated` carry no `version` or `build`; filter on
  `$app_version` and `$app_build`.
- A property set to `nil` is left out of the event rather than sent as `null`.
- An event whose distinct ID is over 200 bytes is dropped, so hash a long user ID before
  `identify`.

### Events and flags are closed sets

`AnalyticsEvent.Name`, `AnalyticsScreen` and `FeatureFlag` are enums. An analytics
schema anyone can add to silently is one nobody can query later, and a flag key typed at
a call site is one that drifts from the dashboard. Add a case, and for a flag write the
default next to it. Flags are cached on disk, so that default applies before the first flags
response on a fresh install, for a key the server does not know, and always in the
unconfigured clone.

### Linking the two

No SDK links a Sentry issue to a PostHog person on iOS. The app delegate sets the
PostHog distinct ID as a Sentry tag (`posthog.distinct_id`) at launch. Search Sentry by
that tag to find the funnel for the person who crashed. Call `identify` and `setUser`
together, with the same opaque ID, when a user signs in.

### Consent

The "Share usage data" switch in Settings calls `AnalyticsClient.setCollectionEnabled(_:)`,
which opts the device out of PostHog and persists it, and
`PurchaseClient.setAnalyticsEnabled(_:)`, which limits Superwall's tracking and stops linking
the PostHog id to Superwall (see [`purchases.md`](purchases.md#two-event-pipelines)). The app
delegate applies the stored choice at launch. Crash reporting is not covered by it; crash
data is diagnostic, not behavioural, and is declared as such in the privacy manifest.

## Privacy manifest and nutrition labels

[`PrivacyInfo.xcprivacy`](../Scaffold/PrivacyInfo.xcprivacy) declares what the SDKs
collect once configured, all **not linked** and **not for tracking**. In App Store
Connect, answer:

- Diagnostics → Crash Data, Performance Data, Other Diagnostic Data (Sentry)
- Usage Data → Product Interaction, Other Usage Data (PostHog)
- Purchases → Purchase History (Superwall). From 4.20 the SDK also sends Superwall a hashed
  list of the third-party modules linked into the app; it describes the build, not the user,
  and stops only with `eventTrackingBehavior = .none`.
- Location → Coarse Location (PostHog), unless `disableGeoIp` is set. PostHog infers location
  from the IP address, and Apple asks for the data types an IP address is used for
  ([app privacy details](https://developer.apple.com/app-store/app-privacy-details/)).

Purposes are Analytics and App Functionality, not linked, not tracking. Two things
change that: sending an email address (add Contact Info, linked) or a real user ID
(add Identifiers → User ID, linked).

## Logs

`Log.app`, `Log.network`, `Log.purchases`, `Log.analytics`, `Log.storage` are
`os.Logger`s under the bundle identifier. Interpolated values are redacted in release
unless marked `privacy: .public`. Logs are for a developer reading a device; anything
that must reach a human in production goes through the crash reporter.
