import SwiftUI
import PlayitCore

struct PlaybackQueueView: View {
    let entries: [PlaybackEntry]
    let index: Int
    let onSelect: (Int) -> Void

    var body: some View {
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
                                DesignIcon(name: "IconPlay", size: 16)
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
                Text("第 \(index + 1) 个，共 \(entries.count) 个视频").font(AppTypography.caption)
            }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .navigationTitle("当前列表")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.bg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
    }

    /// The same row as the "更多" sheet's: a neutral icon in a 28 pt column and
    /// a white title. A bare Label in a list button took the accent colour.
    private func stepRow(_ title: LocalizedStringKey, systemImage: String, enabled: Bool,
                         identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.muted)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                Text(title)
                    .foregroundStyle(Theme.text)
                    .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            }
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
        .surfaceRow()
    }
}
