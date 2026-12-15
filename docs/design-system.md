# Design System

Every visual decision lives in one value, `Theme`, in
[`Scaffold/Shared/UI/DesignSystem/Theme.swift`](../Scaffold/Shared/UI/DesignSystem/Theme.swift).
Views read tokens off `\.theme`; nothing else in the app names a colour, a corner radius or
a point value. This is the same contract as a CSS variable block — change the values in one
place and every screen follows.

## Rebranding

Two steps, and an optional third.

```swift
// 1. Define your theme. A `static let`, not a computed property — see "Why static let".
extension Theme {
    static let acme = Theme(
        color: ColorTokens(
            accent: Color(light: .init(red: 0.85, green: 0.25, blue: 0.10), dark: …),
            …
        ),
        spacing: .init(xs: 4, sm: 8, md: 16, lg: 24, xl: 32),
        radius: .init(sm: 4, md: 6, lg: 10),   // squarer corners, whole app
        font: .init(screenTitle: .system(.largeTitle, design: .serif, weight: .black), …),
        motion: Theme.standard.motion,         // keep the groups you are not changing
        elevation: Theme.standard.elevation,
        layout: Theme.standard.layout
    )
}
```

```swift
// 2. Point the root at it. `RootView` is the only injection site.
.environment(\.theme, .acme)
```

```swift
// 3. Optional: a second theme for a preview, a demo mode, or a per-tenant build.
#Preview("Acme") { RootView().environment(\.theme, .acme) }
```

To start from the shipped values instead of writing a whole theme, copy `Theme.standard`
and edit the lines you care about.

## The tokens

| Group | Tokens | Notes |
|---|---|---|
| `color` | `accent`, `onAccent`, `accentMuted`, `background`, `surface`, `border`, `textPrimary`, `textSecondary`, `danger`, `success` | Every one is an adaptive light/dark pair |
| `spacing` | `xs` 4, `sm` 8, `md` 16, `lg` 24, `xl` 32 | A 4pt scale |
| `radius` | `sm` 8, `md` 12, `lg` 20 | Controls, buttons, cards |
| `font` | `screenTitle`, `sectionTitle`, `body`, `label`, `caption` | All built from system text styles |
| `motion` | `press`, `standard`, `pressedScale` 0.97, `resolve(_:reduceMotion:)` | Animations by role |
| `elevation` | `card` | The one shadow: cards and floating controls |
| `layout` | `readableWidth` 560, `minimumHitTarget` 44 | Column width and touch size |

Tokens are named by **role**, not by appearance. `surface` rather than `white`, because in
dark mode it is not white. `onAccent` is a token rather than a hardcoded `.white` for the
same reason: an accent light enough to read against a dark background is too light to carry
white text.

`accentMuted` is a quiet, opaque wash of the accent: a selected row's fill, a pill, a
progress track. `success` marks something done; never let it be the only signal, since a
red–green colour deficiency erases it against `danger`. Both are contrast-checked:
`accent` on `accentMuted` and `success` on `surface` clear 4.5:1 in both appearances, and
`ThemeTests` pins every text pair, so a retuned colour that drops below fails the tests.

**Motion.** `press` (`.snappy(duration: 0.18)`) is a control answering a touch, `standard`
(`.smooth`) is content changing on screen. Always go through `resolve`, which returns `nil` under Reduce Motion so the change
arrives without movement:

```swift
@Environment(\.accessibilityReduceMotion) private var reduceMotion

.animation(theme.motion.resolve(theme.motion.standard, reduceMotion: reduceMotion), value: isSelected)
```

A fade is not movement; an opacity change may animate with the token directly.

**Elevation.** `elevation.card` is a `ShadowStyle`. Apply it to a fill, never to content,
which would give every text and icon its own halo:
`theme.color.surface.shadow(theme.elevation.card)`.

**Layout.** iPhone apps are resizable from iOS 27 and run full-width on iPad, so a screen's
column stops at `readableWidth` and centres:
`.frame(maxWidth: theme.layout.readableWidth).frame(maxWidth: .infinity)`. Anything tappable
is at least `minimumHitTarget` on each side.

