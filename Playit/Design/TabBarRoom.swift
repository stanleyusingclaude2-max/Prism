import SwiftUI
import UIKit

extension View {
    /// Takes the tab bar away while a page has a bar of its own at the bottom.
    /// For the outermost view of a tab.
    ///
    /// The two stood one above the other while files were being selected: 117
    /// points, most of them for tabs nobody changes in the middle of that. Only
    /// where the tabs are at the bottom. An iPad has them at the top from iPadOS
    /// 18 on, an iPhone Duo at one side where it is wider than high, and there
    /// the page would move for nothing.
    func tabBarMakesRoom(_ isNeeded: Bool) -> some View { modifier(TabBarRoom(isNeeded: isNeeded)) }
}

private struct TabBarRoom: ViewModifier {
    let isNeeded: Bool
    @State private var tabsAreBelow = false

    private var hidesTabs: Bool { isNeeded && tabsAreBelow }

    func body(content: Content) -> some View {
        content
            .toolbar(hidesTabs ? .hidden : .automatic, for: .tabBar)
            .background {
                // Once they are gone they cannot say where they were.
                TabBarProbe { below in if !hidesTabs { tabsAreBelow = below } }
                    .accessibilityHidden(true)
            }
    }
}

/// Finds out whether something keeps the tab's content away from the bottom of
/// the window. SwiftUI has no value for the place of the tabs.
private struct TabBarProbe: UIViewRepresentable {
    let onChange: (_ tabsAreBelow: Bool) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) { view.onChange = onChange }

    final class ProbeView: UIView {
        var onChange: (Bool) -> Void = { _ in }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            setNeedsLayout()
        }

        // As large as the tab's safe area, so it is laid out again when a bar
        // comes or goes and when the device turns or unfolds.
        override func layoutSubviews() {
            super.layoutSubviews()
            DispatchQueue.main.async { [weak self] in self?.read() }
        }

        private func read() {
            let responders = sequence(first: self as UIResponder, next: { $0.next })
            guard let window, let page = responders.first(where: { $0 is UIViewController }) as? UIViewController
            else { return }
            onChange(page.view.safeAreaInsets.bottom > window.safeAreaInsets.bottom + 20)
        }
    }
}
