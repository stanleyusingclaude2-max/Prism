import SwiftUI
import UIKit

/// The system's segmented control in the app's colours and font.
///
/// SwiftUI's segmented picker draws its titles in the font the appearance proxy
/// names, whatever room there is: the control stayed 32 points high with
/// equally wide segments, and at the largest text sizes "所有视频" came out as
/// "所…" with its top and bottom cut off. Here the titles grow with the text
/// size only while all of them fit, and the control grows with them.
struct SegmentedPicker: UIViewRepresentable {
    /// What the choice is about, for VoiceOver.
    let label: String
    /// For UI tests. Set on the control itself, whose segments stay separate
    /// buttons for VoiceOver.
    let identifier: String
    let titles: [String]
    /// The index of the chosen title.
    @Binding var selection: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @MainActor final class Coordinator {
        var choose: (Int) -> Void = { _ in }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> FittingSegmentedControl {
        let control = FittingSegmentedControl(items: titles)
        control.accessibilityIdentifier = identifier
        // The system lays a fill of its own over the background colour. Over
        // Surface the two together were as light as the chosen segment, which
        // could not be made out; over the page they are close to Raised.
        control.backgroundColor = .clear
        control.selectedSegmentTintColor = Theme.uiSelected
        control.addAction(UIAction { [coordinator = context.coordinator] action in
            guard let control = action.sender as? UISegmentedControl else { return }
            coordinator.choose(control.selectedSegmentIndex)
        }, for: .valueChanged)
        return control
    }

    func updateUIView(_ control: FittingSegmentedControl, context: Context) {
        let selection = $selection
        context.coordinator.choose = { selection.wrappedValue = $0 }
        control.accessibilityLabel = label
        control.show(titles, textSize: UIContentSizeCategory(dynamicTypeSize))
        if control.selectedSegmentIndex != selection.wrappedValue {
            control.selectedSegmentIndex = selection.wrappedValue
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView control: FittingSegmentedControl, context: Context) -> CGSize? {
        let natural = control.intrinsicContentSize
        guard let width = proposal.width, width.isFinite, width > 0 else { return natural }
        return CGSize(width: width, height: max(natural.height, control.height(forWidth: width)))
    }
}

/// A segmented control that picks the size of its titles from its width.
final class FittingSegmentedControl: UISegmentedControl {
    private struct Fit: Equatable {
        var size: CGFloat
        /// Segments as wide as their titles instead of equally wide.
        var byContent = false
    }

    private var textSize = UIContentSizeCategory.large
    private var applied: Fit?

    /// Subheadline at the reader's text size. A phone's width stops the titles
    /// well below the limit; on an iPad they would make a bar 75 points high.
    private var wantedSize: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: textSize)
        return min(34, UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 15, compatibleWith: traits))
    }

    func show(_ titles: [String], textSize: UIContentSizeCategory) {
        for (index, title) in titles.enumerated()
        where index < numberOfSegments && titleForSegment(at: index) != title {
            setTitle(title, forSegmentAt: index)
            applied = nil
        }
        self.textSize = textSize
        setNeedsLayout()
    }

    /// Room for a line of the largest titles, with space above and below it.
    func height(forWidth width: CGFloat) -> CGFloat {
        (fit(width: width).size * 1.5).rounded(.up)
    }

    override func layoutSubviews() {
        let next = fit(width: bounds.width)
        if next != applied {
            applied = next
            apportionsSegmentWidthsByContent = next.byContent
            setTitleTextAttributes([
                .foregroundColor: UIColor(named: "Muted") ?? .secondaryLabel,
                .font: AppTypography.uiFont(ofSize: next.size)
            ], for: .normal)
            setTitleTextAttributes([
                .foregroundColor: UIColor(named: "TextPrimary") ?? .label,
                .font: AppTypography.uiFont(ofSize: next.size, weight: .bold)
            ], for: .selected)
        }
        super.layoutSubviews()
    }

    private func fit(width: CGFloat) -> Fit {
        let wanted = wantedSize
        // Measured in the bold face of the chosen segment, per point of size.
        let sample = AppTypography.uiFont(ofSize: 100, weight: .bold)
        let widths = (0..<numberOfSegments).map { index in
            ((titleForSegment(at: index) ?? "") as NSString).size(withAttributes: [.font: sample]).width / 100
        }
        guard width > 0, let widest = widths.max(), widest > 0 else { return Fit(size: wanted) }
        let count = CGFloat(widths.count), total = widths.reduce(0, +)
        /// The titles at up to this size, with this much room on both sides of each.
        func titles(upTo limit: CGFloat, margin: CGFloat) -> Fit {
            let equal = (width / count - 2 * margin) / widest
            if equal >= limit { return Fit(size: limit) }
            // One long title, such as "Изображения" beside "Видео" and "Папки",
            // gets the room the short ones do not need.
            let byContent = (width - (2 * margin + 6) * count) / total
            return byContent > equal * 1.1
                ? Fit(size: min(limit, byContent), byContent: true)
                : Fit(size: equal)
        }
        // The system cuts a title off when less than about 5 points are left on
        // each side. A long title may come that close before it gets smaller
        // than at the usual text size. Larger ones keep more room: with 5
        // points they filled the chosen segment from edge to edge.
        let close = titles(upTo: min(wanted, 15), margin: 5)
        let roomy = titles(upTo: wanted, margin: 10)
        return roomy.size > close.size ? roomy : close
    }
}