## Components

| API | What it is |
|---|---|
| `.buttonStyle(.primary)` | Filled. At most one per screen — it is the thing you want tapped |
| `.buttonStyle(.secondary)` | Outlined. Real choices that are not *the* choice |
| `.buttonStyle(.tertiary)` | Text only. The way out: "Not now", "Later", "Skip". No haptic |
| `.card()` | Lifts content onto a surface: padding, radius, hairline border, shallow shadow |
| `AsyncButton` | A `Button` whose action is `async`; disables itself and shows a spinner after 150ms |
| `.haptic(_:trigger:)` | Plays one of five named haptics when a value changes |
| `StatusMessage` | Icon, title, message, actions: every empty, error, locked or unavailable state |
| `FlowStep` | One step of a multi-step flow: back, progress, title, hero, content, pinned actions |
| `ChoiceList` / `ChoiceRow` | Single- or multi-select bordered rows |
| `Pill` | A small capsule label: "Recommended", "Free trial" |
| `.requestReview(when:onRequested:)` | Asks StoreKit for a rating when a binding turns true |

All three button styles carry press feedback that respects Reduce Motion, and dim when
disabled.

### StatusMessage

```swift
StatusMessage(
    systemImage: "exclamationmark.triangle",
    title: Text("Couldn't load"),
    message: Text(verbatim: error.message),
    isError: true,
) {
    AsyncButton("Try again", action: retry).buttonStyle(.primary)
}
```

Use it for any state that is not the content. One view for all of them, because states that
differ only in what they say drift into slightly different screens when each gets its own
layout. `title` and `message` are `Text` so fixed copy localizes and a runtime error message
stays verbatim. The icon is `accent`, or `danger` with `isError`. It centres itself and caps
at `readableWidth`; put `.card()` on it inside a scrolling screen, or a full-screen frame
around it. Title and message read as one heading to VoiceOver; the actions stay separate
elements. Wrap several actions in a `VStack(spacing: theme.spacing.sm)`. Not the system
`ContentUnavailableView`, which ignores `theme.font`.

### FlowStep

```swift
FlowStep(progress: 0.4, title: "How often?", subtitle: "We'll tailor your plan.", onBack: back) {
    ChoiceList(options, selection: $answer) { ChoiceRow($0.title, systemImage: $0.symbol) }
} actions: {
    Button("Continue", action: next).buttonStyle(.primary).disabled(answer == nil)
}
```

Use it for every screen of onboarding, a survey or a setup flow. A `hero:` closure before
`content:` adds an illustration above the title; a permission primer is a `FlowStep` with a
hero, a `.primary` ("Turn on reminders") and a `.tertiary` ("Not now"), not a separate
component. The actions are pinned to the bottom so the button that moves the flow on is in
reach at every text size: in a `safeAreaBar` on iOS 26 and later, which gives the scrolling
content the system edge effect, and in a `safeAreaInset` on the background colour before
that. `progress` is 0...1, or `nil` for no bar; `onBack` is `nil` for no back button
(identifier `flowBackButton`). Keep the primary disabled until the step has an answer.

### ChoiceList and ChoiceRow

```swift
// Binding<Goal?>: one answer.
ChoiceList(goals, selection: $goal) { goal in
    ChoiceRow(goal.title, subtitle: goal.detail, systemImage: goal.symbol, badge: goal.isPopular ? "Popular" : nil)
}

// Binding<Set<Topic>>: several.
ChoiceList(topics, selection: $topics) { ChoiceRow($0.title) }
```

Use them wherever the user picks from a short, known set. The list owns the border, the
selected fill (`accentMuted` with an `accent` border), a radio or checkbox glyph so the state
does not rest on colour, the `.isSelected` trait and the `.selection` haptic, which plays when
the selected set changes and not on a tap that changes nothing. Single choice never clears
by tapping. Options must be unique. Each row's button answers to `choiceRow.<id>` when the
option is `Identifiable`, and to `choiceRow.0`, `choiceRow.1`… in order otherwise; put UI
test identifiers there rather than inside the row content.
`ChoiceRow` is the usual row content; any other view works as a row.

