import Foundation
import Combine
import AVFoundation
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

/// What became of folders and files with the last change: another name or
/// place, or they are gone. The open pages show it at once; what they look up
/// in the library themselves comes a moment later.
struct LibraryChange: Equatable {
    /// The same folder can be deleted, made and deleted again.
    var revision: UInt64 = 0
    var relocation = MediaRelocation()
    var removal = MediaRemoval()
    /// The folder that was made for what moved, with what is in it.
    var made: MediaFolder?
}

/// Where folders and files are moved to. A folder of none is the library itself.
enum MoveDestination: Sendable {
    case folder(String?)
    /// Made for them.
    case newFolder(name: String, parent: String?)
}

/// The folders directly in a folder, and those at any depth below it for a
/// search. Both are in the order of their names.
struct FolderListing: Sendable {
    var children: [MediaFolder] = []
    var descendants: [MediaFolder] = []

    static func inOrder(_ folders: [MediaFolder]) -> [MediaFolder] {
        folders.sorted {
            let byName = $0.name.localizedStandardCompare($1.name)
            return byName == .orderedSame ? $0.path < $1.path : byName == .orderedAscending
        }
    }

    /// `folder` is the one whose listing this is.
    mutating func follow(_ change: LibraryChange, in folder: String?) {
        if !change.relocation.isEmpty {
            let folder = change.relocation.path(after: folder ?? "")
            var folders = descendants.following(change.relocation)
            // It takes the place of what went into it. A moment later, the rows
            // below moved up and down again.
            if let made = change.made, !folders.contains(where: { $0.path == made.path }) { folders.append(made) }
            descendants = Self.inOrder(folders.filter { folder.isEmpty || $0.path.hasPrefix(folder + "/") })
            children = descendants.filter { ($0.path as NSString).deletingLastPathComponent == folder }
        }
        children.removeAll { change.removal.includesFolder(at: $0.path) }
        descendants.removeAll { change.removal.includesFolder(at: $0.path) }
    }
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

    /// Copying from a drive, a server or iCloud can take minutes. It runs on a
    /// queue of its own rather than in the actor, so folders keep opening, and
    /// files can be renamed, moved and deleted, while a large video comes in.
    private static let copyQueue = DispatchQueue(label: "playit.library.copy", qos: .userInitiated, attributes: .concurrent)

