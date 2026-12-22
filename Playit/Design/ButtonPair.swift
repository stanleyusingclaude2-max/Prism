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
            EqualRows(spacing: 12) { buttons(false) }
        }
    }
}

/// One above the other, each as high as the highest: the share symbol stands
/// higher than the folder, and made its button 13 points higher at the largest
/// text size.
private struct EqualRows: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let height = sizes.map(\.height).max() ?? 0
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                      height: height * CGFloat(sizes.count) + spacing * CGFloat(max(0, sizes.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let height = (bounds.height + spacing) / CGFloat(subviews.count) - spacing
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.midX, y: bounds.minY + (height + spacing) * CGFloat(index)),
                          anchor: .top, proposal: ProposedViewSize(width: bounds.width, height: height))
        }
    }
}

extension View {
    func singleLineTitle(_ singleLine: Bool) -> some View {
        multilineTextAlignment(.center).fixedSize(horizontal: singleLine, vertical: false)
    }
}