### Pill

`Pill("Recommended")`: `caption` in `accent` on `accentMuted`. Information, not a control.

### Liquid Glass

Standard controls take on Liquid Glass on iOS 26 and later by themselves. Building with the
iOS 27 SDK, the system ignores `UIDesignRequiresCompatibility`
([Apple](https://developer.apple.com/documentation/bundleresources/information-property-list/uidesignrequirescompatibility)),
so there is no opting out of it.

Glass is the functional layer for controls and navigation and does not belong in the
content layer, so cards, choice rows and the primary button stay solid theme fills. A custom
`glassEffect` goes only on a control floating over content, behind
`if #available(iOS 26, *)` with a surface-fill fallback for iOS 18.

### `.requestReview(when:onRequested:)`

```swift
.requestReview(when: $viewModel.isReviewDue) { viewModel.reviewRequested() }
```

The view model decides when, with `ReviewPrompter`; the modifier asks StoreKit when the
binding turns true, sets it back, and calls `onRequested`, where the ask is recorded whether
or not a prompt appeared. Set the binding at a value moment, never from a button tap: StoreKit
may show nothing, and a button that sometimes does nothing reads as broken.

## Haptics

Five words, each tied to a meaning: `.tap`, `.selection`, `.success`, `.warning`,
`.error`. A screen says what happened; `Haptic` decides how it feels.

```swift
.haptic(.success, trigger: viewModel.state.isEntitled)
.haptic(.error, trigger: viewModel.state) { _, new in
    if case .failed = new { true } else { false }
}
```

**A haptic marks a state change or a decision.** A goal reached, a purchase completed,
a destructive confirm, a picker moving under the finger. Not a tap on a navigation
link, not a scroll, not a card appearing. The primary button plays `.tap` on press
because the one filled button on a screen is a decision; nothing else plays one by
default. Fire on every tap and haptics become noise the user learns to ignore.

Built on `sensoryFeedback`, so it follows the system haptics setting and does nothing
on hardware without a Taptic Engine.

## Rules

**Never hardcode a value a token covers.** `.padding(16)` and `.padding(theme.spacing.md)`
render identically today; only one of them follows when the theme changes.

**Add a token when a second view needs the same decision.** A token used once is a
hardcoded value with extra steps.

**Build fonts from text styles, never `.system(size:)`.** A fixed point size does not scale
with Dynamic Type, which is the usual way a design system quietly breaks accessibility.

**Animate through `theme.motion`.** Every animation that moves something goes through
`theme.motion.resolve`, so Reduce Motion is honoured everywhere; a literal `.spring` or
`.easeInOut` is a defect for the same reason a literal padding is.

**Check the contrast of every pair you add.** `onAccent` against `accent`, `textSecondary`
against `surface`. Aim for 4.5:1 on body text.

## Why `static let`

SwiftUI compares environment values to decide what to re-render, and two separately
constructed adaptive `Color`s never compare equal. A theme built inline in a body —
`.environment(\.theme, Theme(…))` — is a new value on every evaluation, so every view that
reads the theme invalidates on every pass. Bind a stored `static let` instead.

The same applies to the environment default: `@Entry var theme: Theme = .standard` re-runs
that expression on each fallback read, which is cheap and stable only because `.standard`
is a stored constant.

## Where the pieces live

```text
Scaffold/Shared/UI/
├── DesignSystem/
│   ├── Theme.swift            the tokens, the default theme, the environment key
│   ├── ButtonStyles.swift     .primary / .secondary / .tertiary and their press feedback
│   ├── Card.swift             .card()
│   └── Haptics.swift          Haptic and .haptic(_:trigger:)
└── Components/
    ├── AsyncButton.swift
    ├── ChoiceList.swift
    ├── ChoiceRow.swift
    ├── FlowStep.swift
    ├── Pill.swift
    ├── ReviewRequest.swift    .requestReview(when:onRequested:)
    └── StatusMessage.swift
```

`Features/Home/Presentation/HomeView.swift` is the reference for using them: a thin parent
that composes sections, each section its own `View` with narrow inputs, every value read off
the theme.