    private nonisolated func copy(_ url: URL, _ importFile: @escaping @Sendable (URL) throws -> MediaItem) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            Self.copyQueue.async {
                continuation.resume(with: Result { _ = try coordinatedRead(of: url, importFile) })
            }
        }
    }

    nonisolated func importItem(_ source: LibraryImportSource, into folder: String?) async throws {
        switch source {
        case .file(let url):
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            try await copy(url) { [repository] in try repository.importBatchItem(from: $0, into: folder) }
        case .photo(let provider):
            try await provider.importPhotoSelection(into: repository, folder: folder)
        }
    }

    func flushImports() throws { try repository.flushImports() }

    func openedMediaPath(for url: URL) throws -> String? {
        try repository.openedMediaPath(for: url)
    }

    nonisolated func importOpenedVideo(_ url: URL) async throws {
        try await copy(url) { [repository] in try repository.importFile(from: $0, into: nil) }
    }
    func createFolder(_ name: String, in folder: String?) throws { _ = try repository.createFolder(named: name, in: folder) }
    func rename(_ item: MediaItem, to name: String) throws { _ = try repository.rename(item: item, to: name) }
    func renameFolder(at path: String, to name: String) throws -> MediaRelocation {
        let relocation = try repository.renameFolder(at: path, to: name)
        directoryIndex = nil
        return relocation
    }
    /// Also returns the folders that are gone because nothing was left in them.
    func move(folders: [String], items: [MediaItem], to destination: MoveDestination) throws
        -> (relocation: MediaRelocation, removed: Set<String>) {
        let relocation: MediaRelocation
        switch destination {
        case .folder(let path):
            relocation = try repository.move(folders: folders, items: items, to: path)
        case .newFolder(let name, let parent):
            relocation = try repository.move(folders: folders, items: items, toNewFolder: name, in: parent)
        }
        directoryIndex = nil
        let left = items.map(\.folderPath) + folders.map { ($0 as NSString).deletingLastPathComponent }
        return (relocation, missingFolders(in: ancestorFolders(of: left)))
    }
    func delete(folders: [String], items: [MediaItem]) throws -> Set<String> {
        try repository.delete(folders: folders, items: items)
        directoryIndex = nil
        return missingFolders(in: ancestorFolders(of: folders + items.map(\.folderPath)))
    }
    func cleanupEmptyFolders() throws -> Set<String> { Set(try repository.cleanupEmptyFolders()) }
    func folders(in folder: String?) throws -> FolderListing {
        var index = try currentFolders()
        if let folder, !index.contains(folder) {
            // Preserve the browser's missing-folder handling after an external removal.
            index = try repository.folderIndex(containing: folder)
        }
        let children = index.children(in: folder)
        let descendants = index.descendants(of: folder)
        // Without subfolders below them, the children are in order already.
        guard descendants.count > children.count else { return FolderListing(children: children, descendants: children) }
        return FolderListing(children: children, descendants: FolderListing.inOrder(descendants))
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
    /// Both are 0 until the library has been read.
    @Published private(set) var revision = 0
    @Published private(set) var queryRevision = 0
    @Published private(set) var lastChange = LibraryChange()
    /// What went wrong, until the app has said so.
    @Published var errorMessage: String?
    @Published private(set) var importProgress = ""

    private let worker: LibraryWorker
    private var refreshTask: Task<Void, Never>?
    private var refreshRequestedAgain = false
    /// What the app learned about files since the running scan began. The scan's
    /// result has none of it: rows lost their lengths again when the next file
    /// of a transfer arrived while they were being read.
    private var learnedDuringScan: [MediaItem.ID: MediaItem] = [:]
    /// The folders as of the last scan the library published. A superseded
    /// scan does not count: its changes are published by the scan after it.
    private var shownFolders: MediaFolderIndex?
    private var importChain: Task<Void, Never>?
    private var queuedImportBatches = 0
    /// The folder of each import that waits or runs. It may get another name or
    /// place meanwhile.
    private var importFolders: [UUID: String] = [:]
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
    /// follow-up scan, as each scan replaces the whole list the grid is showing.
    func refresh() async { await beginRefresh().value }

    @discardableResult
    private func beginRefresh() -> Task<Void, Never> {
        if let running = refreshTask {
            // The running task scans again before finishing, so this call's
            // changes are included when it completes.
            refreshRequestedAgain = true
            return running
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
        return task
    }

    private func scanLibrary() async {
        await cleanupEmptyFoldersOnLaunch()
        do {
            learnedDuringScan.removeAll()
            let scan = try await worker.scan(comparingTo: items, folders: shownFolders)
            // A request that arrived during the scan may follow a delete or move
            // this scan missed. Its scan replaces this one, so stale rows never return.
            guard !refreshRequestedAgain else { return }
            // The app rescans each time it returns to the foreground. When no file
            // or folder changed, the list, the search results and the selection
            // stay as they are; each rescan used to rebuild all of them.
            guard scan.changed || revision == 0 else { return }
            items = scan.items.updated(with: learnedDuringScan)
            shownFolders = scan.folders
            revision += 1
            queryRevision += 1
            loadMissingMetadata(in: items)
        } catch {
            guard !refreshRequestedAgain else { return }
            // The library's page waits for the first scan. Where that fails, it
            // goes on with what there is, and does not wait for ever.
            if queryRevision == 0 { queryRevision = 1 }
            report(userMessage(for: error))
        }
    }

    /// A message can wait a while for a film to close. One that follows it
    /// joins it.
    func report(_ message: String) {
        guard let waiting = errorMessage else { errorMessage = message; return }
        if !waiting.hasSuffix(message) { errorMessage = waiting + "\n" + message }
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
            announce(removal: MediaRemoval(folders: removed))
        } catch {
            guard !didCleanEmptyFoldersOnLaunch else { return }
            didCleanEmptyFoldersOnLaunch = true
            startupCleanupTask = nil
            report(userMessage(for: error))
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
        let id = UUID()
        importFolders[id] = folder
        let previous = importChain
        let batch = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await performImport(sources, id: id)
            importFolders[id] = nil
            queuedImportBatches -= 1
            if queuedImportBatches == 0 {
                isImporting = false
                importProgress = ""
            }
        }
        importChain = batch
        await batch.value
    }

    /// The first files that failed say what is wrong; an alert that lists
    /// hundreds more is taller than the screen.
    private static let reportedFailures = 5

    private func performImport(_ sources: [LibraryImportSource], id: UUID) async {
        var failures: [String] = []
        var lastPublish = ContinuousClock.now
        var pending = 0
        var unpublished = false
        for (index, source) in sources.enumerated() {
            let waiting = queuedImportBatches - 1
            importProgress = tr("正在导入 %lld / %lld", index + 1, sources.count)
                + (waiting > 0 ? tr("，另有 %lld 批等待", waiting) : "")
            do {
                let folder = importFolders[id]
                do { try await worker.importItem(source, into: folder) }
                catch {
                    // Once more if the folder was renamed or moved during the copy.
                    guard importFolders[id] != folder else { throw error }
                    try await worker.importItem(source, into: importFolders[id])
                }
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
        var failed = Array(failures.prefix(Self.reportedFailures))
        if failures.count > failed.count {
            failed.append(tr("另有 %lld 个文件未能导入。", failures.count - failed.count))
        }
        do { try await worker.flushImports() }
        catch { failed.append(userMessage(for: error)) }
        if !failed.isEmpty { report(failed.joined(separator: "\n")) }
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
        catch { report(userMessage(for: error)) }
    }

    func rename(_ item: MediaItem, to name: String) async {
        do { try await worker.rename(item, to: name); await refresh() }
        catch { report(userMessage(for: error)); await refresh() }
    }

    /// `followed` runs in the moment the library changes, so that the open pages
    /// take their folders' new paths along and none looks for its old one.
    func renameFolder(at path: String, to name: String, followed: @MainActor (MediaRelocation) -> Void) async {
        await cleanupEmptyFoldersOnLaunch()
        do {
            let relocation = try await worker.renameFolder(at: path, to: name)
            apply(relocation)
            followed(relocation)
            await refresh()
        } catch {
            report(userMessage(for: error))
            await refresh()
        }
    }

    /// Why there cannot be a new folder with this name, or nil when there can.
    func refusal(ofNewFolder name: String, in parent: String?) -> String? {
        do { try worker.repository.placeForNewFolder(named: name, in: parent); return nil }
        catch { return userMessage(for: error) }
    }

    /// Moves folders and files together, all of them or none. It does not wait
    /// for the scan: a selection stayed until then, without the rows it was for.
    func move(folders: [MediaFolder], files: [MediaItem], to destination: MoveDestination,
              followed: @MainActor (MediaRelocation) -> Void) async -> Bool {
        do {
            let moved = try await worker.move(folders: folders.map(\.path), items: files, to: destination)
            var made: MediaFolder?
            if case .newFolder = destination {
                made = moved.relocation.destination(of: folders, files: files)
                made?.createdAt = Date()
            }
            apply(moved.relocation, removal: MediaRemoval(folders: moved.removed), made: made)
            followed(moved.relocation)
            beginRefresh()
            return true
        } catch {
            report(userMessage(for: error))
            await refresh()
            return false
        }
    }

    /// The files are at their new places already, or gone. Their rows follow at
    /// once, even if the scan after this fails or is superseded by another one.
    private func apply(_ relocation: MediaRelocation = MediaRelocation(), removal: MediaRemoval = MediaRemoval(),
                       made: MediaFolder? = nil) {
        guard !relocation.isEmpty || !removal.isEmpty else { return }
        items = items.following(relocation).filter { !removal.includes($0) }
        importFolders = importFolders.mapValues { relocation.path(after: $0) }
        revision += 1
        queryRevision += 1
        announce(relocation, removal: removal, made: made)
    }

    private func announce(_ relocation: MediaRelocation = MediaRelocation(), removal: MediaRemoval, made: MediaFolder? = nil) {
        guard !relocation.isEmpty || !removal.isEmpty else { return }
        lastChange = LibraryChange(revision: lastChange.revision &+ 1, relocation: relocation, removal: removal, made: made)
    }

    /// Deletes folders and files as one operation, with a single rescan, which
    /// it does not wait for either. Returns whether the deletion was committed.
    func delete(folders: [MediaFolder] = [], files: [MediaItem] = []) async -> Bool {
        let paths = folders.map(\.path)
        guard !paths.isEmpty || !files.isEmpty,
              !paths.contains(where: { isDeletingFolderPath($0) }) else { return false }
        deletingFolderPaths.formUnion(paths)
        defer { deletingFolderPaths.subtract(paths) }
        do {
            try await commitDeletion(folders: paths, files: files)
            beginRefresh()
            return true
        } catch {
            let message = userMessage(for: error)
            await refresh()
            report(message)
            return false
        }
    }

    /// Deletes the photo or video that is being looked at. It does not wait for
    /// the scan, so the next one is there at once. The page over the library
    /// says itself what went wrong: the library's own message waits until that
    /// page is closed.
    func deleteOpened(_ item: MediaItem) async throws {
        defer { beginRefresh() }
        try await commitDeletion(folders: [], files: [item])
    }

    private func commitDeletion(folders paths: [String], files: [MediaItem]) async throws {
        let removed = try await worker.delete(folders: paths, items: files)
        apply(removal: MediaRemoval(files: Set(files.map(\.id)), folders: removed.union(paths)))
    }

    func folders(in folder: String?) async -> FolderListing {
        await cleanupEmptyFoldersOnLaunch()
        guard !Task.isCancelled, !isDeletingFolderPath(folder) else { return FolderListing() }
        do {
            let snapshot = try await worker.folders(in: folder)
            guard !Task.isCancelled, !isDeletingFolderPath(folder) else { return FolderListing() }
            return snapshot
        } catch {
            // A cancelled browser or a directory being removed must not publish
            // an obsolete "not found" error over the successful delete result.
            if !Task.isCancelled, !isDeletingFolderPath(folder) {
                if isMissingFileError(error), let folder {
                    let missing = await worker.missingFolders(in: ancestorFolders(of: [folder]))
                    if !Task.isCancelled { announce(removal: MediaRemoval(folders: missing)) }
                }
                else { report(userMessage(for: error)) }
            }
            return FolderListing()
        }
    }

    private func isDeletingFolderPath(_ path: String?) -> Bool {
        guard let path else { return false }
        return deletingFolderPaths.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    func allFolders() async -> [MediaFolder] {
        await cleanupEmptyFoldersOnLaunch()
        do { return try await worker.allFolders() }
        catch { report(userMessage(for: error)); return [] }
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
        learn([item])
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
        learn([item])
        // Library rows show the watched share on their thumbnails.
        queryRevision += 1
        try? await worker.savePlaybackPosition(item)
    }

    private func learn(_ changed: [MediaItem]) {
        guard refreshTask != nil else { return }
        for item in changed { learnedDuringScan[item.id] = item }
    }

    #if DEBUG
    /// For a UI test: every list is read again, as with each batch of an import.
    func renewLists() {
        revision += 1
        queryRevision += 1
    }
    #endif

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
        learn(changed)
        queryRevision += 1
        // Unsupported container metadata is optional, never a playback failure.
        try? await worker.saveMetadata(batch: changed)
    }
}

private enum MediaMetadata {
    static func read(_ original: MediaItem, at url: URL) async -> MediaItem {
        var item = original
        if item.kind == .image {
            let size = PhotoPixelSize.read(at: url)
            item.pixelWidth = size?.width
            item.pixelHeight = size?.height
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
    var displaySize: String { MediaFormatting.bytes(byteCount) }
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
        MediaFormatting.details([fileExtension.uppercased(), displayResolution, displaySize].compactMap { $0 })
    }
}
