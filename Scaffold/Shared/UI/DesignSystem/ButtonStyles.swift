//
//  ButtonStyles.swift
//  Scaffold
//

import SwiftUI

/// The filled button. One per screen at most — it is the thing you want tapped.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration)
    }
}

/// The outlined button. Everything that is a real choice but not *the* choice.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SecondaryButtonBody(configuration: configuration)
    }
}

/// The text-only button: "Not now", "Later", "Skip". A way out that does not compete with
/// the primary. No haptic, because declining is not a decision worth marking.
struct TertiaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TertiaryButtonBody(configuration: configuration)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: Self {
        PrimaryButtonStyle()
    }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: Self {
        SecondaryButtonStyle()
    }
}

extension ButtonStyle where Self == TertiaryButtonStyle {
    static var tertiary: Self {
        TertiaryButtonStyle()
    }
}

// MARK: - Bodies

/// `ButtonStyle` is not a `View`, so it cannot read `@Environment` itself. The body has to
/// be a real view type for the theme — and for `isEnabled` and the motion setting — to
/// reach it.
private struct PrimaryButtonBody: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let configuration: ButtonStyle.Configuration

    var body: some View {
        configuration.label
            .font(theme.font.label)
            .foregroundStyle(theme.color.onAccent)
            // A spinner inside the label follows `tint`, not `foregroundStyle`, and would
            // otherwise render in the accent colour on top of the accent colour.
            .tint(theme.color.onAccent)
            .padding(.vertical, theme.spacing.md)
            .frame(maxWidth: .infinity)
            .background(theme.color.accent, in: .rect(cornerRadius: theme.radius.md))
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
            // The one filled button on a screen is a decision, so it gets the one haptic
            // a button plays by default. Fires on the press, not the release, which is
            // when a physical button clicks. See `Haptic` for the rule.
            .haptic(.tap, trigger: configuration.isPressed) { _, isPressed in isPressed && isEnabled }
    }
}

private struct SecondaryButtonBody: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let configuration: ButtonStyle.Configuration

    var body: some View {
        configuration.label
            .font(theme.font.label)
            .foregroundStyle(theme.color.textPrimary)
            .padding(.vertical, theme.spacing.md)
            .frame(maxWidth: .infinity)
            .background(theme.color.surface, in: .rect(cornerRadius: theme.radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: theme.radius.md)
                    .stroke(theme.color.border, lineWidth: 1)
            }
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

private struct TertiaryButtonBody: View {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let configuration: ButtonStyle.Configuration

    var body: some View {
        configuration.label
            .font(theme.font.label)
            .foregroundStyle(theme.color.textSecondary)
            .tint(theme.color.textSecondary)
            .padding(.vertical, theme.spacing.md)
            .frame(maxWidth: .infinity)
            // Without a fill, only the glyphs would take a touch; the whole row is the target.
            .contentShape(.rect)
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

// MARK: - Press feedback

extension View {
    /// The press and disabled treatment every button style here shares. Internal so a
    /// component that draws its own surface, such as a choice row, presses the same way.
    func pressFeedback(isPressed: Bool, isEnabled: Bool) -> some View {
        modifier(PressFeedback(isPressed: isPressed, isEnabled: isEnabled))
    }
}

/// The shrink-on-touch every native control has.
///
/// Scale rather than a colour change because it survives any tint the theme is given, and
/// because it reads as the button moving under the finger rather than as a state change.
private struct PressFeedback: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isPressed: Bool
    let isEnabled: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed ? theme.motion.pressedScale : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(theme.motion.resolve(theme.motion.press, reduceMotion: reduceMotion), value: isPressed)
            // A fade is not movement, so dimming animates under Reduce Motion too.
            .animation(theme.motion.press, value: isEnabled)
    }
}

// MARK: - Previews

#Preview("Buttons") {
    ButtonStylesPreview()
}

#Preview("Buttons — dark") {
    ButtonStylesPreview()
        .preferredColorScheme(.dark)
}

#Preview("Buttons — large type") {
    ButtonStylesPreview()
        .dynamicTypeSize(.accessibility3)
}

private struct ButtonStylesPreview: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: theme.spacing.md) {
            Button("Continue") {}
                .buttonStyle(.primary)

            Button("Restore purchases") {}
                .buttonStyle(.secondary)

            Button("Not now") {}
                .buttonStyle(.tertiary)

            Button("Continue") {}
                .buttonStyle(.primary)
                .disabled(true)
        }
        .padding(theme.spacing.xl)
        .frame(maxHeight: .infinity)
        .background(theme.color.background)
    }
}
