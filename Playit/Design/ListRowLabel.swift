import SwiftUI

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

/// A row with a value after its title, such as "版本 0.3.11 (25)". The value
/// stays on the title's line while both fit and otherwise goes under the
/// title. LabeledContent put it under the icon instead.
struct ListValueRow<Value: View>: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let value: Value

    init(_ title: LocalizedStringKey, systemImage: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.systemImage = systemImage
        self.value = value()
    }

    var body: some View {
        HStack(spacing: 12) {
            ListRowIcon(systemImage: systemImage)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    ListRowTitle(title)
                    Spacer(minLength: 8)
                    value.lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    ListRowTitle(title)
                    value
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The icon column of `ListRowLabel` and `ListValueRow`, for rows built
/// another way that should line up with them.
struct ListRowIcon: View {
    let systemImage: String
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 28

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(Theme.muted)
            .frame(width: width)
            .accessibilityHidden(true)
    }
}

private struct ListRowTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .foregroundStyle(Theme.text)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
}
