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

The rules in [`AGENTS.md`](AGENTS.md), with the reasoning in
[`docs/architecture.md`](docs/architecture.md). Two kinds of change are declined outright,
whatever else the PR does:

- Breaking env-gating: a clone with no `Config/Secrets.xcconfig` must build, run and test
  green and contact no vendor (`AppEnvironmentTests`).
- Letting a failed or unresolved entitlement read show gated content (`PaywallGateTests`).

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
