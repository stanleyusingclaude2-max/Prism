import SwiftUI
import PlayitCore

struct PlaybackQueueView: View {
    let entries: [PlaybackEntry]
    let index: Int
    let onSelect: (Int) -> Void

    var body: some View {
        ScrollViewReader { page in
            // The first few are in sight anyway, below the two steps.
            list.onAppear { if index > 5 { page.scrollTo(index, anchor: .center) } }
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
                    let entry = entries[position]
                    Button { onSelect(position) } label: {
                        HStack(spacing: 12) {
                            // A smaller radius for the smaller picture, in proportion
                            // to the library's rows.
                            MediaThumbnail(item: entry.item, url: entry.url, showsDuration: false,
                                           cornerRadius: 6)
                                .frame(width: 64, height: 40)
                                .clipped()
                                .fixedSize()
                            Text(entry.item.displayTitle)
                                .font(AppTypography.subheadline)
                                .lineLimit(2)
                                .truncationMode(.middle)
                            Spacer(minLength: 8)
                            if position == index {
                                DesignIcon(name: "IconPlay", size: 16, growsWith: .subheadline)
                                    .foregroundStyle(Theme.accent)
                            }
                        }
                        .foregroundStyle(Theme.text)
                    }
                    .disabled(position == index)
                    .accessibilityValue(position == index ? tr("当前视频") : "")
                    .accessibilityIdentifier("player.queue." + entry.id)
                    .surfaceRow(position == index ? Theme.raised : Theme.surface)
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
