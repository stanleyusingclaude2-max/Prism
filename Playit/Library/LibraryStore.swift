import Foundation
import Combine
import AVFoundation
import ImageIO
import PlayitCore

private func ancestorFolders(of folders: [String]) -> Set<String> {
    var result = Set<String>()
    for folder in folders {
        var path = folder
        while !path.isEmpty && path != "." {
            result.insert(path)
            path = (path as NSString).deletingLastPathComponent
        }
    }
    return result
}

private func isMissingFileError(_ error: Error) -> Bool {
    let error = error as NSError
    return error.domain == NSCocoaErrorDomain &&
        [CocoaError.Code.fileNoSuchFile.rawValue, CocoaError.Code.fileReadNoSuchFile.rawValue].contains(error.code)
}

struct FolderRemoval: Equatable {
    let revision: UInt64
    let paths: Set<String>
}

private enum LibraryImportSource {
    case file(URL)
    case photo(NSItemProvider)

    var displayName: String {
        switch self {
        case .file(let url): return url.lastPathComponent
        case .photo(let provider): return provider.suggestedName ?? tr("相册素材")
        }
    }
}

private actor LibraryWorker {
    let repository: MediaLibraryRepository

    init(rootURL: URL) { repository = MediaLibraryRepository(rootURL: rootURL) }
    private var directoryIndex: MediaFolderIndex?

    /// The library's files and folders, and whether either differs from what
    /// the app shows. The comparison runs here, off the main actor.
    func scan(comparingTo shown: [MediaItem], folders shownFolders: MediaFolderIndex?) throws
        -> (items: [MediaItem], folders: MediaFolderIndex, changed: Bool) {
        let snapshot = try repository.scanSnapshot()
        directoryIndex = snapshot.folders
        return (snapshot.items, snapshot.folders, snapshot.folders != shownFolders || snapshot.items != shown)
    }

    private func currentFolders() throws -> MediaFolderIndex {
        if let directoryIndex { return directoryIndex }
        let fresh = try repository.folderIndex()
        directoryIndex = fresh
        return fresh
    }
    func importItem(_ source: LibraryImportSource, into folder: String?) async throws {
        switch source {
        case .file(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try repository.importBatchItem(from: url, into: folder)
        case .photo(let provider):
            try await provider.importPhotoSelection(into: repository, folder: folder)
        }
    }

    func flushImports() throws { try repository.flushImports() }

    func openedMediaPath(for url: URL) throws -> String? {
        try repository.openedMediaPath(for: url)
    }

    func importOpenedVideo(_ url: URL) throws {
        var coordinationError: NSError?
        var copyResult: Result<MediaItem, Error>?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
            copyResult = Result { try repository.importFile(from: coordinatedURL, into: nil) }
        }
        if let coordinationError { throw coordinationError }
        guard let copyResult else { throw MediaLibraryError.fileNotFound }
        _ = try copyResult.get()
    }
    func createFolder(_ name: String, in folder: String?) throws { _ = try repository.createFolder(named: name, in: folder) }
    func rename(_ item: MediaItem, to name: String) throws { _ = try repository.rename(item: item, to: name) }
    func move(_ items: [MediaItem], to folder: String?) throws -> Set<String> {
        _ = try repository.move(items: items, to: folder)
        return missingFolders(in: ancestorFolders(of: items.map(\.folderPath)))
    }
    func delete(_ items: [MediaItem]) throws -> Set<String> {
        try repository.delete(items: items)
        return missingFolders(in: ancestorFolders(of: items.map(\.folderPath)))
    }
    func deleteFolder(at path: String) throws -> Set<String> {
        try repository.deleteFolder(at: path)
        return missingFolders(in: ancestorFolders(of: [path]))
    }
    func deleteSelection(folders: [String], items: [MediaItem]) throws -> Set<String> {
        try repository.delete(folders: folders, items: items)
        return missingFolders(in: ancestorFolders(of: folders + items.map(\.folderPath)))
    }
    func cleanupEmptyFolders() throws -> Set<String> { Set(try repository.cleanupEmptyFolders()) }
    func folders(in folder: String?) throws -> [MediaFolder] {
        let index = try currentFolders()
        if let folder, !index.contains(folder) {
            // Preserve the browser's missing-folder handling after an external removal.
            return try repository.folders(in: folder)
        }
        return index.children(in: folder)
    }

    func missingFolders(in candidates: Set<String>) -> Set<String> {
        // These paths come from the repository-validated sources of a committed
        // operation. Check only those ancestors, avoiding repeated library scans.
        Set(candidates.filter { path in
            do {
                let values = try repository.rootURL.appendingPathComponent(path)
                    .resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                return values.isDirectory != true || values.isSymbolicLink == true
            } catch { return isMissingFileError(error) }
        })
    }

    func allFolders() throws -> [MediaFolder] {
        try currentFolders().all
    }

    func saveMetadata(_ item: MediaItem) throws {
        try repository.setMetadata(for: item, duration: item.duration, pixelWidth: item.pixelWidth, pixelHeight: item.pixelHeight)
    }

    /// One index write for a whole batch of background metadata reads.
    func saveMetadata(batch items: [MediaItem]) throws {
        try repository.setMetadata(items)
    }

    func savePlaybackPosition(_ item: MediaItem) throws {
        try repository.setPlaybackPosition(for: item, position: item.playbackPosition, playedAt: item.lastPlayedAt ?? Date())
    }
}

