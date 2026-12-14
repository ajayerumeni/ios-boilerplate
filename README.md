<div align="center">

<img src="Scaffold/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="104" alt="App icon" />

# Scaffold

**The SwiftUI foundation for shipping premium iOS apps.**

Swift 6 with main-actor default isolation, fail-closed purchases, Sentry and PostHog, a
tokenised design system with haptics, and one gate that runs identically on a laptop and in
CI. Every vendor integration is dormant until it has a key.

<br/>

[![CI](https://github.com/ajayerumeni/ios-boilerplate/actions/workflows/ci.yml/badge.svg)](https://github.com/ajayerumeni/ios-boilerplate/actions/workflows/ci.yml)
[![Swift 6](https://img.shields.io/badge/Swift-6-fa7343?logo=swift&logoColor=white)](https://swift.org)
[![iOS 18+](https://img.shields.io/badge/iOS-18%2B-000000?logo=apple&logoColor=white)](https://developer.apple.com/ios/)
[![Xcode 27](https://img.shields.io/badge/Xcode-27-1575F9?logo=xcode&logoColor=white)](https://developer.apple.com/xcode/)
[![Swift Testing](https://img.shields.io/badge/tests-Swift%20Testing-3fb950)](#testing)
[![MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

</div>

---

## Setup

Needs Xcode 27.2 (the version CI pins as `XCODE_VERSION` in
[`ci.yml`](.github/workflows/ci.yml)) and [mise](https://mise.jdx.dev/getting-started.html).

```bash
./scripts/rename-project.py MyApp   # once, in a new app; shows the plan, then asks before changing anything
mise install                        # SwiftLint, SwiftFormat, xcbeautify, lefthook, pinned in mise.toml
mise exec -- lefthook install       # git hooks
make check                          # the gate
```

`make check` runs doctor, format check, lint, a Release build and the test plan. CI runs the
same target. It passes on a clean checkout with no vendor accounts. Coding agents also need
`make skills` and the steps in [`docs/agent-tools.md`](docs/agent-tools.md).

## What's inside

| | |
|---|---|
| **Swift 6** | Main-actor default isolation, approachable concurrency, warnings as errors. |
| **One gate** | `make check` locally and in CI. Hooks format and lint staged Swift, enforce Conventional Commits, and run tests before push. |
| **Fail-closed paywall** | A Superwall gate that never unlocks on an error or an unresolved status. Pinned by tests. |
| **Env-gated SDKs** | No key, no vendor. Every integration resolves to a no-op until configured, and tests run with integrations disabled. |
| **Observability** | Sentry for crashes, hangs, performance and error-only replay; PostHog for analytics and flags. dSYMs uploaded from CI. A rendered error is always reported. |
| **Design system** | Semantic tokens for colour, spacing, radius and type. Press feedback that respects Reduce Motion. A five-word haptic vocabulary. |
| **Store readiness** | Privacy manifest, export-compliance declaration, Xcode Enhanced Security, device-only Keychain, an accessibility audit in the UI tests. |
| **Guardrails** | SwiftLint rules that confine each vendor SDK to one file and keep `Domain/` Foundation-only. |
| **Agent-ready** | [`AGENTS.md`](AGENTS.md), pinned skills including Apple's SwiftUI guidance from Xcode, and MCP servers for Superwall, Sentry, PostHog and Xcode. |

## Development

```bash
make quick       # format check, lint, unit tests
make check       # the gate
make format      # rewrite sources
make help        # every target
```

Hooks: pre-commit formats and lints staged Swift, commit-msg enforces Conventional
Commits, pre-push blocks `main`, refuses a push at a remote whose name doesn't contain
`APP_NAME` (once the rename script is gone), and runs tests. `SKIP_BRANCH_PROTECTION=1` and
`SKIP_REPO_GUARD=1` override the two guards.

> [!IMPORTANT]
> Client-side hooks are a convenience. The control that holds is a server-side ruleset:
> ```bash
> gh api -X POST repos/{owner}/{repo}/rulesets --input .github/main-ruleset.json
> ```

## Configuration

Build-time, through `Config/*.xcconfig`, read back by `AppConfig`.

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
```

Every key is optional. An absent key selects the no-op client. Details, and the two
xcconfig traps worth knowing: [`docs/configuration.md`](docs/configuration.md).

> [!WARNING]
> An xcconfig is not a secret store. Anything in the binary is recoverable with
> `strings` ([OWASP MASWE-0004](https://mas.owasp.org/MASWE/MASVS-STORAGE/MASWE-0004/)).
> The keys here are publishable client keys. Anything that authorises spend belongs
> behind a backend.

## Architecture

Feature-first, Clean Architecture layers inside each feature. Rules and rationale:
[`docs/architecture.md`](docs/architecture.md).

```
Scaffold/
├── App/          entry point, app delegate, root view
├── Core/         DI and the composition root, configuration, networking, analytics, crash reporting, flags, purchases, storage, diagnostics
├── Features/     product areas: Presentation / Domain / Data as each earns it
└── Shared/       design system, reusable UI, errors
```

## Design system

Every visual decision is a token in
[`Theme.swift`](Scaffold/Shared/UI/DesignSystem/Theme.swift). Views read tokens off
`\.theme` and nothing else names a colour or a point value.

| Group | Tokens |
|---|---|
| `color` | `accent` `onAccent` `background` `surface` `border` `textPrimary` `textSecondary` `danger`, each an adaptive pair |
| `spacing` | `xs` 4 · `sm` 8 · `md` 16 · `lg` 24 · `xl` 32 |
| `radius` | `sm` 8 · `md` 12 · `lg` 20 |
| `font` | `screenTitle` `sectionTitle` `body` `label` `caption`, all from system text styles |
| `Haptic` | `.tap` `.selection` `.success` `.warning` `.error` via `.haptic(_:trigger:)` |

Ships with `.buttonStyle(.primary)`, `.buttonStyle(.secondary)`, `.card()` and
`AsyncButton`. Rules: [`docs/design-system.md`](docs/design-system.md).

## Integrations

| Client | Backed by | Without a key |
|---|---|---|
| `PurchaseClient` | Superwall | Nobody is entitled; SDK never configured |
| `AnalyticsClient` | PostHog | Events dropped |
| `FeatureFlagClient` | PostHog | Every flag answers with its code default |
| `CrashReporter` | Sentry | Nothing reported |
| `KeyValueStore` | UserDefaults / Keychain | Always active |
| `HTTPClient` | `URLSession` | Sample data, no request |

SDKs start in `didFinishLaunchingWithOptions`, never in an initializer, so the composition
root is side-effect free. The vendor decisions, the App Store privacy answers and the dSYM
upload: [`docs/observability.md`](docs/observability.md).

`PaywallGate` reads entitlement fail-closed. A failed read shows a retry, never the gated
content, and Superwall's `.unknown` status counts as a failed read until it resolves.
Paywalls are remote: the app names a `PaywallPlacement`, a campaign on the dashboard decides
what appears there. Setup: [`docs/purchases.md`](docs/purchases.md).

## Testing

```bash
make test
```

Swift Testing for units in `ScaffoldTests/`, mirroring the source tree
(`ScaffoldTests/Core/<Capability>/`, `ScaffoldTests/Features/<Feature>/`, shared fakes in
`ScaffoldTests/Support/`). XCUITest for flows in `ScaffoldUITests/Flows/`, including Xcode's
accessibility audit on the home screen. The test plan sets `DISABLE_INTEGRATIONS=1`, so a
clone with keys still runs its tests without contacting a vendor or its backend. Pinned: a
failed entitlement read does not grant access, and an unconfigured build holds only no-op
clients.

## CI/CD

| Workflow | Trigger | Does |
|---|---|---|
| `ci.yml` | PRs and pushes to `main` | `make check` |
| `build.yml` | push to `release/**` | `make check`, then archive, upload to TestFlight, upload dSYMs to Sentry |

<details>
<summary><strong>Release secrets</strong></summary>

<br/>

Create a `testflight` environment (Settings → Environments) before the first release run,
store these on it rather than as repository secrets, and limit its deployment branches to
the pattern `release/*`, which matches the `release/<version>` branches above. The release
job runs in that environment, so the signing certificate and App Store Connect key reach
only a run from a release branch; a workflow pushed to any other branch cannot read them.

| Secret | Purpose |
|---|---|
| `BUILD_CERTIFICATE_BASE64` | base64 of the distribution `.p12` |
| `P12_PASSWORD` | its password |
| `KEYCHAIN_PASSWORD` | temporary CI keychain password |
| `APP_STORE_CONNECT_API_KEY_BASE64` | base64 of the `.p8` |
| `APP_STORE_CONNECT_API_KEY_ID` | key ID |
| `APP_STORE_CONNECT_API_KEY_ISSUER_ID` | issuer ID |
| `DEVELOPMENT_TEAM` | team ID, written to `Config/Secrets.xcconfig` for the archive |
| `API_BASE_URL` `SUPERWALL_API_KEY` `SENTRY_DSN` `POSTHOG_API_KEY` `POSTHOG_HOST` `APP_GROUP_ID` | optional; each one set is written to `Config/Secrets.xcconfig`, and an unset one ships as its no-op |
| `SENTRY_AUTH_TOKEN` `SENTRY_ORG` `SENTRY_PROJECT` | optional; absent, the dSYM step is skipped |

Archiving from Xcode on your own machine needs none of these: it signs with your account and
reads your local `Config/Secrets.xcconfig`.

</details>

Release: bump `MARKETING_VERSION` and push a `release/<version>` branch; `build.yml`
uploads the build to TestFlight. Submit with the
[`asc`](https://github.com/rorkai/App-Store-Connect-CLI) CLI: `asc auth login` once with an
App Store Connect API key, then
`asc publish appstore --app APP_ID --ipa … --version … --submit --confirm`, and watch it
with `asc status --app APP_ID`.

### Before the first submission

- Link the privacy policy inside the app as well as in App Store Connect
  ([5.1.1(i)](https://developer.apple.com/app-store/review/guidelines/#data-collection-and-storage)).
  No screen here links to one; add it.
- Every paywall links the Terms of Use and the Privacy Policy
  ([3.1.2(c)](https://developer.apple.com/app-store/review/guidelines/#subscriptions)); see
  [`docs/purchases.md`](docs/purchases.md).
- Replace what still belongs to the template: `LICENSE`, `SECURITY.md`'s reporting
  address, the repository URLs in `.github/ISSUE_TEMPLATE/` and the README's CI badge.
- Answer the age-rating questionnaire's Shared Location and Dating and Relationships
  descriptors; every app needs them by January 12, 2027
  ([Apple](https://developer.apple.com/news/?id=yxkh08us)).
- Sending personal data to a third party, third-party AI included, needs disclosure and
  explicit permission first ([5.1.2(i)](https://developer.apple.com/app-store/review/guidelines/#data-use-and-sharing)).
- An app that adds account creation must offer account deletion in the app
  ([5.1.1(v)](https://developer.apple.com/app-store/review/guidelines/#5.1.1v)).
- From April 2027, uploads must be built with the iOS 27 SDK
  ([Apple](https://developer.apple.com/app-store/submitting/)); the pinned Xcode already is.
- In the Sentry project, turn on Security & Privacy → Prevent Storing of IP Addresses.
- PostHog infers location from the IP address, which the privacy label declares as Coarse
  Location, unless `disableGeoIp` is set in `PostHogAnalyticsClient`.
- If the app is used where the law requires age assurance, see
  [`docs/recipes/age-assurance.md`](docs/recipes/age-assurance.md).

## Capabilities

Widgets, push notifications, HealthKit, deep links and age assurance are not shipped. Each
has a recipe that plugs into a seam already here: [`docs/recipes/`](docs/recipes/README.md).

## Contributing

[`CONTRIBUTING.md`](CONTRIBUTING.md) · [`SECURITY.md`](SECURITY.md) ·
[`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)

## License

[MIT](LICENSE).
