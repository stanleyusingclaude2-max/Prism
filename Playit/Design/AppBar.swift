import SwiftUI
import UIKit

/// Where a page's bar is, which decides where its title can stand.
enum AppBarPlace {
    /// A sheet or a full-screen cover, with a bar of its own.
    case sheet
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

    /// From iPadOS 18 the tabs stand in the middle of the bar where the window
    /// is wide enough, and the system leaves the title out.
    private var tabsStandInTheBar: Bool {
        guard #available(iOS 18.0, *), place != .sheet else { return false }
        return UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
    }

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                if !tabsStandInTheBar {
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
            // The chosen tab names the first page. A folder opened from it
            // would have no name on the screen, so that goes beside the back
            // button.
            .modifier(LeadingBarTitle(title: tabsStandInTheBar && place == .tabPage ? title : nil))
    }
}

private struct LeadingBarTitle: ViewModifier {
    let title: String?
    @State private var barWidth: CGFloat = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        let page = content.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barWidth = $0 }
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // A name rather than a control: no Liquid Glass platter behind it.
            page.toolbar {
                if let title {
                    ToolbarItem(placement: .topBarLeading) { name(title) }
                        .sharedBackgroundVisibility(.hidden)
                }
            }
        } else {
            page.toolbar {
                if let title {
                    ToolbarItem(placement: .topBarLeading) { name(title) }
                }
            }
        }
        #else
        page.toolbar {
            if let title {
                ToolbarItem(placement: .topBarLeading) { name(title) }
            }
        }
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
