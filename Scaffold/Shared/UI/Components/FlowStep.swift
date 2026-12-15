//
//  FlowStep.swift
//  Scaffold
//

import SwiftUI

/// The chrome of one step in a multi-step flow: a back button and a progress bar at the
/// top, a title and subtitle, an optional hero, scrolling content, and actions pinned to the
/// bottom.
///
/// ```swift
/// FlowStep(progress: 0.4, title: Text("How often?"), subtitle: Text("We'll tailor your plan."), onBack: back) {
///     ChoiceList(options, selection: $answer) { ChoiceRow(Text($0.title)) }
/// } actions: {
///     Button("Continue", action: next).buttonStyle(.primary).disabled(answer == nil)
/// }
/// ```
///
/// A permission primer is the same step with a hero, a `.primary` and a `.tertiary`
/// ("Not now"); it is a usage of this view, not another component.
///
/// The actions are pinned rather than scrolled so the button that moves the flow on is
/// always in reach, at any text size. On iOS 26 and later they sit in a `safeAreaBar`,
/// which gives the content the system scroll-edge effect beneath them; before that, a
/// `safeAreaInset` on the background colour. Content is capped at
/// `theme.layout.readableWidth` because iPhone apps are resizable from iOS 27.
struct FlowStep<Hero: View, Content: View, Actions: View>: View {
    @Environment(\.theme) private var theme

    private let progress: Double?
    private let title: Text
    private let subtitle: Text?
    private let onBack: (() -> Void)?
    /// `nil` rather than `EmptyView` when there is no hero, so the stack adds no spacing for
    /// a slot with nothing in it.
    private let hero: Hero?
    private let content: Content
    private let actions: Actions

    init(
        progress: Double?,
        title: Text,
        subtitle: Text? = nil,
        onBack: (() -> Void)? = nil,
        @ViewBuilder hero: () -> Hero,
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions,
    ) {
        self.init(
            progress: progress,
            title: title,
            subtitle: subtitle,
            onBack: onBack,
            hero: hero(),
            content: content(),
            actions: actions(),
        )
    }

    private init(
        progress: Double?,
        title: Text,
        subtitle: Text?,
        onBack: (() -> Void)?,
        hero: Hero?,
        content: Content,
        actions: Actions,
    ) {
        self.progress = progress
        self.title = title
        self.subtitle = subtitle
        self.onBack = onBack
        self.hero = hero
        self.content = content
        self.actions = actions
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: theme.spacing.lg) {
                if let hero {
                    hero
                        .frame(maxWidth: .infinity)
                }

                FlowStepHeader(title: title, subtitle: subtitle)

                content
            }
            .frame(maxWidth: theme.layout.readableWidth, alignment: .leading)
            .padding(.horizontal, theme.spacing.xl)
            .padding(.vertical, theme.spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(theme.color.background)
        .modifier(
            PinnedBar(edge: .top) {
                FlowStepTopBar(progress: progress, onBack: onBack)
            },
        )
        .modifier(
            PinnedBar(edge: .bottom) {
                VStack(spacing: theme.spacing.sm) {
                    actions
                }
                .frame(maxWidth: theme.layout.readableWidth)
                .padding(.horizontal, theme.spacing.xl)
                .padding(.vertical, theme.spacing.md)
                .frame(maxWidth: .infinity)
            },
        )
    }
}

extension FlowStep where Hero == EmptyView {
    init(
        progress: Double?,
        title: Text,
        subtitle: Text? = nil,
        onBack: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder actions: () -> Actions,
    ) {
        self.init(
            progress: progress,
            title: title,
            subtitle: subtitle,
            onBack: onBack,
            hero: nil,
            content: content(),
            actions: actions(),
        )
    }
}

// MARK: - Sections

private struct FlowStepHeader: View {
    @Environment(\.theme) private var theme

    let title: Text
    let subtitle: Text?

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            title
                .font(theme.font.screenTitle)
                .foregroundStyle(theme.color.textPrimary)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                subtitle
                    .font(theme.font.body)
                    .foregroundStyle(theme.color.textSecondary)
            }
        }
    }
}

/// Back and progress. Absent entirely when the step has neither, rather than an empty strip.
private struct FlowStepTopBar: View {
    @Environment(\.theme) private var theme

    let progress: Double?
    let onBack: (() -> Void)?

