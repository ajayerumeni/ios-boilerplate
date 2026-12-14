# Configuration

## Why there is no `.env`

`.env` is a runtime mechanism: the process reads variables from the shell that
launched it. An iOS app has no such shell — it is a signed bundle launched by the
system on someone's device. So configuration is either **baked in at build time** or
**fetched at runtime** from a server you control.

`xcconfig` is the build-time mechanism, and it is this project's `.env`.

## Layout

```text
Config/
├── Shared.xcconfig           Common values. Tracked.
├── Debug.xcconfig            Debug overrides. Tracked.
├── Release.xcconfig          Release overrides. Tracked.
├── Secrets.example.xcconfig  Documents every key. Tracked.
└── Secrets.xcconfig          Your real values. Gitignored, optional.
```

`Shared.xcconfig` ends with `#include? "Secrets.xcconfig"`. The `?` makes the include
optional, which is what lets a fresh clone build before you have created the file.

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

| Key | Where to find it | Blank means |
|---|---|---|
| `DEVELOPMENT_TEAM` | developer.apple.com → Membership → Team ID | Signing must be set manually in Xcode |
| `APP_BUNDLE_ID` | You choose it | — (has a default) |
| `API_BASE_URL` | Your backend's base URL | `APIUserRepository` returns sample data and makes no request |
| `SUPERWALL_API_KEY` | Superwall → Settings → Keys → Public API Key (`pk_…`) | Purchases no-op; nobody is entitled |
| `SENTRY_DSN` | Sentry → Settings → Projects → Client Keys | No crash reporting |
| `POSTHOG_API_KEY` | PostHog → Project settings → the project token (`phc_…`). A personal API key (`phx_…`) disables the SDK at setup | No analytics |
| `POSTHOG_HOST` | Your PostHog region | Defaults to EU cloud |
| `APP_GROUP_ID` | Your App Group, once a widget or extension needs one | The app writes to its own defaults |

## Turning integrations off for a run

With `DISABLE_INTEGRATIONS=1` in the process environment, `AppConfig` resolves every vendor
key and `API_BASE_URL` to nil, whatever `Secrets.xcconfig` holds. `AllTests.xctestplan` and
the UI tests set it, because hosted unit tests run inside the Debug app and would otherwise
start every configured SDK and call the real backend. Set it in a scheme's Run environment
to try the unconfigured app on a keyed clone.

## Release builds

`build.yml` writes `Config/Secrets.xcconfig` from the secrets of the same names on the
`testflight` environment before it archives. A secret left unset is left out of the file, so that integration ships as its
no-op. The full list is in the README's release secrets.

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

A gitignored `Secrets.xcconfig` keeps keys out of git history and away from
contributors. It does nothing for the shipped binary. Anything baked in through
`Info.plist` or a build setting is recoverable from the app package with `strings`, a
disassembler, or a proxy. OWASP MAS covers this as
[MASWE-0004](https://mas.owasp.org/MASWE/MASVS-STORAGE/MASWE-0004/).

The keys in the table above are *publishable client keys* — Superwall's public API key,
Sentry's DSN, PostHog's project token are all designed to ship inside clients, and
extraction is not a vulnerability for them.

Any key that authorizes real spend or reads user data is different, and does **not**
belong here regardless of gitignore. Put it behind your own backend: the server holds
the real credential, the app receives short-lived scoped tokens, and
[App Attest](https://developer.apple.com/documentation/devicecheck/establishing-your-app-s-integrity)
verifies the request came from a genuine build of your app.

The two mechanisms solve different problems. Gitignore protects the repository;
a backend proxy protects the credential. Neither substitutes for the other.
