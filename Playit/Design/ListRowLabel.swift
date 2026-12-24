import SwiftUI
import UIKit

/// The label of a list row: a neutral icon in a column of its own and a white
/// title, so the titles of a list line up and its separators start under them.
/// The column grows with the text size: at a fixed 28 points the larger
/// symbols of the accessibility sizes ran into the titles. Only a row that
/// deletes something has a tint.
struct ListRowLabel: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let tint: Color?

    init(_ title: LocalizedStringKey, systemImage: String, tint: Color? = nil) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 12) {
            ListRowIcon(systemImage: systemImage, tint: tint ?? Theme.muted)
            ListRowTitle(title, tint: tint ?? Theme.text)
        }
    }
}

/// A row with a value after its title, such as the version number: at the end
/// of the title's line while both fit there, and under the title otherwise.
struct ListValueRow<Value: View>: View {
    private let title: ListRowTitle
    private let systemImage: String?
    private let value: Value
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: LocalizedStringKey, systemImage: String? = nil, @ViewBuilder value: () -> Value) {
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
            if let systemImage { ListRowIcon(systemImage: systemImage) }
            TitleAndValue(isStacked: dynamicTypeSize.isAccessibilitySize) {
                title
                value
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Places a title and its value as LabeledContent does on iOS 26.
///
/// LabeledContent itself did not do so on iOS 18. In the 更多 sheet it kept both
/// on one line at every size, which left "停…" of "停在末尾" at the largest one,
/// and on the about page it put the address under its title in a row high enough
/// for one line. With a ViewThatFits making the choice, the 更多 sheet stopped
/// opening at the largest text sizes in the simulator.
private struct TitleAndValue: Layout {
    /// Under each other even where both would fit on one line.
    let isStacked: Bool

    /// The least space between the two on one line.
    private static let gap: CGFloat = 8
    private static let lineSpacing: CGFloat = 2
    /// The least height of the two under each other. Up to iOS 18 a row stays
    /// at its lowest height, 44 points, for content of up to 37 or so. A title
    /// and a value in D-DIN come to that and touched the row's edges, while the
    /// 43 points of the languages in the system's font got 11 more on each side.
    private static let heightOfTwoLines: CGFloat = {
        if #available(iOS 26, *) { return 0 }
        return 42
    }()

    // Both decisions follow the proposal: the bounds can differ from it by a
    // fraction of a point, and the row would then have the height of the other
    // arrangement.

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let title = subviews.first, let value = subviews.last, subviews.count == 2 else { return .zero }
        let width = proposal.width ?? widthOfOneLine(title, value)
        if fitsOnOneLine(title, value, in: proposal.width) {
            let line = Line(title, value)
            return CGSize(width: width, height: line.height)
        }
        return CGSize(width: width, height: max(Self.heightOfTwoLines, heightUnderEachOther(title, value, in: width)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let title = subviews.first, let value = subviews.last, subviews.count == 2 else { return }
        if fitsOnOneLine(title, value, in: proposal.width) {
            let line = Line(title, value)
            title.place(at: CGPoint(x: bounds.minX, y: bounds.minY + line.titleTop), proposal: .unspecified)
            value.place(at: CGPoint(x: bounds.maxX, y: bounds.minY + line.valueTop), anchor: .topTrailing,
                        proposal: .unspecified)
        } else {
            let lines = ProposedViewSize(width: bounds.width, height: nil)
            let top = bounds.minY + max(0, (bounds.height - heightUnderEachOther(title, value, in: bounds.width)) / 2)
            title.place(at: CGPoint(x: bounds.minX, y: top), proposal: lines)
            value.place(at: CGPoint(x: bounds.minX, y: top + title.sizeThatFits(lines).height + Self.lineSpacing),
                        proposal: lines)
        }
    }

    private func heightUnderEachOther(_ title: LayoutSubview, _ value: LayoutSubview, in width: CGFloat) -> CGFloat {
        let lines = ProposedViewSize(width: width, height: nil)
        return title.sizeThatFits(lines).height + Self.lineSpacing + value.sizeThatFits(lines).height
    }

    private func fitsOnOneLine(_ title: LayoutSubview, _ value: LayoutSubview, in width: CGFloat?) -> Bool {
        guard !isStacked else { return false }
        guard let width else { return true }
        return widthOfOneLine(title, value) <= width
    }

    private func widthOfOneLine(_ title: LayoutSubview, _ value: LayoutSubview) -> CGFloat {
        title.sizeThatFits(.unspecified).width + Self.gap + value.sizeThatFits(.unspecified).width
    }

    /// Both on one line, their letters standing on it together.
    private struct Line {
        let titleTop: CGFloat
        let valueTop: CGFloat
        let height: CGFloat

        init(_ title: LayoutSubview, _ value: LayoutSubview) {
            let titleSize = title.dimensions(in: .unspecified)
            let valueSize = value.dimensions(in: .unspecified)
            let baseline = max(titleSize[.firstTextBaseline], valueSize[.firstTextBaseline])
            titleTop = baseline - titleSize[.firstTextBaseline]
            valueTop = baseline - valueSize[.firstTextBaseline]
            height = max(titleTop + titleSize.height, valueTop + valueSize.height)
        }
    }
}

/// A row that opens a menu of choices, laid out like the other value rows.
///
/// The system's menu picker laid the row out by itself. At the largest text
/// size it broke "停在末尾" in two in a row high enough for one line, which cut
/// off the title above, and the value stayed white beside the grey ones of the
/// other rows. Here the row is a button like the others in its list, and a
/// clear system button behind it opens the menu.
struct ListPickerRow<Selection: Hashable>: View {
    private let title: String
    private let systemImage: String
    private let identifier: String
    private let selection: Binding<Selection>
    private let choices: [(title: String, value: Selection)]
    @Environment(\.isEnabled) private var isEnabled
    @State private var parts = ChoiceRowParts()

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
        if #available(iOS 17.4, *) {
            Button {
                parts.button?.performPrimaryAction()
            } label: {
                // The menu button never sees a touch, so that a drag which
                // begins on the row scrolls the list. On iOS 18 one that lay
                // over the row kept the drag, unless it was a quick one.
                row.background { menuButton(takesTouches: false).accessibilityHidden(true) }
            }
            .opacity(isEnabled ? 1 : 0.45)
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: value))
            .accessibilityIdentifier(identifier)
        } else {
            // Without `performPrimaryAction()` only a touch opens the menu.
            row
                .opacity(isEnabled ? 1 : 0.45)
                .accessibilityHidden(true)
                .overlay { menuButton(takesTouches: true) }
        }
    }

    private var chosen: Int? { choices.firstIndex { $0.value == selection.wrappedValue } }

    private var value: String { chosen.map { choices[$0].title } ?? "" }

    private var row: some View {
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
            .background(ChoiceValueMarker(parts: parts))
        }
    }

    private func menuButton(takesTouches: Bool) -> some View {
        ChoiceMenuButton(label: title, value: value, identifier: identifier,
                         titles: choices.map { $0.title }, chosen: chosen, parts: parts, takesTouches: takesTouches,
                         choose: { selection.wrappedValue = choices[$0].value })
            // Into the space around the row's content too: a line of text is
            // half as high as a finger needs, and the menu opens beside the
            // row, not over it. iOS 26 leaves 15 points above and below the
            // content, earlier versions 11; a row takes no touches outside
            // itself.
            .padding(.horizontal, -ChoiceMenuButton.sideMargin)
            .padding(.vertical, -15)
    }
}