@MainActor
final class LibraryStore: ObservableObject {
    let rootURL: URL
    @Published private(set) var items: [MediaItem] = []
    @Published private(set) var isImporting = false
    @Published private(set) var isLoading = false
    @Published private(set) var revision = 0
    @Published private(set) var queryRevision = 0
    @Published private(set) var folderRemoval = FolderRemoval(revision: 0, paths: [])
    @Published var errorMessage: String?
    @Published private(set) var importProgress = ""

    private let worker: LibraryWorker
    private var refreshTask: Task<Void, Never>?
    private var refreshRequestedAgain = false
    /// The folders as of the last scan the library published. A superseded
    /// scan does not count: its changes are published by the scan after it.
    private var shownFolders: MediaFolderIndex?
    private var importChain: Task<Void, Never>?
    private var queuedImportBatches = 0
    private var metadataTask: Task<Void, Never>?
    private var attemptedMetadata = Set<String>()
    private var deletingFolderPaths = Set<String>()
    private var didCleanEmptyFoldersOnLaunch = false
    private var startupCleanupTask: Task<Set<String>, Error>?

    init(rootURL: URL) {
        self.rootURL = rootURL
        worker = LibraryWorker(rootURL: rootURL)
    }

    func url(for item: MediaItem) -> URL {
        // MediaItem paths originate exclusively from the validated repository.
        rootURL.appendingPathComponent(item.relativePath)
    }

    /// Rescans the library. Calls that arrive while a scan is running share one
    /// follow-up scan: a Wi-Fi transfer of hundreds of files refreshes after every
    /// file, and each scan replaces the whole list the grid is showing.
    func refresh() async {
        if let running = refreshTask {
            refreshRequestedAgain = true
            // The running task scans again before finishing, so this call's
            // changes are included when it completes.
            await running.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            repeat {
                refreshRequestedAgain = false
                await scanLibrary()
            } while refreshRequestedAgain
            refreshTask = nil
        }
        refreshTask = task
        await task.value
    }

    private func scanLibrary() async {
        // Only the first scan has nothing to show while it runs.
        if revision == 0 { isLoading = true }
        await cleanupEmptyFoldersOnLaunch()
        do {
            let scan = try await worker.scan(comparingTo: items, folders: shownFolders)
            // A request that arrived during the scan may follow a delete or move
            // this scan missed. Its scan replaces this one, so stale rows never return.
            guard !refreshRequestedAgain else { return }
            if isLoading { isLoading = false }
            // The app rescans each time it returns to the foreground. When no file
            // or folder changed, the list, the search results and the selection
            // stay as they are; each rescan used to rebuild all of them.
            guard scan.changed || revision == 0 else { return }
            items = scan.items
            shownFolders = scan.folders
            revision += 1
            queryRevision += 1
            loadMissingMetadata(in: scan.items)
        } catch {
            guard !refreshRequestedAgain else { return }
            if isLoading { isLoading = false }
            errorMessage = userMessage(for: error)
        }
    }

