# Architecture

Feature-first, with Clean Architecture boundaries inside each feature.

## Top-Level Layout

```text
Scaffold/
├── App/                    entry point, app delegate, root view
├── Core/
│   ├── Analytics/          AnalyticsClient, PostHog
│   ├── Configuration/      AppConfig from xcconfig via Info.plist; BuildEnvironment
│   ├── CrashReporting/     CrashReporter, Sentry, the report(_:context:) funnel
│   ├── DI/                 AppEnvironment (the composition root) and the Factory container
│   ├── Device/
│   ├── Diagnostics/        Log — os.Logger per category
│   ├── Errors/
│   ├── FeatureFlags/       FeatureFlagClient, the closed FeatureFlag set
│   ├── Networking/         HTTPClient
│   ├── Purchases/          PurchaseClient, the Superwall client, the closed PaywallPlacement set
│   ├── Reviews/            ReviewPrompter — the rating-prompt budget
│   └── Storage/            KeyValueStore, UserDefaults and Keychain backed
├── Features/
│   ├── Home/
│   │   └── Presentation/
│   ├── Paywall/
│   │   └── Presentation/
│   └── User/
│       ├── Data/
│       └── Domain/
├── Shared/
│   ├── Errors/
│   └── UI/
│       ├── Components/     AsyncButton
│       └── DesignSystem/   Theme, button styles, card, haptics
├── Assets.xcassets
├── Info.plist
├── Localizable.xcstrings
└── PrivacyInfo.xcprivacy
```

## Folder Responsibilities

`App/` contains the app entry point, app delegate, root view, and app-level navigation shell.

`Core/` holds services a view model receives by injection and views never import: dependency injection, configuration, networking, analytics, crash reporting, purchases, storage and logging.

`Shared/` holds what views and view states use directly: the design system, reusable components, and `PresentableError`. Feature-specific views stay in their feature.

`Features/` contains product behavior. Add a new folder for each meaningful product area, for example `Authentication`, `Profile`, `Settings`, or `Orders`.

## Feature Structure

Use these folders inside a feature when they are needed:

```text
Features/Example/
├── Presentation/
├── Domain/
└── Data/
```

`Presentation/` contains SwiftUI views, view models, view state, view-specific formatters, and screen-level components.

`Domain/` contains plain Swift models, protocols, use cases, validation, and business rules. Domain code should be portable and easy to unit test.

`Data/` contains concrete repositories, API clients, persistence, entities, DTOs, and mapping between data and domain models.

Small features do not need all three folders on day one. Add folders when the responsibility exists.

### A feature is a bounded context, not a screen

`Features/User/` has `Domain/` and `Data/` but no `Presentation/`, while `Features/Home/`
has only `Presentation/`. That asymmetry is deliberate and worth stating, because it
looks like a mistake.

A feature folder names a *bounded context* — a slice of the product's meaning. User
identity is one; it currently has no screen of its own and is consumed by Home. Home is
another; it renders and owns no persistence. Both are legitimate. A feature earns each
folder independently.

Treating a feature as a screen would merge `User` into `Home`, coupling user identity to
whichever screen happened to need it first.

### When a layer earns its place

Layers cost indirection, so each one is added when it holds something, not by default.
`Features/User/` is the reference for the default: a model and a repository protocol in
`Domain/`, one implementation in `Data/`, and the view model calling the repository
directly. Three files. Copy that, and grow it by the table below as the feature does.

| Layer | Add it when | Skip it when |
|---|---|---|
| View model | The screen coordinates async work, transforms domain data into presentation state, validates input, or holds behaviour worth testing | The view renders the inputs it is handed |
| Use case | Real business logic lives there — orchestration across repositories, validation, policy | It would only forward one call to one repository; the view model calls the repository |
| Repository | There is more than one source, or you want a test seam | Never — this is the seam that makes the rest testable |
| Entity + mapping | The wire or storage shape differs from the domain shape | The two are field-for-field identical |
| Separate data sources | A source has logic of its own — pagination, sync, a database | It is one call to `HTTPClient` or `KeyValueStore`; the repository holds it |

None of these is a rewrite later. A use case slots in between the view model and the
repository without either changing shape; an entity slots in behind the repository
without the domain noticing. That is why the protocol is the one layer kept from day one.

### State types are Equatable

The `@Observable` macro generates a setter that skips invalidating observing views when
the new value equals the current one — but only when it can compare them. A view state
that is not `Equatable` re-renders on every assignment, including redundant ones.

`HomeViewState` conforms, which is why it carries `PresentableError` rather than `Error`:
`Error` has no `Equatable` conformance, so holding one directly would forfeit the skip.
Flattening a domain error to what the UI renders is the view model's job regardless.

### Sections are separate View types

Each distinct region of a screen is its own `View` struct taking only the fields it reads,
never a `private var header: some View` computed property. A computed property is inlined
into the parent's body and shares its invalidation boundary, so it reduces nothing. See
the `swiftui-specialist` skill's `structure.md` for the full reasoning.

## Dependency Direction

Dependencies should point inward:

```text
Presentation -> Domain <- Data
Core/DI wires concrete implementations together.
```

Rules:

- Domain defines protocols; Data implements them.
- Presentation calls Domain protocols: a repository, or a use case once one exists.
- Core/DI creates concrete objects and connects dependencies.
- Domain imports Foundation only; SwiftLint fails the build on anything else.
- Types with dependencies take them by initializer.

## Testing Layout

Tests mirror the source tree:

```text
ScaffoldTests/
├── Core/<Capability>/      e.g. DI/AppEnvironmentTests.swift
├── Features/<Feature>/     e.g. Paywall/PaywallGateTests.swift
└── Support/                fakes shared by two or more tests

ScaffoldUITests/
└── Flows/
```

Unit tests cover view models, use cases, repositories, mapping and error handling. XCUITest
covers user journeys on top of them, never instead of them.

## Growing past the starter

The layout above scales to a few dozen features without change. Two things become
worth doing once a team or a build time demands them, and not before:

- **Local Swift packages** for `Core/` and `Shared/` once a second target (a widget,
  an App Clip) needs them or incremental builds drag. File-system-synchronized groups
  already remove the merge-conflict reason to reach for Tuist or XcodeGen.
- **A router** once there are more than a handful of screens or a deep link to
  honour. See [`recipes/deep-links.md`](recipes/deep-links.md).

## Adding A New Feature

1. Create `Scaffold/Features/<FeatureName>/`.
2. Add `Presentation/`, `Domain/`, and `Data/` only as needed.
3. Define the model and the repository protocol in `Domain/`. Add a use case only when there is logic for it.
4. Implement concrete data access in `Data/`.
5. Register concrete dependencies in `Core/DI/Container.swift`.
6. Add tests under `ScaffoldTests/Features/<FeatureName>/`.
