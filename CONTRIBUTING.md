# Contributing

This is a foundation, not an app. A change lands here only if every app built on it
needs it. Product behaviour belongs in the app.

## Setup

```bash
mise install                    # tools pinned in mise.toml
mise exec -- lefthook install   # pre-commit, commit-msg, pre-push hooks
make check                      # the gate
```

Use the Xcode version CI pins (`XCODE_VERSION` in `.github/workflows/ci.yml`); `make doctor`,
the first step of `check`, warns when yours differs and fails when a pinned tool is missing.

Run `make check` before you change anything. On a clean clone it passes with no vendor
accounts and no `Config/Secrets.xcconfig`. If it fails there, that is a bug in the
template — open an issue with the output.

Do not run `scripts/rename-project.py`. That script is for someone starting an app from
this template. In a contributor clone it renames the project out from under you.

## Commits

Conventional Commits, enforced by the `commit-msg` hook
(`scripts/check-commit-msg.sh`). Format `<type>[optional scope]: <description>`, subject
capped at 72 characters. Types: `feat` `fix` `docs` `style` `refactor` `perf` `test`
`build` `ci` `chore` `revert`. Merge and revert commits are exempt.

```
feat(home): add pull to refresh
```

## Pull requests

Branch off `main`; the pre-push hook blocks pushing to `main` directly. PRs are
squash-merged (`.github/main-ruleset.json` allows only that), so the PR title becomes the
commit subject and is a Conventional Commit too.

`make check` must pass before you open a PR. Paste the real output into the PR template.
CI runs the same target as the `make check` status check.

## What a PR is judged against

### The env-gating invariant

A clone with no `Config/Secrets.xcconfig` must build, run and test green, and contact no
vendor. An absent or empty key resolves to the no-op implementation of its client.
`AppEnvironment` is the only place that decision is made; nothing else branches on a key.
`AppEnvironmentTests` enforces this, including for clients added later.

Adding an integration means all of: a protocol and a `NoOp…` type in `Core/`, a branch in
`AppEnvironment`, a key in `AppConfig`, `Info.plist` and `Config/Secrets.example.xcconfig`,
and a SwiftLint import rule copied from the existing vendor ones. Vendor SDKs start in
`ScaffoldAppDelegate`, never in an initializer, so constructing the composition root stays
free of side effects.

A PR that breaks this is declined regardless of what else it does.

### Entitlement reads are fail-closed

A failed entitlement read shows a retry, never the gated content and never a free
unlock. `PaywallGateTests` pins this. If a change makes a failed read grant access, that
is a defect regardless of what else it fixes.

### Architecture

The rules are in [`docs/architecture.md`](docs/architecture.md) — dependency direction,
what belongs in `Presentation` / `Domain` / `Data`, and when a layer earns its place.
Read it before moving code between folders or adding a use case.

### Tests

Tests mirror the source tree: `ScaffoldTests/Core/<Capability>/`,
`ScaffoldTests/Features/<Feature>/`, fakes shared by two or more tests in
`ScaffoldTests/Support/`, XCUITest flows in `ScaffoldUITests/Flows/`. A feature earns view
model and use case tests before it earns a UI test.

A PR does not weaken a lint rule, hook, ruleset or invariant test to get green.

`make feature NAME=<Name>` generates a feature folder and its tests from
`scripts/templates/feature/`. A change to the layout or conventions it encodes updates
those templates in the same PR; CI renames a scratch copy of the template, generates a
feature in it and builds the result, so a template that drifts fails there.

A PR that changes a screen includes `make shots` output for it: the screenshots of
onboarding, Home and Settings at the default and largest text sizes, from `.shots/`. They
are for the reviewer; nothing compares pixels.

## Localizable.xcstrings

The string catalog syncs from source when you build in Xcode, not from `make build` —
`xcodebuild` emits the extracted strings but only the IDE writes them back into the file.
If you add user-facing text and the catalog looks stale, open the project and build once.
