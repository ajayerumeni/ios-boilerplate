# Age assurance

The Declared Age Range API asks a person to share an age range, never a birthdate: the app
names up to three age gates (such as 13, 16 and 18) and gets back the range the person falls
in. Parents in a Family Sharing group decide app by app whether a child's range is shared.
Apple frames it as required where the law requires it: in those regions the app must check
the age of the people using it. Whether a clone needs it depends on its audience and
regions, so the starter does not ship it. Sources:
[age assurance](https://developer.apple.com/support/age-assurance),
[Declared Age Range](https://developer.apple.com/documentation/declaredagerange/). Checked
against Apple's page in December 2026, which covers iOS 26.2 through 26.5.

1. **Capability.** Signing & Capabilities → Declared Age Range, which adds the
   `com.apple.developer.declared-age-range` entitlement.
2. **Availability.** The framework needs iOS 26 and `isEligibleForAgeFeatures` iOS 26.2, so
   the code sits behind `if #available(iOS 26.2, *)` and the iOS 18 path gets the no-op.
3. **Ask.** When `AgeRangeService.shared.isEligibleForAgeFeatures` is `true`, age assurance
   applies to this person. Request a range with `requestAgeRange(ageGates:_:_:in:)` in
   UIKit or the SwiftUI environment value. Outside regulated regions a person can decline,
   which answers `declinedSharing`.
4. **Gate.** Use `lowerBound`; `nil` means below the lowest gate. Treat the answer as a
   range, not an age. The request throws when it fails or the service is unavailable; keep
   age-gated features locked until a read succeeds.
5. **Verification method.** From iOS 26.5, a range confirmed by credit card or government
   ID comes back as `AgeRangeDeclaration.confirmed`; `paymentChecked` and
   `governmentIDChecked` are no longer returned for those people. Handle `confirmed`, keep
   the older values for iOS 26.2–26.4, and build with the iOS 26.5 SDK or later (the pinned
   Xcode already is).
6. **Significant updates (iOS 26.4).** `AgeRangeService.requiredRegulatoryFeatures` says
   which regulatory features apply. Where a parent must consent to a significant update,
   present `showSignificantUpdateAcknowledgement(in:updateDescription:)` and ask through
   PermissionKit's `SignificantAppUpdateTopic`. Until the parent consents, the child stays
   locked out of whatever the update covers — the same fail-closed rule as step 4. What
   counts as significant is a legal call, not an engineering one.
7. **Revoked consent.** When a parent revokes consent Apple stops the app launching. Your
   server handles the `RESCIND_CONSENT` App Store Server Notification, which needs server
   notifications enabled for the app.
8. **Wire it.** A protocol and a `NoOp…` type in `Core/AgeAssurance/`, a branch in
   `AppEnvironment`, and, since it has no key, an entry in `AppEnvironmentTests`' list of
   non-vendor properties. Test age scenarios in the Sandbox environment.
