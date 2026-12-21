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

/// A row with a value after its title, such as the version number.
/// LabeledContent keeps the value on the title's line while both fit and
/// otherwise puts it under the title; with the icon inside its label it went
/// under the icon instead. With a ViewThatFits making that choice, the
/// player's "更多" sheet stopped opening at the largest text sizes in the
/// simulator.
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
            LabeledContent {
                value
            } label: {
                ListRowTitle(title)
            }
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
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
