import SwiftUI
import UIKit

extension EnvironmentValues {
    /// The system's margins at both sides of this page, which its bar and its
    /// search field keep.
    ///
    /// They are 16 points on most iPhones and 20 on the wide ones and on iPad.
    /// There is none beside the bars that an iPhone Duo shows at one side. With
    /// 20 everywhere, the category control and the rows of the library ended 4
    /// points short of the search field above them on most iPhones, and 20
    /// points short at one side of an iPhone Duo.
    var pageMargins: EdgeInsets {
        get { self[PageMarginsKey.self] }
        set { self[PageMarginsKey.self] = newValue }
    }
}

private struct PageMarginsKey: EnvironmentKey {
    static let defaultValue = EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20)
}

extension View {
    /// Finds the margins of a page for the views in it.
    func readingPageMargins() -> some View { modifier(PageMarginsReader()) }

    /// Keeps a view between the page's margins.
    func insidePageMargins() -> some View { modifier(PageMarginsPadding()) }
}

private struct PageMarginsPadding: ViewModifier {
    @Environment(\.pageMargins) private var margins

    func body(content: Content) -> some View { content.padding(margins) }
}

@MainActor
private struct PageMarginsReader: ViewModifier {
    /// The last ones found: a page opened later slides in with its content in
    /// place.
    private static var last = PageMarginsKey.defaultValue
    @State private var margins = PageMarginsReader.last

    func body(content: Content) -> some View {
        content
            .environment(\.pageMargins, margins)
            .background {
                PageMarginsProbe { found, fillsWindow in
                    // A sheet can have other ones than the page behind it.
                    if fillsWindow { Self.last = found }
                    margins = found
                }
                .accessibilityHidden(true)
            }
    }
}

/// Asks the view controller of the page, as SwiftUI has no value for them:
/// `scenePadding` is the plain default padding on iOS.
private struct PageMarginsProbe: UIViewRepresentable {
    let onChange: (_ found: EdgeInsets, _ fillsWindow: Bool) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) { view.onChange = onChange }

    final class ProbeView: UIView {
        var onChange: (EdgeInsets, Bool) -> Void = { _, _ in }
        private var last: NSDirectionalEdgeInsets?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        // The view is as large as the page's safe area, so it is laid out again
        // when the page opens, turns or unfolds, and when a bar moves.
        override func layoutSubviews() {
            super.layoutSubviews()
            // The page itself has its margins once this pass is over.
            DispatchQueue.main.async { [weak self] in self?.read() }
        }

        private func read() {
            let responders = sequence(first: self as UIResponder, next: { $0.next })
            guard let window, let page = responders.first(where: { $0 is UIViewController }) as? UIViewController
            else { return }
            let found = page.systemMinimumLayoutMargins
            guard found != last, found.leading + found.trailing > 0 else { return }
            last = found
            onChange(EdgeInsets(top: 0, leading: found.leading, bottom: 0, trailing: found.trailing),
                     page.view.bounds.width >= window.bounds.width)
        }
    }
}
