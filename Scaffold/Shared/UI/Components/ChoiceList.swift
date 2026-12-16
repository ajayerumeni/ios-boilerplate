//
//  ChoiceList.swift
//  Scaffold
//

import SwiftUI

/// A list of options the user picks one from. Each option is a bordered row; the selected
/// row takes the accent border and the `accentMuted` fill, and a radio glyph so the state
/// does not rest on colour alone.
///
/// ```swift
/// ChoiceList(goals, selection: $goal) { goal in
///     ChoiceRow(Text(goal.title), systemImage: goal.symbol)
/// }
/// ```
///
/// Selecting never clears, as in a radio group: "none" is not an answer a user can give by
/// tapping.
///
/// Options must be unique: each one is its row's identity. For UI tests a row answers to
/// `choiceRow.<id>` when the option is `Identifiable`, and to `choiceRow.<index>`, counted
/// from 0, otherwise.
struct ChoiceList<Option: Hashable, Row: View>: View {
    @Environment(\.theme) private var theme

    private let options: [Option]
    @Binding private var selection: Option?
    private let row: (Option) -> Row

    init(_ options: [Option], selection: Binding<Option?>, @ViewBuilder row: @escaping (Option) -> Row) {
        self.options = options
        _selection = selection
        self.row = row
    }

    var body: some View {
        VStack(spacing: theme.spacing.sm) {
            ForEach(Array(options.enumerated()), id: \.element) { index, option in
                ChoiceListItem(
                    isSelected: selection == option,
                    action: { selection = option },
                    label: row(option),
                )
                .accessibilityIdentifier(Self.accessibilityIdentifier(for: option, at: index))
            }
        }
        // On the selection rather than on a tap, so tapping the row that is already chosen
        // changes nothing and plays nothing.
        .haptic(.selection, trigger: selection)
    }

    /// On the row's button, which is the element a UI test taps: the button merges its label
    /// into one element, so an identifier set inside the row content is not one to rely on.
    /// An `Identifiable` option names its row by `id`, which survives reordering; anything
    /// else by position.
    private static func accessibilityIdentifier(for option: Option, at index: Int) -> String {
        if let identifiable = option as? any Identifiable {
            "choiceRow.\(identifiable.id)"
        } else {
            "choiceRow.\(index)"
        }
    }
}

/// One bordered, tappable row. The caller's row view is the label; the border, fill,
/// selection glyph and traits are this view's.
private struct ChoiceListItem<RowContent: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let action: () -> Void
    let label: RowContent

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.md) {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)

                ChoiceIndicator(isSelected: isSelected)
            }
            .padding(theme.spacing.md)
            .background(
                isSelected ? theme.color.accentMuted : theme.color.surface,
                in: .rect(cornerRadius: theme.radius.md),
            )
            .overlay {
                RoundedRectangle(cornerRadius: theme.radius.md)
                    .stroke(isSelected ? theme.color.accent : theme.color.border, lineWidth: 1)
            }
            .contentShape(.rect(cornerRadius: theme.radius.md))
        }
        .buttonStyle(ChoiceRowButtonStyle())
        .animation(theme.motion.resolve(theme.motion.standard, reduceMotion: reduceMotion), value: isSelected)
        // VoiceOver says "selected" from this trait; the glyph is hidden from it.
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ChoiceIndicator: View {
    @Environment(\.theme) private var theme

    let isSelected: Bool

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(theme.font.sectionTitle)
            .foregroundStyle(isSelected ? theme.color.accent : theme.color.border)
            .accessibilityHidden(true)
    }
}

/// Press feedback without the styling a `.primary` or `.secondary` would add: the row draws
/// its own surface.
private struct ChoiceRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ChoiceRowButtonBody(configuration: configuration)
    }
}

private struct ChoiceRowButtonBody: View {
    @Environment(\.isEnabled) private var isEnabled

    let configuration: ButtonStyle.Configuration

    var body: some View {
        configuration.label
            .pressFeedback(isPressed: configuration.isPressed, isEnabled: isEnabled)
    }
}

// MARK: - Previews

// Preview copy is `Text(verbatim:)` so it stays out of the string catalog.

#Preview("Choice list") {
    @Previewable @State var selection: String? = "Daily"

    ChoiceListPreview {
        ChoiceList(["Daily", "Weekly", "Monthly"], selection: $selection) { option in
            ChoiceRow(Text(verbatim: option), systemImage: "calendar")
        }
    }
}

#Preview("Choice list — dark") {
    @Previewable @State var selection: String? = "Sleep"

    ChoiceListPreview {
        ChoiceList(["Sleep", "Focus", "Fitness"], selection: $selection) { option in
            ChoiceRow(Text(verbatim: option))
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Choice list — large type") {
    @Previewable @State var selection: String?

    ChoiceListPreview {
        ChoiceList(["Friend", "App Store", "Instagram"], selection: $selection) { option in
            ChoiceRow(Text(verbatim: option), systemImage: "person.2")
        }
    }
    .dynamicTypeSize(.accessibility3)
}

private struct ChoiceListPreview<Content: View>: View {
    @Environment(\.theme) private var theme

    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            content()
                .padding(theme.spacing.xl)
        }
        .background(theme.color.background)
    }
}
