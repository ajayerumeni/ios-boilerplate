# Purchases

Superwall owns the whole purchase path: StoreKit 2 transactions, restores, entitlement
state and the paywall itself. There is no custom `PurchaseController` and no
receipt-validation code in the app. The app's side is a few small pieces:

| Piece | Where | Job |
|---|---|---|
| `PurchaseClient` | `Core/Purchases/` | The vendor-neutral seam. Tests and previews never see the SDK. |
| `SuperwallPurchaseClient` | `Core/Purchases/` | Maps Superwall's subscription status onto `Entitlement`, identifies the install, sets attributes and forwards paywall events to analytics. |
| `InstallIdentity` | `Core/Identity/` | The install id that Superwall, PostHog and the App Store share. |
| `PaywallGate` | `Features/Paywall/` | Wraps paid content; presents the paywall for a `PaywallPlacement`. |
| `.paywall(_:params:isPresented:onResult:)` | `Features/Paywall/` | Presents a paywall that is a step rather than a lock, such as the end of onboarding. |

With `SUPERWALL_API_KEY` blank, `AppEnvironment` selects `NoOpPurchaseClient`: nobody is
entitled, the SDK is never configured, and no request leaves the device.

## Going live

1. **Key.** Create the app at superwall.com and copy Settings → Keys → Public API Key into
   `SUPERWALL_API_KEY` in `Config/Secrets.xcconfig`.
2. **Products.** Add your App Store Connect product identifiers under Products and attach
   each to an entitlement. A single-tier app needs nothing more — the client accepts any
   active entitlement by default.