    func cleanupEmptyFoldersOnLaunch() async {
        guard !didCleanEmptyFoldersOnLaunch else { return }
        let task: Task<Set<String>, Error>
        if let existing = startupCleanupTask { task = existing }
        else {
            task = Task { [worker] in try await worker.cleanupEmptyFolders() }
            startupCleanupTask = task
        }
        do {
            let removed = try await task.value
            guard !didCleanEmptyFoldersOnLaunch else { return }
            didCleanEmptyFoldersOnLaunch = true
            startupCleanupTask = nil
            recordRemovedFolders(removed)
        } catch {
            guard !didCleanEmptyFoldersOnLaunch else { return }
            didCleanEmptyFoldersOnLaunch = true
            startupCleanupTask = nil
            errorMessage = userMessage(for: error)
        }
    }

    func importFiles(_ urls: [URL]) async { await importFiles(urls, into: nil) }

    func importPhotos(_ providers: [NSItemProvider], into folder: String?) async {
        await enqueueImport(providers.map(LibraryImportSource.photo), into: folder)
    }

    func importFiles(_ urls: [URL], into folder: String?) async {
        await enqueueImport(urls.map(LibraryImportSource.file), into: folder)
    }

    /// Batches import one after another. A batch requested while another is
    /// still copying waits its turn: picking more files from "+" or the Transfer
    /// page, or opening a picture from the Files app, used to be dropped silently.
    private func enqueueImport(_ sources: [LibraryImportSource], into folder: String?) async {
        guard !sources.isEmpty else { return }
        queuedImportBatches += 1
        isImporting = true
        let previous = importChain
        let batch = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await performImport(sources, into: folder)
            queuedImportBatches -= 1
            if queuedImportBatches == 0 {
                isImporting = false
                importProgress = ""
            }
        }
        importChain = batch
        await batch.value
    }

    private func performImport(_ sources: [LibraryImportSource], into folder: String?) async {
        var failures: [String] = []
        var lastPublish = ContinuousClock.now
        var pending = 0
        var unpublished = false
        for (index, source) in sources.enumerated() {
            let waiting = queuedImportBatches - 1
            importProgress = tr("正在导入 %lld / %lld", index + 1, sources.count)
                + (waiting > 0 ? tr("，另有 %lld 批等待", waiting) : "")
            do {
                try await worker.importItem(source, into: folder)
                pending += 1
                unpublished = true
            }
            catch { failures.append(tr("%@：%@", source.displayName, userMessage(for: error))) }
            // Keep Photos' temporary URL lifetime local to the provider callback.
            // A failed checkpoint keeps all copied media and retries on scan.
            // Publishing a snapshot scans the entire library. Checkpoint fast
            // batches without running a full scan after every 32 tiny files.
            if unpublished && lastPublish.duration(to: .now) >= .seconds(2) {
                await refresh()
                unpublished = false
                pending = 0
                lastPublish = .now
            } else if pending >= 32 {
                try? await worker.flushImports()
                pending = 0
            }
        }
        if unpublished { await refresh() }
        do { try await worker.flushImports() }
        catch { failures.append(userMessage(for: error)) }
        if !failures.isEmpty { errorMessage = failures.joined(separator: "\n") }
    }

    /// A Files handoff can arrive before the launch scan finishes. A missing
    /// internal item must never fall through to the external copy path.
    func openedLibraryItem(at url: URL) async throws -> MediaItem? {
        guard let path = try await worker.openedMediaPath(for: url) else { return nil }
        if let item = items.first(where: { $0.id == path }) { return item }
        await refresh()
        guard let item = items.first(where: { $0.id == path }) else { throw MediaLibraryError.fileNotFound }
        return item
    }

    /// The player already holds the file provider's access scope.
    func saveOpenedVideo(_ url: URL) async throws {
        try await worker.importOpenedVideo(url)
        await refresh()
    }

    func createFolder(named name: String, in folder: String?) async {
        await cleanupEmptyFoldersOnLaunch()
        do { try await worker.createFolder(name, in: folder); await refresh() }
        catch { errorMessage = userMessage(for: error) }
    }

    func rename(_ item: MediaItem, to name: String) async {
        do { try await worker.rename(item, to: name); await refresh() }
        catch { errorMessage = userMessage(for: error); await refresh() }
    }

    func move(_ items: [MediaItem], to folder: String?) async -> Bool {
        do {
            recordRemovedFolders(try await worker.move(items, to: folder))
            await refresh()
            return true
        } catch {
            errorMessage = userMessage(for: error)
            await refresh()
            return false
        }
    }

    func delete(_ items: [MediaItem]) async -> Bool {
        do {
            recordRemovedFolders(try await worker.delete(items))
            await refresh()
            return true
        } catch {
            errorMessage = userMessage(for: error)
            await refresh()
            return false
        }
    }

    @discardableResult
    func deleteFolder(_ folder: MediaFolder) async -> Bool {
        guard deletingFolderPaths.insert(folder.path).inserted else { return false }
        defer { deletingFolderPaths.remove(folder.path) }
        do {
            let removed = try await worker.deleteFolder(at: folder.path)
            // The filesystem mutation has committed. Invalidate the old rows
            // even if a subsequent scan fails or is superseded by another one.
            items.removeAll { $0.folderPath == folder.path || $0.folderPath.hasPrefix(folder.path + "/") }
            revision += 1
            queryRevision += 1
            recordRemovedFolders(removed)
            await refresh()
            return true
        } catch {
            let message = userMessage(for: error)
            await refresh()
            errorMessage = message
            return false
        }
    }

    /// Deletes the folders and files picked in selection mode as one operation,
    /// with a single rescan. Returns whether the deletion was committed.
    @discardableResult
    func deleteSelection(folders: [MediaFolder], files: [MediaItem]) async -> Bool {
        let paths = folders.map(\.path)
        guard !paths.isEmpty || !files.isEmpty,
              !paths.contains(where: { isDeletingFolderPath($0) }) else { return false }
        deletingFolderPaths.formUnion(paths)
        defer { deletingFolderPaths.subtract(paths) }
        do {
            let removed = try await worker.deleteSelection(folders: paths, items: files)
            // The filesystem change has committed. Drop the old rows even if
            // the rescan below fails or is superseded by another one.
            let fileIDs = Set(files.map(\.id))
            items.removeAll { item in
                fileIDs.contains(item.id) ||
                    paths.contains { item.folderPath == $0 || item.folderPath.hasPrefix($0 + "/") }
            }
            revision += 1
            queryRevision += 1
            recordRemovedFolders(removed)
            await refresh()
            return true
        } catch {
            let message = userMessage(for: error)
            await refresh()
            errorMessage = message
            return false
        }
    }

    private func recordRemovedFolders(_ paths: Set<String>) {
        guard !paths.isEmpty else { return }
        // A revision makes repeated removal of a recreated path a fresh event.
        // This is an event, rather than a permanent tombstone for that name.
        folderRemoval = FolderRemoval(revision: folderRemoval.revision &+ 1, paths: paths)
    }

    func folders(in folder: String?) async -> [MediaFolder] {
        await cleanupEmptyFoldersOnLaunch()
        guard !Task.isCancelled, !isDeletingFolderPath(folder) else { return [] }
        do {
            let snapshot = try await worker.folders(in: folder)
            guard !Task.isCancelled, !isDeletingFolderPath(folder) else { return [] }
            return snapshot
        } catch {
            // A cancelled browser or a directory being removed must not publish
            // an obsolete "not found" error over the successful delete result.
            if !Task.isCancelled, !isDeletingFolderPath(folder) {
                if isMissingFileError(error), let folder {
                    let missing = await worker.missingFolders(in: ancestorFolders(of: [folder]))
                    if !Task.isCancelled { recordRemovedFolders(missing) }
                }
                else { errorMessage = userMessage(for: error) }
            }
            return []
        }
    }

    private func isDeletingFolderPath(_ path: String?) -> Bool {
        guard let path else { return false }
        return deletingFolderPaths.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    func allFolders() async -> [MediaFolder] {
        await cleanupEmptyFoldersOnLaunch()
        do { return try await worker.allFolders() }
        catch { errorMessage = userMessage(for: error); return [] }
    }

    /// The playback decoder can supply metadata for containers AVFoundation
    /// cannot inspect. This updates future searches/sorts and persists it.
    func recordMetadata(for original: MediaItem, duration: Double?, width: Int? = nil, height: Int? = nil) async {
        guard let index = items.firstIndex(where: { $0.matchesVersion(of: original) }) else { return }
        var item = items[index]
        if let duration, duration.isFinite, duration > 0 { item.duration = duration }
        if let width, width > 0 { item.pixelWidth = width }
        if let height, height > 0 { item.pixelHeight = height }
        guard item != items[index] else { return }
        items[index] = item
        queryRevision += 1
        try? await worker.saveMetadata(item)
    }

    /// Remembers where a library video stopped, or forgets it when it was watched
    /// to the end. The next playback of the same file starts from that position.
    func recordPlaybackPosition(for original: MediaItem, position: Double, duration: Double) async {
        guard let index = items.firstIndex(where: {
            $0.matchesVersion(of: original)
        }) else { return }
        var item = items[index]
        item.playbackPosition = PlaybackResumePolicy.storedPosition(position: position, duration: duration)
        item.lastPlayedAt = Date()
        if (item.duration ?? 0) <= 0, duration.isFinite, duration > 0 { item.duration = duration }
        items[index] = item
        // Library rows show the watched share on their thumbnails.
        queryRevision += 1
        try? await worker.savePlaybackPosition(item)
    }

    /// The latest remembered position for a library item, validated for resuming.
    func resumePosition(for original: MediaItem) -> Double? {
        let latest = items.first { $0.matchesVersion(of: original) } ?? original
        return PlaybackResumePolicy.resumePosition(stored: latest.playbackPosition, duration: latest.duration)
    }

    /// Files read at the same time by the background metadata pass.
    private static let metadataReadWidth = 4
    /// Results are published at most this often, or sooner once this many are ready.
    private static let metadataFlushInterval: Duration = .milliseconds(700)
    private static let metadataBatchSize = 64

    private static func metadataKey(_ item: MediaItem) -> String {
        "\(item.relativePath):\(item.modifiedAt.timeIntervalSince1970):\(item.byteCount):\(item.fileNumber ?? 0)"
    }

    private static func needsMetadata(_ item: MediaItem) -> Bool {
        (item.pixelWidth ?? 0) <= 0 || (item.pixelHeight ?? 0) <= 0 ||
            (item.kind == .video && (item.duration ?? 0) <= 0)
    }

    /// Reads missing durations and pixel sizes in the background. Results reach
    /// the library in batches, one list change and one index write per batch.
    /// Publishing every file separately made a large photo import re-render
    /// the whole grid many times a second, which is what made scrolling stall.
    private func loadMissingMetadata(in snapshot: [MediaItem]) {
        let previous = metadataTask
        previous?.cancel()
        metadataTask = Task { [weak self] in
            // A cancelled pass first returns the files it did not finish.
            if let previous { await previous.value }
            guard let self, !Task.isCancelled else { return }
            let pending = snapshot.filter {
                Self.needsMetadata($0) && !self.attemptedMetadata.contains(Self.metadataKey($0))
            }
            var batch: [MediaItem] = []
            var lastFlush = ContinuousClock.now
            var start = 0
            while start < pending.count, !Task.isCancelled {
                let group = Array(pending[start..<min(start + Self.metadataReadWidth, pending.count)])
                start += group.count
                let keys = group.map { Self.metadataKey($0) }
                attemptedMetadata.formUnion(keys)
                let enriched = await Self.readMetadata(group.map { (item: $0, url: self.url(for: $0)) })
                if Task.isCancelled {
                    // The pass that replaced this one reads these files again.
                    attemptedMetadata.subtract(keys)
                    break
                }
                batch.append(contentsOf: enriched)
                if batch.count >= Self.metadataBatchSize || lastFlush.duration(to: .now) >= Self.metadataFlushInterval {
                    await applyMetadata(batch)
                    batch.removeAll(keepingCapacity: true)
                    lastFlush = .now
                }
            }
            await applyMetadata(batch)
        }
    }

    /// Runs on the global executor; each file is read in its own child task.
    private nonisolated static func readMetadata(_ files: [(item: MediaItem, url: URL)]) async -> [MediaItem] {
        await withTaskGroup(of: MediaItem.self, returning: [MediaItem].self) { group in
            for file in files {
                let item = file.item
                let url = file.url
                group.addTask(priority: .utility) { await MediaMetadata.read(item, at: url) }
            }
            var results: [MediaItem] = []
            for await item in group { results.append(item) }
            return results
        }
    }

    /// Merges a batch of background reads into the list with a single change.
    private func applyMetadata(_ enriched: [MediaItem]) async {
        guard !enriched.isEmpty else { return }
        var updated = items
        var positions: [String: Int] = [:]
        positions.reserveCapacity(updated.count)
        for (index, item) in updated.enumerated() { positions[item.id] = index }
        var changed: [MediaItem] = []
        for read in enriched {
            // The file may have been replaced or removed while it was being read.
            guard let index = positions[read.id],
                  updated[index].matchesVersion(of: read) else { continue }
            var merged = updated[index]
            if (merged.duration ?? 0) <= 0 { merged.duration = read.duration }
            if (merged.pixelWidth ?? 0) <= 0 { merged.pixelWidth = read.pixelWidth }
            if (merged.pixelHeight ?? 0) <= 0 { merged.pixelHeight = read.pixelHeight }
            guard merged != updated[index] else { continue }
            updated[index] = merged
            changed.append(merged)
        }
        guard !changed.isEmpty else { return }
        items = updated
        queryRevision += 1
        // Unsupported container metadata is optional, never a playback failure.
        try? await worker.saveMetadata(batch: changed)
    }
}

