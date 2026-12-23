import SwiftUI
import UIKit

/// Where a page's bar is, which decides where its title can stand.
enum AppBarPlace {
    /// A sheet, with a bar of its own and rows down to the end of the window.
    case sheet
    /// A full-screen cover, with a bar of its own.
    case cover
    /// The library's first page. The mark and the name "Prism" stand at the
    /// start of its bar (`prismBrandToolbar`).
    case library
    /// The first page of another tab.
    case tabRoot
    /// A page opened from the first page of a tab.
    case tabPage
}

extension View {
    /// The bar of a page: its title in the app's type, over the page's colour.
    func appBar(_ title: String, in place: AppBarPlace = .sheet, background: Color = Theme.bg) -> some View {
        modifier(AppBar(title: title, place: place, background: background))
    }
}

/// `toolbarBackground` makes SwiftUI give the bar an appearance of its own,
/// without the title font set through UIKit: titles were in the system font
/// beside buttons in D-DIN. The text drawn here replaces the title on screen.
/// The navigation title stays set, as the back button's menu shows it and the
/// tests find a page by it.
///
/// The title is a plain string: a localization key in a bar kept its old
/// language when the language changed inside the sheet.
@MainActor
private struct AppBar: ViewModifier {
    let title: String
    let place: AppBarPlace
    let background: Color
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private enum TitlePlace { case middle, start, none }

    private var titlePlace: TitlePlace {
        // From iPadOS 18 the tabs stand in the middle of the bar where the
        // window is wide enough.
        guard #available(iOS 18.0, *), place != .sheet, place != .cover,
              UIDevice.current.userInterfaceIdiom == .pad, horizontalSizeClass == .regular
        else { return .middle }
        // The chosen tab names the first page.
        guard place == .tabPage else { return .none }
        // iPadOS 26 leaves the title of a page opened from it out as well, and
        // a folder had no name on the screen. That goes beside the back button.
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return .start }
        #endif
        // iPadOS 18 gives that title a row of its own below the tabs.
        return .middle
    }

    /// The library's category control stands right under its bar and belongs to
    /// it, but systems before iOS 26 drew the bar's line along its upper edge.
    /// The page has the same colour as the bar, so only the line goes.
    private var backgroundVisibility: Visibility {
        if #available(iOS 26.0, *) { return .visible }
        return place == .library ? .hidden : .visible
    }

    func body(content: Content) -> some View {
        content
            .endsAboveWindowButtons(place == .sheet)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(background, for: .navigationBar)
            .toolbarBackground(backgroundVisibility, for: .navigationBar)
            .toolbar {
                if titlePlace == .middle {
                    ToolbarItem(placement: .principal) {
                        if place == .library {
                            // Something has to stand here, or the system draws
                            // the title in its own font.
                            Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                        } else {
                            AppBarTitle(title: title)
                        }
                    }
                }
            }
            .modifier(LeadingBarTitle(title: titlePlace == .start ? title : nil))
    }
}

/// The title at the start of the bar, which only iPadOS 26 needs.
private struct LeadingBarTitle: ViewModifier {
    let title: String?
    @State private var barWidth: CGFloat = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
                .toolbar {
                    if let title {
                        // A name rather than a control: no Liquid Glass platter behind it.
                        ToolbarItem(placement: .topBarLeading) { name(title) }
                            .sharedBackgroundVisibility(.hidden)
                    }
                }
                // The system leaves its own title out until a selection has
                // made room for it in the bar. Then the name stood there twice.
                .toolbar(removing: title == nil ? nil : .title)
        } else {
            content
        }
        #else
        content
        #endif
    }

    /// Up to the tabs in the middle of the bar: about 90 to 120 points on each
    /// side of it, and the back button takes 76 at the start.
    private func name(_ title: String) -> some View {
        BarItemWidth(limit: max(100, barWidth / 2 - 200)) { AppBarTitle(title: title) }
    }
}

/// As wide as the text in it, up to a limit.
///
/// The bar gives an item at its start no more than the least width the item can
/// do with. A text that may shrink or be cut can do with next to none: "Prism"
/// became a thin line beside the mark.
private struct BarItemWidth: Layout {
    let limit: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let whole = text.sizeThatFits(.unspecified)
        return whole.width <= limit ? whole : text.sizeThatFits(ProposedViewSize(width: limit, height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

private struct AppBarTitle: View {
    let title: String

    var body: some View {
        Text(verbatim: title)
            .font(AppTypography.headline)
            .foregroundStyle(Theme.text)
            .lineLimit(1)
            // A long title gets a little smaller before it is cut, and a file
            // name keeps its end.
            .minimumScaleFactor(0.8)
            .truncationMode(.middle)
            .accessibilityAddTraits(.isHeader)
    }
}