3. **Campaigns.** Create a campaign for each placement the app uses (see
   [Placements](#placements)) and attach a paywall. Without a campaign for a placement, the
   gate reports that no plans are available and the `.paywall` modifier closes at once.
4. **Apple connection.** Under Settings → Revenue Tracking, give Superwall an App Store
   Connect API key, an In-App Purchase key and App Store Server Notifications; "Set up with
   Apple" does all three. The notifications are how refunds, renewals and billing retries
   reach Superwall without the app open.
5. **Legal links.** Apple requires a subscription's purchase screen to link the Terms of Use
   (EULA) and the Privacy Policy
   ([3.1.2(c)](https://developer.apple.com/app-store/review/guidelines/#subscriptions)).
   The paywall is that screen, so add both links in the paywall editor of every paywall,
   and the EULA link to the app's description in App Store Connect.
6. **PostHog.** Under Integrations → Analytics, enable PostHog. See
   [Two event pipelines](#two-event-pipelines) for what it adds.
7. **Apple Ads.** Under Integrations → Apple Search Ads, turn on "Basic Apple Search Ads".
   See [Attribution](#attribution).
8. **Trial reminder.** For each paywall that offers a free trial, add a notification under
   Notifications in the paywall editor. See [Trial reminders](#trial-reminders).
9. **Test.** `superwall products storekit --out <file>` writes a StoreKit configuration file
   from the dashboard's products; select it in the scheme's Run options for local purchases.
   Superwall's [Test Mode](https://superwall.com/docs/ios/guides/test-mode) simulates
   purchases with no file or sandbox account. Webhooks and revenue tracking need real
   sandbox purchases, such as TestFlight with a sandbox Apple ID.

The paywall's design, copy, products, audience and experiments all live on the dashboard
and change without a release. The placement name is the only contract between the two.

## Gating content

The gate's view model is built in `App/`, the way `RootView` builds `HomeViewModel`, and
handed to the feature's view by initializer; only `App/` and `Core/DI/` import FactoryKit.

```swift
// App/RootView.swift
PremiumView(gate: PaywallGateViewModel(
    purchases: Container.shared.purchaseClient(),
    crashReporter: Container.shared.crashReporter(),
    isPaywallAvailable: Container.shared.appEnvironment().isPurchasingConfigured,
))

// Features/Premium/Presentation/PremiumView.swift
import SwiftUI

struct PremiumView: View {
    let gate: PaywallGateViewModel

    var body: some View {
        PaywallGate(viewModel: gate) {
            PremiumContent()
        }
    }
}
```

Pass `hardPaywall: true` to the view model to present full screen and return to the upsell on dismissal
rather than to the app. Whether a paywall shows a close button is part of its design:
remove it in the editor for a paywall used behind a hard gate.

A second entry point gets its own case in `PaywallPlacement` and the same raw value in a
campaign. The view model's `params:` go with the placement, for campaign rules and paywall
copy to read. An app with tiers passes `entitlementIdentifier:` to `SuperwallPurchaseClient`
in `AppEnvironment`, so the gate unlocks on that tier only.

## Presenting a paywall outside the gate

Some paywalls are a step in a flow, not a lock on content: the end of onboarding, or an
upgrade row in Settings. These use the modifier, which keeps SuperwallKit inside
`PaywallSheet.swift`:

```swift
.paywall(.onboardingComplete, params: answers, isPresented: $showsPaywall) { outcome in
    finishOnboarding()
}
```

The paywall covers the screen, and `onResult` runs once, after it has closed, with
`.purchased`, `.restored`, `.declined` or `.unavailable`. A paywall the campaign skips (a
holdout, no audience match, no campaign for the placement) closes without showing anything
and answers `.unavailable`, so the flow moves on. A load failure, or a build with no key,
shows a message with a Close button and answers `.unavailable` when closed. The outcome says
what happened in the paywall, not what the user now has: anything that unlocks content still
reads `PurchaseClient.entitlement()`. A skipped or failed paywall is logged here, not
reported to the crash reporter, because this modifier has no view model.

## Placements

A placement in code is a case of `PaywallPlacement` with the same raw value in a campaign:

| Case | Raw value | Where |
|---|---|---|
| `premiumFeature` | `premium_feature` | The default for `PaywallGate`. |
| `onboardingComplete` | `onboarding_complete` | The last onboarding step, with the answers as params. |
| `settingsUpgrade` | `settings_upgrade` | The upgrade row in Settings, for users without a subscription. |

Superwall also fires its own placements, with no app code. Add any of these to a campaign
and the paywall shows when the SDK fires them:

| Placement | Fires when |
|---|---|
| `app_install` | The SDK is configured for the first time on this install. |
| `app_launch` | The app is launched from a cold start. |
| `session_start` | The app opens at least an hour after it last went to the background. |
| `transaction_abandon` | The user cancels the App Store sheet; a discount paywall is the usual follow-up. |
| `transaction_fail` | A purchase fails, not counting the user cancelling. |
| `paywall_decline` | The user closes a paywall without buying; again, a second offer. |
| `survey_response` | The user answers a paywall's exit survey. |
| `deepLink_open` | The app passes an opened URL to `Superwall.handleDeepLink(_:)`. |

A no-code placement fires through the SDK's own presentation, not through `PaywallGate`, so
it unlocks nothing: access still comes from the gate's entitlement read.

## Identity

`ScaffoldAppDelegate` reads one install id from `InstallIdentity` before any SDK starts and
passes it to `AnalyticsClient.start(installID:)` and `PurchaseClient.start(installID:)`:

- PostHog bootstraps its anonymous id with it. The SDK applies a bootstrap only on a fresh
  install, so an install that already had an anonymous id keeps it.
- Superwall identifies with it, after `configure`. A UUID-shaped user id also becomes the
  StoreKit `appAccountToken`, so every App Store transaction carries it.
- Superwall gets PostHog's distinct id as the `posthogUserId` integration attribute, only
  while the user shares usage data.

The id is kept in `KeyValueStore`, not the keychain: deleting the app ends the install. Pass
the same id to any other tool that has to join to these two.

## Two event pipelines

Two routes carry purchase events into PostHog, and they are kept apart by name:

- **From the app.** `SuperwallPurchaseClient` sets a `SuperwallDelegate` that forwards an
  allowlist of the SDK's events through `AnalyticsClient`. Each carries `paywall_id`,
  `placement`, `experiment_id` and `variant_id`, and `product_id` where there is a product.

  | Superwall event | `AnalyticsEvent.Name` | Extra properties |
  |---|---|---|
  | `paywallOpen`, `paywallClose`, `paywallDecline` | `paywallOpened`, `paywallClosed`, `paywallDeclined` | — |
  | `transactionStart`, `transactionComplete`, `transactionAbandon` | `transactionStarted`, `transactionCompleted`, `transactionAbandoned` | — |
  | `transactionFail` | `transactionFailed` | `reason`: `pending` (Ask to Buy) or `failure` |
  | `freeTrialStart`, `subscriptionStart` | `freeTrialStarted`, `subscriptionStarted` | — |
  | `transactionRestore` | `purchasesRestored` | `via`: `purchase` or `restore` |
  | `surveyResponse` | `surveyResponded` | `survey_id`, `survey_option` (never the free-text answer) |
  | `paywallResponseLoadFail` | `paywallLoadFailed` | `placement` only |
  | `attributionMatch` | `attributionMatched` | `provider`, `matched`, `source`, `confidence`, `reason` |
  | `reviewRequested` | `reviewRequested` | `source`: `paywall`, `count` |

  Everything else the SDK emits is dropped. To forward another event, add a case to
  `AnalyticsEvent.Name` and to `SuperwallPurchaseClient.analyticsEvent(for:)`, and a test to
  `SuperwallEventMappingTests`.
- **From Superwall's servers.** The dashboard's PostHog integration sends what no app can
  see: `sw_renewal`, `sw_trial_converted`, `sw_subscription_cancelled`, `sw_trial_cancelled`
  and `sw_refund`. It sets `distinct_id` from the purchase's `originalAppUserId`, which
  should be the install id the app identified with. After the first sandbox renewal, check in
  PostHog that it landed on the same person as the app's events.

The in-app "Share usage data" switch calls `PurchaseClient.setAnalyticsEnabled(_:)`. Off sets
Superwall's `eventTrackingBehavior` to `.superwallOnly`, which stops attribute updates and
placement tracking but keeps the paywall and transaction events purchasing needs, and clears
the `posthogUserId` link, so server-side events no longer join the user's PostHog person.
`.none` would also stop Apple Ads attribution, so it is not used. The switch does not reach the
server-side integration, which runs on Superwall's servers; turn that off on the dashboard if
your privacy policy requires it.

## User attributes

`PurchaseClient.setAttributes(_:)` merges attributes into those already set, for campaign
audiences and for paywall copy. The keys are the closed `UserAttribute` enum:

| Case | Key |
|---|---|
| `selfReportedSource` | `self_reported_source` |
| `onboardingAnswer(stepID)` | `onboarding_<stepID>` |

Values are `AttributeValue`: a string, an int, a bool or a date (sent as ISO 8601 in UTC).
Attributes set before `start(installID:)` are held and sent when it runs.

## Attribution

Apple Ads attribution is Superwall's, with no AdServices code in the app. With "Basic Apple
Search Ads" on, the SDK fetches the attribution token, posts it, and sets `acquisition_*`
attributes such as `acquisition_campaign_id` and `acquisition_keyword_id` for audience
filters. It emits `attributionMatch`, which reaches PostHog as `attribution_match`. AdServices
does no tracking as App Tracking Transparency defines it, so there is no ATT prompt; declare
the attribution data on the App Privacy label. "Advanced" adds campaign names and ad spend,
and needs an Apple Campaign Management API user.

For installs Apple Ads did not bring, onboarding asks where the user heard about the app
and sends the answer as `self_reported_source`.

## Trial reminders

Superwall schedules the "your trial ends soon" notification itself; the app writes no
scheduling code. Add it in the paywall editor under Notifications → Add Notification, with a
title, body and a delay counted in days before the trial ends. In sandbox, days become
minutes.

After a trial purchase the SDK asks for notification permission if it has not been granted.
If the user refuses, it shows an alert whose text `SuperwallPurchaseClient` localises. The
reminder is a pending local notification, so app code that clears pending notifications
must remove only its own identifiers, never all of them.

## Why the gate does its own read

Superwall's `register(placement:feature:)` runs the feature block whenever the campaign
says so — a non-gated paywall, a holdout group, or no audience match all let the user
through. A paywall's Gated / Non-Gated setting only decides that block, so it has no effect
on this gate. The gate asks one question instead — is there an active entitlement — and
answers it fail-closed:

| Superwall status | Gate state | Shows |
|---|---|---|
| `.active`, matching entitlement | `.entitled` | The content |
| `.inactive` | `.notEntitled` | Upsell, then the paywall |
| `.unknown`, resolves within 10 s | whichever it resolves to | — |
| `.unknown` past the timeout, a read before `start()`, any thrown error | `.failed(PresentableError)` | Retry, never the content |

`.unknown` is the case that matters. The SDK needs both the device's transactions and
its own config to resolve a status, and a first launch with no network has neither. A
subscriber who has opened the app before resolves from cache with no round-trip.

Every path that can change entitlement ends in one `refresh()`: appearing, each return to
the foreground (where an Ask to Buy approval, a purchase on another device, a refund or an
expiry shows up), retry, purchase and restore. A failed restore is left to the SDK's own
alert, whose text `SuperwallPurchaseClient` localises.

A paywall the campaign skips, or one that fails to load, renders a message with a Close
button rather than an empty cover. Skips are logged; load failures go to the crash
reporter as `PaywallGate.presentPaywall`.

## Localizing a paywall

Prices need no work. The product variables — `{{ products.primary.price }}`,
`monthlyPrice`, `period` and the rest — arrive formatted by the App Store in the currency
of the user's storefront, at the amount set for that territory in App Store Connect. A
price typed into a text box as `$8` is the one way to get this wrong: it reads `$8` in
every country. The editor previews placeholder prices; real ones appear only on a device.

Copy is localized with Liquid conditions in each text element, which
[works on any Superwall plan](https://superwall.com/docs/support/paywall-editor/localizing-paywalls-with-dynamic-values);
the dashboard's built-in localization is a Startup-plan feature.

1. Put every string in [`scripts/paywall-strings.json`](../scripts/paywall-strings.json),
   one key per text element, one entry per language. Keys are BCP 47: `fr`, `pt-BR`,
   `zh-Hant`.
2. Run `make paywall-liquid` and paste each block into its element's text box. A missing
   or empty translation fails the run rather than shipping an element stuck in English.
3. Publish. When copy changes, edit the file, rerun, and re-paste the blocks that changed.

Superwall's code-first [Framework](https://superwall.com/docs/framework) (in public beta)
keeps paywall source, copy included, in the repo, and would replace the paste step.

Three things that are easy to get wrong:

- **Which language.** `"match": "app"` tests `device.deviceLanguageCode`, the language the
  app is *running in* — so the paywall matches the app and follows the per-app language
  setting, but can only ever be a language the app itself is localized into. An
  English-only app with a translated paywall needs `"match": "device"`, which tests the
  user's first preferred language instead.
- **A trial CTA has two states.** A user who has used the trial must not be offered one.
  Translate both, and switch on the template's introductory-offer condition.
- **Text in images, and text that grows.** A slide with English baked in stays English.
  German and French run about a third longer; check every button and badge.

Verify with the scheme's App Language set to each language, not in the editor.

## Deliberately left to the app

- **Accounts.** Entitlement follows the Apple ID, so an app without sign-in needs nothing.
  One that adds accounts calls `Superwall.shared.identify(userId:)` with the account id after
  sign-in and `reset()` after sign-out, behind two new `PurchaseClient` methods. That
  replaces the install id as Superwall's user, so call `AnalyticsClient.identify` with the
  same id to keep PostHog joined.
- **Soft upsells.** For a feature that should stay usable when no paywall matches, call
  `Superwall.shared.register(placement:feature:)` from behind a new `PurchaseClient`
  method, not from a view.
- **Web checkout.** Needs the Associated Domains capability with
  `applinks:<your web paywall domain>` and each opened URL passed to
  `Superwall.handleDeepLink(_:)` ([Superwall](https://superwall.com/docs/ios/quickstart/in-app-paywall-previews));
  see the [deep links recipe](recipes/deep-links.md) for where that lives.