private enum MediaMetadata {
    static func read(_ original: MediaItem, at url: URL) async -> MediaItem {
        var item = original
        if item.kind == .image {
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                item.pixelWidth = properties[kCGImagePropertyPixelWidth] as? Int
                item.pixelHeight = properties[kCGImagePropertyPixelHeight] as? Int
            }
        } else {
            if (item.duration ?? 0) <= 0 { item.duration = nil }
            let asset = AVURLAsset(url: url)
            if let time = try? await asset.load(.duration), time.seconds.isFinite, time.seconds > 0 {
                item.duration = time.seconds
            }
            if let tracks = try? await asset.loadTracks(withMediaType: .video),
               let track = tracks.first,
               let size = try? await track.load(.naturalSize),
               let transform = try? await track.load(.preferredTransform) {
                let transformed = size.applying(transform)
                if transformed.width.isFinite, transformed.height.isFinite {
                    item.pixelWidth = Int(exactly: abs(transformed.width).rounded())
                    item.pixelHeight = Int(exactly: abs(transformed.height).rounded())
                }
            }
            if item.duration == nil || (item.pixelWidth ?? 0) <= 0 || (item.pixelHeight ?? 0) <= 0,
               let fallback = await MPVMediaProbe.shared.inspect(item, at: url) {
                item.duration = item.duration ?? fallback.duration
                if (item.pixelWidth ?? 0) <= 0 { item.pixelWidth = fallback.width }
                if (item.pixelHeight ?? 0) <= 0 { item.pixelHeight = fallback.height }
            }
        }
        return item
    }
}

extension MediaItem {
    var displaySize: String { ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file) }
    var displayDuration: String {
        guard let duration, duration.isFinite,
              let seconds = Int(exactly: max(0, duration).rounded(.down)) else { return "-:--" }
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
    var displayResolution: String? {
        guard let pixelWidth, let pixelHeight, pixelWidth > 0, pixelHeight > 0 else { return nil }
        // A photo reads better as its pixel size than as a video-style "3024p".
        if kind == .image { return "\(pixelWidth)×\(pixelHeight)" }
        let short = min(pixelWidth, pixelHeight)
        if short >= 4320 { return "8K" }
        return short >= 2160 ? "4K" : "\(short)p"
    }
    var displayMetadata: String {
        [fileExtension.uppercased(), displayResolution, displaySize].compactMap { $0 }.joined(separator: " · ")
    }
}
