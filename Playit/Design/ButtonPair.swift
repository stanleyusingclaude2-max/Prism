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

/// One above the other, and as high as the highest where they can grow: the
/// share symbol stands higher than the folder, and made its button 13 points
/// higher at the largest text size. Titles without a surface keep their own
/// height, as in a VStack.
private struct EqualRows: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let heights = rowHeights(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0,
                      height: heights.reduce(0, +) + spacing * CGFloat(max(0, heights.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, height) in zip(subviews, rowHeights(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                          proposal: ProposedViewSize(width: bounds.width, height: height))
            y += height + spacing
        }
    }

    private func rowHeights(width: CGFloat?, subviews: Subviews) -> [CGFloat] {
        let highest = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        return subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: highest)).height }
    }
}

extension View {
    func singleLineTitle(_ singleLine: Bool) -> some View {
        multilineTextAlignment(.center).fixedSize(horizontal: singleLine, vertical: false)
    }
}
