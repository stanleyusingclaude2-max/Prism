import SwiftUI
import UIKit

/// The label of a list row: a neutral icon in a column of its own and a white
/// title, so the titles of a list line up and its separators start under them.
/// The column grows with the text size: at a fixed 28 points the larger
/// symbols of the accessibility sizes ran into the titles.
struct ListRowLabel: View {
    private let title: LocalizedStringKey
    private let systemImage: String

    init(_ title: LocalizedStringKey, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 12) {
            ListRowIcon(systemImage: systemImage)
            ListRowTitle(title)
        }
    }
}

/// A row with a value after its title, such as the version number.
/// LabeledContent keeps the value on the title's line while both fit and
/// otherwise puts it under the title; with the icon inside its label it went
/// under the icon instead. With a ViewThatFits making that choice, the
/// player's "更多" sheet stopped opening at the largest text sizes in the
/// simulator.
struct ListValueRow<Value: View>: View {
    private let title: ListRowTitle
    private let systemImage: String
    private let value: Value

    init(_ title: LocalizedStringKey, systemImage: String, @ViewBuilder value: () -> Value) {
        self.title = ListRowTitle(title)
        self.systemImage = systemImage
        self.value = value()
    }

    /// A title that is already in the interface's language.
    init(verbatim title: String, systemImage: String, @ViewBuilder value: () -> Value) {
        self.title = ListRowTitle(verbatim: title)
        self.systemImage = systemImage
        self.value = value()
    }

    var body: some View {
        HStack(spacing: 12) {
            ListRowIcon(systemImage: systemImage)
            LabeledContent {
                value
            } label: {
                title
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
    }
}

/// A row that opens a menu of choices, laid out like the other value rows.
///
/// The system's menu picker laid the row out by itself. At the largest text
/// size it broke "停在末尾" in two in a row high enough for one line, which cut
/// off the title above, and the value stayed white beside the grey ones of the
/// other rows. Here the row is a `ListValueRow`, and a clear button over it
/// opens the menu.
struct ListPickerRow<Selection: Hashable>: View {
    private let title: String
    private let systemImage: String
    private let identifier: String
    private let selection: Binding<Selection>
    private let choices: [(title: String, value: Selection)]
    @Environment(\.isEnabled) private var isEnabled
    @State private var valuePlace = ValuePlace()

    /// `title` and the titles of the choices are in the interface's language.
    init(_ title: String, systemImage: String, identifier: String, selection: Binding<Selection>,
         choices: [(title: String, value: Selection)]) {
        self.title = title
        self.systemImage = systemImage
        self.identifier = identifier
        self.selection = selection
        self.choices = choices
    }

    var body: some View {
        let chosen = choices.firstIndex { $0.value == selection.wrappedValue }
        let value = chosen.map { choices[$0].title } ?? ""
        ListValueRow(verbatim: title, systemImage: systemImage) {
            HStack(spacing: 6) {
                Text(verbatim: value)
                    .font(AppTypography.subheadline)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .background(ValuePlaceMarker(place: valuePlace))
        }
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityHidden(true)
        .overlay {
            ChoiceMenuButton(label: title, value: value, identifier: identifier,
                             titles: choices.map { $0.title }, chosen: chosen, valuePlace: valuePlace,
                             choose: { selection.wrappedValue = choices[$0].value })
                // Into the space around the row's content too: a line of text
                // is half as high as a finger needs. iOS 26 leaves 15 points
                // above and below it, earlier versions 11; a row takes no
                // touches outside itself.
                .padding(.horizontal, -ChoiceMenuButton.sideMargin)
                .padding(.vertical, -15)
        }
    }
}

/// Where the value of a row stands: at the row's end, or under the title where
/// both do not fit on one line. A menu opens beside it.
private final class ValuePlace {
    weak var view: UIView?
}

private struct ValuePlaceMarker: UIViewRepresentable {
    let place: ValuePlace

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { place.view = view }
}

/// A clear button that opens a menu of choices, with a tick at the chosen one.
/// SwiftUI's own menu cannot say where along so wide a button it opens.
private struct ChoiceMenuButton: UIViewRepresentable {
    /// How far the button reaches past the row's content at each end.
    static let sideMargin: CGFloat = 12

    /// What the choice is about and the chosen title, for VoiceOver.
    let label: String
    let value: String
    /// For UI tests.
    let identifier: String
    let titles: [String]
    let chosen: Int?
    let valuePlace: ValuePlace
    let choose: (Int) -> Void

    @MainActor final class Coordinator {
        var choose: (Int) -> Void = { _ in }
        var titles: [String] = []
        var chosen: Int?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MenuButton {
        let button = MenuButton(type: .custom)
        button.showsMenuAsPrimaryAction = true
        button.accessibilityIdentifier = identifier
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        button.isEnabled = context.environment.isEnabled
        button.accessibilityLabel = label
        button.accessibilityValue = value
        button.valuePlace = valuePlace

        let coordinator = context.coordinator
        coordinator.choose = choose
        // The 更多 sheet is drawn again every second, and a new menu would take
        // the place of the one that is open.
        guard button.menu == nil || coordinator.titles != titles || coordinator.chosen != chosen else { return }
        coordinator.titles = titles
        coordinator.chosen = chosen
        button.menu = UIMenu(options: .singleSelection, children: titles.enumerated().map { index, title in
            UIAction(title: title, state: index == chosen ? .on : .off) { [weak coordinator] _ in
                coordinator?.choose(index)
            }
        })
    }

    /// As large as the row, though a button without a title asks for little.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: MenuButton, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions()
    }

    final class MenuButton: UIButton {
        var valuePlace: ValuePlace?

        override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
            var point = super.menuAttachmentPoint(for: configuration)
            guard let value = valuePlace?.view, let window, value.window === window else { return point }
            let place = value.convert(value.bounds, to: self)
            point.x = place.midX > bounds.midX ? place.maxX : place.minX
            return point
        }
    }
}

/// The icon column of the rows above, for rows built another way that should
/// line up with them.
struct ListRowIcon: View {
    let systemImage: String
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 28
    /// The same for every icon. In the accessibility sizes a tall symbol, such
    /// as the one for sharing, made its row up to 19 points higher than the
    /// row with the padlock above it.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 20

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(Theme.muted)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

private struct ListRowTitle: View {
    private let title: Text

    init(_ title: LocalizedStringKey) {
        self.title = Text(title)
    }

    init(verbatim title: String) {
        self.title = Text(verbatim: title)
    }

    var body: some View {
        title
            .foregroundStyle(Theme.text)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}
