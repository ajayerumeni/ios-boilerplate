//
//  ChoiceList.swift
//  Scaffold
//

import SwiftUI

/// A list of options the user picks from: one, with a `Binding<Option?>`, or several, with a
/// `Binding<Set<Option>>`. Each option is a bordered row; a selected row takes the accent
/// border and the `accentMuted` fill, and a radio or checkbox glyph so the state does not
/// rest on colour alone.
///
/// ```swift
/// ChoiceList(goals, selection: $goal) { goal in
///     ChoiceRow(goal.title, systemImage: goal.symbol)
/// }
/// ```
///
/// Options must be unique: each one is its row's identity. For UI tests a row answers to
/// `choiceRow.<id>` when the option is `Identifiable`, and to `choiceRow.<index>`, counted
/// from 0, otherwise.
struct ChoiceList<Option: Hashable, Row: View>: View {
    @Environment(\.theme) private var theme

    private let options: [Option]
    private let selection: Selection
    private let row: (Option) -> Row

    init(_ options: [Option], selection: Binding<Option?>, @ViewBuilder row: @escaping (Option) -> Row) {
        self.options = options
        self.selection = .single(selection)
        self.row = row
    }

    init(_ options: [Option], selection: Binding<Set<Option>>, @ViewBuilder row: @escaping (Option) -> Row) {
        self.options = options
        self.selection = .multiple(selection)
        self.row = row
    }

    var body: some View {
        VStack(spacing: theme.spacing.sm) {
            ForEach(Array(options.enumerated()), id: \.element) { index, option in
                ChoiceListItem(
                    isSelected: selection.contains(option),
                    allowsMultiple: selection.allowsMultiple,
                    action: { selection.choose(option) },
                    label: row(option),
                )
                .accessibilityIdentifier(Self.accessibilityIdentifier(for: option, at: index))
            }
        }
        // On the selected set rather than on a tap, so tapping the row that is already the
        // single choice changes nothing and plays nothing.
        .haptic(.selection, trigger: selection.selected(in: options))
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

    private enum Selection {
        case single(Binding<Option?>)
        case multiple(Binding<Set<Option>>)

        var allowsMultiple: Bool {
            if case .multiple = self {
                true
            } else {
                false
            }
        }

        func contains(_ option: Option) -> Bool {
            switch self {
            case let .single(binding): binding.wrappedValue == option
            case let .multiple(binding): binding.wrappedValue.contains(option)
            }
        }

        func selected(in options: [Option]) -> Set<Option> {
            Set(options.filter { contains($0) })
        }

        /// Single choice selects and never clears, as a radio group does: "none" is not an
        /// answer a user can give by tapping. Multiple choice toggles.
        func choose(_ option: Option) {
            switch self {
            case let .single(binding):
                binding.wrappedValue = option
            case let .multiple(binding):
                if binding.wrappedValue.contains(option) {
                    binding.wrappedValue.remove(option)
                } else {
                    binding.wrappedValue.insert(option)
                }
            }
        }
    }
}

/// One bordered, tappable row. The caller's row view is the label; the border, fill,
/// selection glyph and traits are this view's.
private struct ChoiceListItem<RowContent: View>: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isSelected: Bool
    let allowsMultiple: Bool
    let action: () -> Void
    let label: RowContent

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.md) {
                label
                    .frame(maxWidth: .infinity, alignment: .leading)

                ChoiceIndicator(isSelected: isSelected, allowsMultiple: allowsMultiple)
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
    let allowsMultiple: Bool

    var body: some View {
        Image(systemName: symbol)
            .font(theme.font.sectionTitle)
            .foregroundStyle(isSelected ? theme.color.accent : theme.color.border)
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch (allowsMultiple, isSelected) {
        case (false, false): "circle"
        case (false, true): "checkmark.circle.fill"
        case (true, false): "square"
        case (true, true): "checkmark.square.fill"
        }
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

// Preview copy goes through `String` so it stays out of the string catalog.

#Preview("Single choice") {
    @Previewable @State var selection: String? = "Daily"

    ChoiceListPreview {
        ChoiceList(["Daily", "Weekly", "Monthly"], selection: $selection) { option in
            ChoiceRow(LocalizedStringKey(option), systemImage: "calendar")
        }
    }
}

#Preview("Multiple choice — dark") {
    @Previewable @State var selection = Set(["Sleep"])
    let subtitle = "A line of supporting copy."

    ChoiceListPreview {
        ChoiceList(["Sleep", "Focus", "Fitness"], selection: $selection) { option in
            ChoiceRow(LocalizedStringKey(option), subtitle: LocalizedStringKey(subtitle))
        }
    }
    .preferredColorScheme(.dark)
}

#Preview("Single choice — large type") {
    @Previewable @State var selection: String?
    let badge = "Popular"

    ChoiceListPreview {
        ChoiceList(["Friend", "App Store", "Instagram"], selection: $selection) { option in
            ChoiceRow(
                LocalizedStringKey(option),
                systemImage: "person.2",
                badge: option == "Friend" ? LocalizedStringKey(badge) : nil,
            )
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