/// The views of a row that its menu needs.
private final class ChoiceRowParts {
    /// Where the value stands: at the row's end, or under the title where both
    /// do not fit on one line. The menu opens beside it.
    weak var value: UIView?
    weak var button: UIButton?
}

private struct ChoiceValueMarker: UIViewRepresentable {
    let parts: ChoiceRowParts

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { parts.value = view }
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
    let parts: ChoiceRowParts
    /// Whether a touch opens the menu, rather than `performPrimaryAction()`.
    let takesTouches: Bool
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
        button.takesTouches = takesTouches
        if takesTouches { button.accessibilityIdentifier = identifier }
        return button
    }

    func updateUIView(_ button: MenuButton, context: Context) {
        button.isEnabled = context.environment.isEnabled
        button.accessibilityLabel = label
        button.accessibilityValue = value
        button.parts = parts
        parts.button = button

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
        var takesTouches = true
        var parts: ChoiceRowParts?

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            takesTouches && super.point(inside: point, with: event)
        }

        override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
            var point = super.menuAttachmentPoint(for: configuration)
            guard let value = parts?.value, let window, value.window === window else { return point }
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
    var tint = Theme.muted
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 28
    /// The same for every icon. In the accessibility sizes a tall symbol, such
    /// as the one for sharing, made its row up to 19 points higher than the
    /// row with the padlock above it.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 20

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(tint)
            .frame(width: width, height: height)
            .accessibilityHidden(true)
    }
}

/// The icon before the name of a file, a folder or a place. The accessibility
/// text sizes leave it out: at the largest, its column left the names room for
/// five letters a line, and "sample-rotated.mov" became "sampl", "e-", "rot…ov".
struct ListNameIcon: View {
    let systemImage: String
    var tint = Theme.muted
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if !dynamicTypeSize.isAccessibilitySize { ListRowIcon(systemImage: systemImage, tint: tint) }
    }
}

private struct ListRowTitle: View {
    private let title: Text
    private let tint: Color

    init(_ title: LocalizedStringKey, tint: Color = Theme.text) {
        self.title = Text(title)
        self.tint = tint
    }

    init(verbatim title: String) {
        self.title = Text(verbatim: title)
        tint = Theme.text
    }

    var body: some View {
        title
            .foregroundStyle(tint)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}
