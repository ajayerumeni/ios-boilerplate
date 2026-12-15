# Deep links

What ships: `DeepLink` in `App/Navigation/` parses a URL, and `AppRouter` is the one place a
link becomes navigation. `RootView`'s `.onOpenURL` and the notification tap handler both feed
it. A link that arrives before onboarding finishes is held as `AppRouter.pendingLink` and
opened when Home appears (`becomeReady()`). A URL is user input: an unrecognised route parses
to `nil` and opens nothing.

The custom scheme is `APP_URL_SCHEME`, derived from `APP_NAME`: `MyApp` answers
`myapp://settings`, where the route is the host. A universal link routes by its first path
component, `https://example.com/settings`. Use universal links for anything that reaches
users; the custom scheme for notification taps and app-to-app handoff.

## 1. Associated domain (universal links)

Signing & Capabilities → Associated Domains → `applinks:example.com`. Host
`/.well-known/apple-app-site-association` on that domain with your team ID and bundle
ID. Apple's CDN fetches it within 24 hours, and installed devices check for updates about
once a week.

## 2. A new route

1. A case in `DeepLink` and its route string in `init?(url:)`.
2. What it opens in `AppRouter.open(_:)`; a new screen also gets an `AppRouter.Route` case.
3. The screen for that route in the `navigationDestination` in `App/RootView.swift`.
4. Both URL shapes in `DeepLinkTests`.

## 3. Superwall web checkout

An app using Superwall's web checkout offers each URL to Superwall first. Only
`SuperwallPurchaseClient` may import the SDK, so add a `handleDeepLink(_ url: URL) -> Bool`
requirement to `PurchaseClient`, implement it there with `Superwall.handleDeepLink(_:)`, and
fall through to `DeepLink` when it returns `false`.
