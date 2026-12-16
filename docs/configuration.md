# Configuration

An iOS app has no launching shell to read a `.env` from, so configuration is baked in at
build time through `xcconfig`, or fetched at runtime from a server you control.

## Layout

```text
Config/
├── Shared.xcconfig           Identity and public values. Tracked.
├── Debug.xcconfig            Debug overrides. Tracked.
├── Release.xcconfig          Release overrides. Tracked.
├── Secrets.example.xcconfig  The vendor keys. Tracked.
└── Secrets.xcconfig          Your vendor keys. Gitignored, optional.
```

`Shared.xcconfig` ends with `#include? "Secrets.xcconfig"`. The `?` makes the include
optional, which is what lets a fresh clone build before you have created the file.

Because the include comes last, any key `Secrets.xcconfig` assigns wins over
`Shared.xcconfig`, **even an empty one**. Keep identity and public values (team, bundle
ID, API URL, App Group, links) in `Shared.xcconfig` and only vendor keys in
`Secrets.xcconfig`. `make doctor` warns when a local `Secrets.xcconfig` repeats the team,
bundle ID, API URL, App Group or PostHog host. Release CI relies on the same precedence on purpose:
it writes the team ID and any configured values into `Secrets.xcconfig` before archiving.

Values reach the app through `Info.plist`, which carries `$(VAR)` substitutions, and
are read back by `AppConfig`.

## Getting started

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
```

Fill in what you have. Leave the rest blank.

**Every integration key is optional.** An absent or empty key selects the no-op
implementation of its client, so the app builds, runs, and tests green with no vendor
accounts at all. `AppEnvironmentTests` enforces that for every client `AppEnvironment` holds.

## Keys

In `Shared.xcconfig`:

| Key | Where to find it | Blank means |
|---|---|---|
| `APP_NAME` | Set by `scripts/rename-project.py` | — |
| `DEVELOPMENT_TEAM` | developer.apple.com → Membership → Team ID | Signing must be set manually in Xcode |
| `APP_BUNDLE_ID` | You choose it | — (has a default) |
| `API_BASE_URL` | Your backend's base URL | `APIUserRepository` returns sample data and makes no request |
| `POSTHOG_HOST` | Your PostHog region | Defaults to EU cloud |
| `APP_GROUP_ID` | Your App Group, once a widget or extension needs one | The app writes to its own defaults |
| `PRIVACY_POLICY_URL` `TERMS_OF_USE_URL` | Your published pages. App Review expects both on a subscription app | Its Settings row is hidden |
| `SUPPORT_EMAIL` | The inbox that answers users | "Contact support" is hidden |
| `APP_STORE_ID` | App Store Connect → App Information → Apple ID (digits) | "Rate the app" is hidden |
| `APP_URL_SCHEME` | Derived from `APP_NAME` (`MyApp` answers `myapp://`) | — |

In `Secrets.xcconfig`:

| Key | Where to find it | Blank means |
|---|---|---|
| `SUPERWALL_API_KEY` | Superwall → Settings → Keys → Public API Key (`pk_…`) | Purchases no-op; nobody is entitled |
| `SENTRY_DSN` | Sentry → Settings → Projects → Client Keys | No crash reporting |
| `POSTHOG_API_KEY` | PostHog → Project settings → the project token (`phc_…`). A personal API key (`phx_…`) disables the SDK at setup | No analytics |

## Turning integrations off for a run

With `DISABLE_INTEGRATIONS=1` in the process environment, `AppConfig` resolves every vendor
key and `API_BASE_URL` to nil, whatever `Secrets.xcconfig` holds, and `AppEnvironment` swaps
the notification scheduler for its no-op so no run reaches the permission prompt.
`AllTests.xctestplan` and
the UI tests set it, because hosted unit tests run inside the Debug app and would otherwise
start every configured SDK and call the real backend. Set it in a scheme's Run environment
to try the unconfigured app on a keyed clone.

## Release builds

`build.yml` writes `Config/Secrets.xcconfig` from the secrets of the same names on the
`testflight` environment before it archives. A secret left unset is left out of the file, so
that integration ships as its no-op. The full list is in the README's release secrets.

## Two traps this layout already works around

**`//` starts a comment anywhere in a line, including mid-value.** Writing
`POSTHOG_HOST = https://eu.i.posthog.com` silently yields `https:`. The fix is to break
up the slash *pair* with an empty expansion — `$()` must sit **between** the two
slashes:

```
POSTHOG_HOST = https:/$()/eu.i.posthog.com    # correct
POSTHOG_HOST = https:$()//eu.i.posthog.com    # still truncates to "https:"
```

**Target-level build settings beat xcconfig.** A value hardcoded in the target's Build
Settings silently wins over the same key in an xcconfig, and nothing warns you. The app
target therefore sets `PRODUCT_BUNDLE_IDENTIFIER` only to `$(APP_BUNDLE_ID)` and sets no
`DEVELOPMENT_TEAM`. If you set either in Xcode's UI, you have overridden the xcconfig and
should expect the config layer to stop working for that key.

Verify what actually resolved:

```bash
xcodebuild -project Scaffold.xcodeproj -target Scaffold -showBuildSettings \
  | grep DEVELOPMENT_TEAM
```

## This is not a secret store

Gitignoring `Secrets.xcconfig` keeps keys out of the repository, not out of the binary:
anything baked in is recoverable with `strings`
([MASWE-0004](https://mas.owasp.org/MASWE/MASVS-STORAGE/MASWE-0004/)). The keys above are
publishable client keys, designed to ship inside apps. A key that authorizes spend or reads
user data belongs behind your own backend, which hands the app short-lived scoped tokens and
can check with
[App Attest](https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity)
that a request came from a genuine build.
