import SwiftUI
import PlayitCore

@MainActor
struct PlaybackSessionView: View {
    let library: LibraryStore
    let onAutoLockChange: (Bool) -> Void
    /// A video that is deleted while it is watched leaves the list.
    @State private var entries: [PlaybackEntry]
    @State private var index: Int
    @State private var fullscreen = false
    /// Shared by consecutive videos so landscape mode does not rotate back and forth.
    @State private var orientationSession: UUID?

    init(session: PlaybackSession, library: LibraryStore, onAutoLockChange: @escaping (Bool) -> Void) {
        self.library = library
        self.onAutoLockChange = onAutoLockChange
        _entries = State(initialValue: session.entries)
        _index = State(initialValue: session.initialIndex)
    }

    var body: some View {
        let entry = entries[index]
        VideoPlayerScreen(
            entry: entry, entries: entries, index: index,
            startsFullscreen: fullscreen,
            resumePosition: entry.isExternal ? nil : library.resumePosition(for: entry.item),
            orientationSession: $orientationSession,
            onFullscreenChange: { fullscreen = $0 },
            onAutoLockChange: { if entries[index].id == entry.id { onAutoLockChange($0) } },
            onSelect: { index = $0 },
            onSaveExternal: { try await library.saveOpenedVideo(entry.url) },
            onDelete: { try await library.deleteOpened(entry.item) },
            onDeleted: showNeighbour,
            onMetadata: { duration, width, height in
                guard !entry.isExternal else { return }
                Task { await library.recordMetadata(for: entry.item, duration: duration, width: width, height: height) }
            },
            onPlaybackPosition: { seconds, duration in
                guard !entry.isExternal else { return }
                Task { await library.recordPlaybackPosition(for: entry.item, position: seconds, duration: duration) }
            }
        )
        .id(entry.id)
    }

    /// The video after the deleted one, or the one before it at the end of the list.
    private func showNeighbour() {
        guard entries.count > 1 else { return }
        let deleted = index
        if deleted == entries.count - 1 { index = deleted - 1 }
        entries.remove(at: deleted)
    }
}
