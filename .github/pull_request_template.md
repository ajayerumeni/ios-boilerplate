## Description

<!-- What changed and why. -->

## Verification

<!-- Paste the real output of `make check`. "Tests pass" without a run is a claim, not a result. -->

```
```

- [ ] **`make check` passes** locally, output pasted above.
- [ ] **Env gating holds.** A clone with no `Config/Secrets.xcconfig` still builds, runs and tests green and contacts no vendor. New integration? A protocol and a `NoOp…` type in `Core/`, a branch in `AppEnvironment`, a key in `AppConfig`, `Info.plist` and `Config/Secrets.example.xcconfig`, and a SwiftLint import rule.
- [ ] **Entitlement reads stay fail-closed.** A failed read shows a retry, never the gated content.
- [ ] **Tests added or updated** for the behaviour changed — or a note above saying why none apply.
- [ ] **No lint rule, hook, ruleset or invariant test weakened.**
