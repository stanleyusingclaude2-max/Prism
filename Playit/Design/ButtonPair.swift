import SwiftUI

/// Two buttons side by side while both titles fit on one line, one above the
/// other otherwise. In longer languages, and at larger text sizes, a title
/// broke in two and its button stood taller than the one beside it.
///
/// The closure is told whether the titles have to keep to one line; it passes
/// that on with `singleLineTitle`.
struct ButtonPair<Buttons: View>: View {
    private let spacing: CGFloat
    private let buttons: (Bool) -> Buttons

    init(spacing: CGFloat = 12, @ViewBuilder buttons: @escaping (Bool) -> Buttons) {
        self.spacing = spacing
        self.buttons = buttons
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            // ViewThatFits checks the two buttons' widths together, while the
            // row halves its width between them: a title that only just fitted
            // broke in its half. Kept to one line, it takes room from the other.
            HStack(spacing: spacing) { buttons(true) }
                // Both buttons take the height of the taller one.
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 12) { buttons(false) }
        }
    }
}

extension View {
    func singleLineTitle(_ singleLine: Bool) -> some View {
        multilineTextAlignment(.center).fixedSize(horizontal: singleLine, vertical: false)
    }
}