    var body: some View {
        if progress != nil || onBack != nil {
            HStack(spacing: theme.spacing.md) {
                if let onBack {
                    FlowBackButton(action: onBack)
                }

                if let progress {
                    FlowProgressBar(fraction: progress)
                }
            }
            .frame(
                maxWidth: theme.layout.readableWidth,
                minHeight: theme.layout.minimumHitTarget,
                alignment: .leading,
            )
            // The back button's hit area is wider than its glyph, so it sits closer to the
            // edge than the content does and the chevron lines up with the title.
            .padding(.leading, onBack == nil ? theme.spacing.xl : theme.spacing.md)
            .padding(.trailing, theme.spacing.xl)
            .padding(.vertical, theme.spacing.xs)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct FlowBackButton: View {
    @Environment(\.theme) private var theme

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.backward")
                .font(theme.font.sectionTitle)
                .foregroundStyle(theme.color.textPrimary)
                .frame(width: theme.layout.minimumHitTarget, height: theme.layout.minimumHitTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back")
        .accessibilityIdentifier("flowBackButton")
    }
}

/// A themed bar rather than `ProgressView(value:)`, whose linear style fixes the track colour
/// and on iOS 26 changes shape. One element to VoiceOver, read as a percentage.
private struct FlowProgressBar: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let fraction: Double

    private var clamped: Double {
        min(max(fraction, 0), 1)
    }

    var body: some View {
        Capsule()
            .fill(theme.color.accentMuted)
            .overlay(alignment: .leading) {
                // Sized from the track, which the overlay already matches; nothing outside
                // reads this geometry.
                GeometryReader { proxy in
                    Capsule()
                        .fill(theme.color.accent)
                        .frame(width: proxy.size.width * clamped)
                }
            }
            .frame(height: theme.spacing.sm)
            .animation(theme.motion.resolve(theme.motion.standard, reduceMotion: reduceMotion), value: clamped)
            .accessibilityElement()
            .accessibilityLabel("Progress")
            .accessibilityValue(Text(clamped, format: .percent.precision(.fractionLength(0))))
    }
}

/// Pins a bar to one edge of a scroll view. iOS 26's `safeAreaBar` reserves the space and
/// gives the scroll content the system edge effect, so it needs no fill; the iOS 18
/// `safeAreaInset` has no edge effect, so the bar carries the background colour or content
/// would show through it.
private struct PinnedBar<Bar: View>: ViewModifier {
    @Environment(\.theme) private var theme

    let edge: VerticalEdge
    @ViewBuilder let bar: Bar

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.safeAreaBar(edge: edge) {
                bar
            }
        } else {
            content.safeAreaInset(edge: edge) {
                bar.background(theme.color.background)
            }
        }
    }
}

// MARK: - Previews

// Preview copy is `Text(verbatim:)` so it stays out of the string catalog.

#Preview("Question") {
    FlowStepQuestionPreview()
}

#Preview("Question — dark") {
    FlowStepQuestionPreview()
        .preferredColorScheme(.dark)
}

#Preview("Question — large type") {
    FlowStepQuestionPreview()
        .dynamicTypeSize(.accessibility3)
}

#Preview("Primer with hero") {
    FlowStepPrimerPreview()
}

private struct FlowStepQuestionPreview: View {
    @State private var selection: String?

    private let title = "How often do you want a reminder?"
    private let subtitle = "You can change this later."
    private let options = ["Daily", "Weekly", "Monthly"]

    var body: some View {
        FlowStep(
            progress: 0.4,
            title: Text(verbatim: title),
            subtitle: Text(verbatim: subtitle),
            onBack: back,
            content: {
                ChoiceList(options, selection: $selection) { option in
                    ChoiceRow(Text(verbatim: option), systemImage: "calendar")
                }
            },
            actions: {
                Button {} label: {
                    Text(verbatim: "Continue")
                }
                .buttonStyle(.primary)
                .disabled(selection == nil)
            },
        )
    }

    private func back() {}
}

private struct FlowStepPrimerPreview: View {
    @Environment(\.theme) private var theme

    private let title = "Stay on track"
    private let subtitle = "A nudge at the time you choose. Nothing else."

    var body: some View {
        FlowStep(
            progress: 0.8,
            title: Text(verbatim: title),
            subtitle: Text(verbatim: subtitle),
            hero: {
                Image(systemName: "bell.badge")
                    .font(theme.font.screenTitle)
                    .foregroundStyle(theme.color.accent)
                    .padding(theme.spacing.xl)
                    .background(theme.color.accentMuted, in: .circle)
            },
            content: { EmptyView() },
            actions: {
                Button {} label: {
                    Text(verbatim: "Turn on reminders")
                }
                .buttonStyle(.primary)

                Button {} label: {
                    Text(verbatim: "Not now")
                }
                .buttonStyle(.tertiary)
            },
        )
    }
}
