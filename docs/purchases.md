# Purchases

Superwall owns the whole purchase path: StoreKit 2 transactions, restores, entitlement
state and the paywall itself. There is no custom `PurchaseController` and no
receipt-validation code in the app. The app's side is three small pieces:

| Piece | Where | Job |
|---|---|---|
| `PurchaseClient` | `Core/Purchases/` | The vendor-neutral seam. Tests and previews never see the SDK. |
| `SuperwallPurchaseClient` | `Core/Purchases/` | Maps Superwall's subscription status onto `Entitlement`. |
| `PaywallGate` | `Features/Paywall/` | Wraps paid content; presents the paywall for a `PaywallPlacement`. |

With `SUPERWALL_API_KEY` blank, `AppEnvironment` selects `NoOpPurchaseClient`: nobody is
entitled, the SDK is never configured, and no request leaves the device.

## Going live

1. **Key.** Create the app at superwall.com and copy Settings → Keys → Public API Key into
   `SUPERWALL_API_KEY` in `Config/Secrets.xcconfig`.
2. **Products.** Add your App Store Connect product identifiers under Products and attach
   each to an entitlement. A single-tier app needs nothing more — the client accepts any
   active entitlement by default.
3. **Campaign.** Create a campaign, add the placement `premium_feature` (the raw value of
   `PaywallPlacement.premiumFeature`) and attach a paywall. Without a campaign for the
   placement, the paywall sheet reports that no plans are available.
4. **Apple connection.** Under Settings → Revenue Tracking, give Superwall an App Store
   Connect API key, an In-App Purchase key and App Store Server Notifications; "Set up with
   Apple" does all three. The notifications are how refunds, renewals and billing retries
   reach Superwall without the app open.
5. **Legal links.** Apple requires a subscription's purchase screen to link the Terms of Use
   (EULA) and the Privacy Policy
   ([3.1.2(c)](https://developer.apple.com/app-store/review/guidelines/#subscriptions)).
   The paywall is that screen, so add both links in the paywall editor of every paywall,
   and the EULA link to the app's description in App Store Connect.
6. **Test.** `superwall products storekit --out <file>` writes a StoreKit configuration file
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
campaign. An app with tiers passes `entitlementIdentifier:` to `SuperwallPurchaseClient`
in `AppEnvironment`, so the gate unlocks on that tier only.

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
  One that adds accounts calls `Superwall.shared.identify(userId:)` after sign-in and
  `reset()` after sign-out, behind two new `PurchaseClient` methods.
- **Soft upsells.** For a feature that should stay usable when no paywall matches, call
  `Superwall.shared.register(placement:feature:)` from behind a new `PurchaseClient`
  method, not from a view.
- **Analytics forwarding.** Superwall measures its own paywall funnel. To mirror it into
  PostHog, implement `SuperwallDelegate.handleSuperwallEvent(withInfo:)` and map the
  events you need onto `AnalyticsEvent.Name` cases.
- **Web checkout.** Needs the Associated Domains capability with
  `applinks:<your web paywall domain>` and each opened URL passed to
  `Superwall.handleDeepLink(_:)` ([Superwall](https://superwall.com/docs/ios/quickstart/in-app-paywall-previews));
  see the [deep links recipe](recipes/deep-links.md) for where that lives.
