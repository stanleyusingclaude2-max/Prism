import SwiftUI
import PlayitCore

struct PlaybackQueueView: View {
    let entries: [PlaybackEntry]
    let index: Int
    let onSelect: (Int) -> Void
    /// How often the list was sent to the current video.
    @State private var scrolls = 0

    var body: some View {
        ScrollViewReader { page in
            list
                .onChange(of: scrolls) { _, _ in
                    // To one of the first three no further than needed, so that
                    // the two steps above it stay where there is room for them.
                    page.scrollTo(index, anchor: index > 2 ? .center : nil)
                }
                .task {
                    // A list scrolls by the heights it expects, and its rows
                    // only get their own once they are in sight: after a single
                    // scroll the last of five videos stood below the sheet's
                    // edge. The next ones go by the rows measured until then,
                    // and all is done before the page has slid in.
                    while scrolls < 5 {
                        scrolls += 1
                        try? await Task.sleep(for: .milliseconds(50))
                    }
                }
        }
    }

    private var list: some View {
        List {
            Section {
                stepRow("上一个视频", systemImage: "chevron.up", enabled: index > 0,
                        identifier: "player.queue.previous") { onSelect(index - 1) }
                stepRow("下一个视频", systemImage: "chevron.down", enabled: index + 1 < entries.count,
                        identifier: "player.queue.next") { onSelect(index + 1) }
            }
            Section {
                ForEach(entries.indices, id: \.self) { position in
                    let isCurrent = position == index
                    Group {
                        // The current video is no button. As one that was off it
                        // was greyed, and stood out less than all the others.
                        if isCurrent {
                            videoRow(entries[position], isCurrent: true)
                                .accessibilityElement(children: .combine)
                        } else {
                            Button { onSelect(position) } label: { videoRow(entries[position], isCurrent: false) }
                        }
                    }
                    .accessibilityValue(isCurrent ? tr("当前视频") : "")
                    .accessibilityIdentifier("player.queue." + entries[position].id)
                    .surfaceRow(isCurrent ? Theme.raised : Theme.surface)
                }
            } header: {
                Text("第 \(index + 1) 个，共 \(entries.count) 个视频").sectionCaption()
            }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .appBar(tr("当前列表"))
    }

    private func videoRow(_ entry: PlaybackEntry, isCurrent: Bool) -> some View {
        HStack(spacing: 12) {
            // A smaller radius for the smaller picture, in proportion to the
            // library's rows.
            MediaThumbnail(item: entry.item, url: entry.url, showsDuration: false, cornerRadius: 6)
                .frame(width: 64, height: 40)
                .clipped()
                .fixedSize()
            Text(entry.item.displayTitle)
                .font(AppTypography.subheadline)
                .lineLimit(2)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            if isCurrent {
                DesignIcon(name: "IconPlay", size: 16, growsWith: .subheadline)
                    .foregroundStyle(Theme.accent)
            }
        }
        .foregroundStyle(Theme.text)
    }

    /// The same row as the "更多" sheet's: a neutral icon in a 28 pt column and
    /// a white title. A bare Label in a list button took the accent colour.
    private func stepRow(_ title: LocalizedStringKey, systemImage: String, enabled: Bool,
                         identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ListRowLabel(title, systemImage: systemImage)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
        .surfaceRow()
    }
}
