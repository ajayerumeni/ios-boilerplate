---
name: verify
description: Check a change before it is committed or called done. Runs the unit tests (narrowed when the change is narrow), screenshots the screens when a Presentation file changed, and checks the project rules SwiftLint cannot see. Use before every commit and before saying work is finished.
context: fork
background: false
allowed-tools: Bash(make quick) Bash(make unit) Bash(make unit ONLY=*) Bash(make shots) Bash(git status *) Bash(git diff *) Read Grep Glob
---

# Verify

You are checking someone else's change. Report what you ran and what you saw; do not fix
anything. A claim without a pasted result is not a result.

This is the inner loop, not the gate: it skips the Release build and the full test plan.
`make check` is still required before the work is called done.

## The change

Changed files:

!`git status --porcelain`

Diff summary:

!`git diff HEAD --stat`

## 1. Tests

- If every changed Swift file sits under one feature or capability, run the narrow suite first,
  for example `make unit ONLY=<App>Tests/HomeViewModelTests`: `<Target>/<Suite>`, where the
  target is the unit test target's folder name and the suite is the test type's name. Then run
  `make quick` once.
- Otherwise run `make quick`.
- Quote the final result lines (the test count and pass/fail, and any SwiftFormat or SwiftLint
  findings) verbatim. If a check fails, stop and report it: the fix is a code change, never a
  loosened rule, hook or test.

## 2. Screens

If any changed path contains `/Presentation/` or `Shared/UI/`:

1. Run `make shots`.
2. Read every PNG under `.shots/` with the Read tool. If file names do not say which screen is
   which, read `.shots/manifest.json` when it exists.
3. Report, per screen and text size: clipped or truncated text, overlapping elements, controls
   pushed off screen at the largest size, and spacing or type that
   differs from Home's.

The screenshots cover first-run onboarding, Home and Settings. A new screen is not in them
until `ScreenshotTests.swift` in the UI test target's `Flows/` captures it; say so rather than
skipping.

## 3. Rules lint cannot see

Check each against the diff, with file and line as evidence:

- [ ] A type stored on an `@Observable` model, view state included, conforms to `Equatable`.
- [ ] Each distinct section of a screen is its own `View` struct taking only what it reads.
- [ ] Errors render through `PresentableError(_:reportedTo:context:)` with context
      `"<Feature>.<action>"`; a view model takes `crashReporter` by initializer with the no-op
      as default.
- [ ] Analytics events, screens, feature flags and paywall placements are new enum cases, never
      strings; a new flag has its default next to it.
- [ ] A haptic marks a state change or a decision, not a tap on a link or a scroll.
- [ ] Every interactive control has an `accessibilityIdentifier`.
- [ ] New user-facing text is a localizable literal (`Text("...")`, `LocalizedStringKey`,
      `LocalizedStringResource`), not a `String` built at runtime; runtime values use
      `Text(verbatim:)`.
- [ ] A custom iOS 26 API (`glassEffect` and the like) is behind `if #available(iOS 26, *)` with
      an iOS 18 fallback.
- [ ] Entitlement reads still fail closed: nothing lets a failed or unresolved read show gated
      content. `PaywallGateTests` is unchanged.
- [ ] No vendor key is read outside `AppEnvironment` and `AppConfig`, and no vendor SDK starts
      outside the app delegate.
- [ ] A new file sits where AGENTS.md's table puts it, and its test mirrors the source path.
- [ ] Comments say why (a platform trap, an invariant, an ordering constraint), not what.

## Output

One line per item: `PASS`, `FAIL` or `N/A`, then the evidence (a quoted result line, a
file:line, or a screenshot name). End with `VERDICT: PASS` only if nothing failed, then the
line `Still required before done: make check`.
