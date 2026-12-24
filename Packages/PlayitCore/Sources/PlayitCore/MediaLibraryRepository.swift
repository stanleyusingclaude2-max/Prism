import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Immutable directory counts and ordering for one filesystem snapshot. Two
/// snapshots are equal when they hold the same folders with the same counts.
public struct MediaFolderIndex: Sendable, Equatable {
    private let childrenByParent: [String: [MediaFolder]]
    private let knownPaths: Set<String>

    fileprivate init(paths: Set<String>, created: [String: Date], directCounts: [String: (videos: Int, images: Int)]) {
        var totals = directCounts
        var children: [String: [MediaFolder]] = [:]
        // A child path is always longer than its parent. Accumulate its counts
        // once, even if many thousands of files share the same parent.
        for path in paths.sorted(by: { $0.utf8.count > $1.utf8.count }) {
            let parent = parentPath(of: path)
            let count = totals[path] ?? (videos: 0, images: 0)
            totals[parent, default: (0, 0)].videos += count.videos
            totals[parent, default: (0, 0)].images += count.images
            let name = parent.isEmpty ? path : (path as NSString).lastPathComponent
            children[parent, default: []].append(MediaFolder(path: path, name: name, videoCount: count.videos,
                                                             imageCount: count.images, createdAt: created[path]))
        }
        knownPaths = paths
        childrenByParent = children.mapValues { siblings in
            siblings.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }
    }

    public func contains(_ path: String) -> Bool { path.isEmpty || knownPaths.contains(path) }

    public func children(in path: String? = nil) -> [MediaFolder] {
        childrenByParent[path ?? ""] ?? []
    }

    public var all: [MediaFolder] { descendants() }

    /// The folders in `path` and in its subfolders, the nearest first.
    public func descendants(of path: String? = nil) -> [MediaFolder] {
        var result = children(in: path)
        var cursor = 0
        while cursor < result.count {
            let path = result[cursor].path
            result.append(contentsOf: children(in: path))
            cursor += 1
        }
        return result
    }
}

/// Owns files below a single app-controlled directory. All filesystem and index
/// operations are serialized; callers should perform potentially large imports
/// and scans away from the main actor.
public final class MediaLibraryRepository: @unchecked Sendable {
    public let rootURL: URL

    private let fileManager = FileManager()
    private let copyFile: (URL, URL) throws -> Void
    private let lock = NSRecursiveLock()
    private var catalog: [String: Record]?
    private var hasPendingImports = false
    private let indexFilename = ".playit-index.json"
    private static let importPrefix = ".playit-import-"

    private struct Record: Codable, Equatable {
        var importedAt: Date
        var duration: Double?
        var pixelWidth: Int?
        var pixelHeight: Int?
        var fileNumber: UInt64?
        var byteCount: Int64?
        var modifiedAt: Date?
        // Optional keys added in 0.3.1; older catalogs decode them as nil.
        var playbackPosition: Double?
        var lastPlayedAt: Date?
        /// How `pixelWidth` and `pixelHeight` were read; nil before 0.3.13.
        var metadataVersion: Int?
    }

    /// 2: a photo's size is the one shown, after the rotation its camera
    /// recorded. Sizes read by older versions are read again.
    private static let metadataVersion = 2

    private let resourceKeys: Set<URLResourceKey> = [
        .isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey,
        .fileSizeKey, .creationDateKey, .contentModificationDateKey
    ]

    public convenience init(rootURL: URL) {
        let fileManager = FileManager()
        self.init(rootURL: rootURL, copyFile: { try fileManager.copyItem(at: $0, to: $1) })
    }

    /// Tests pass a copy they can pause or interrupt.
    init(rootURL: URL, copyFile: @escaping (URL, URL) throws -> Void) {
        self.rootURL = rootURL.standardizedFileURL.resolvingSymlinksInPath()
        self.copyFile = copyFile
    }

    public func scan() throws -> [MediaItem] { try scanSnapshot().items }

    public func scanSnapshot() throws -> (items: [MediaItem], folders: MediaFolderIndex) {
        try serialized {
            try prepare()
            return try scanLocked(includeItems: true)
        }
    }

    /// Copies a file into the library. Duplicate names receive a numeric suffix;
    /// the source is never moved or removed.
    @discardableResult
    public func importFile(from sourceURL: URL, into folder: String? = nil) throws -> MediaItem {
        try importFile(from: sourceURL, named: sourceURL.lastPathComponent, into: folder)
    }

    /// File providers may vend a temporary URL with a different name or no extension.
    @discardableResult
    public func importFile(from sourceURL: URL, named filename: String, into folder: String? = nil) throws -> MediaItem {
        try copyImport(from: sourceURL, named: filename, into: folder, deferIndex: false)
    }

    /// Batch import commits the file immediately. Only the regenerable index is
    /// deferred. Other writers may checkpoint it sooner under the same lock.
    @discardableResult
    public func importBatchItem(from sourceURL: URL, named filename: String? = nil, into folder: String? = nil) throws -> MediaItem {
        try copyImport(from: sourceURL, named: filename ?? sourceURL.lastPathComponent, into: folder, deferIndex: true)
    }

    public func flushImports() throws {
        try serialized {
            if hasPendingImports { try saveCatalog() }
        }
    }

    /// Copies into a hidden file first and moves it into place when it is whole.
    /// The library stays usable during a long copy, from a drive or a server
    /// for example, and never shows half a file if the app is closed meanwhile.
    private func copyImport(from sourceURL: URL, named filename: String, into folder: String?, deferIndex: Bool) throws -> MediaItem {
        let requested = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard sourceURL.isFileURL,
              let kind = MediaKind.classify(fileExtension: (requested as NSString).pathExtension)
        else { throw MediaLibraryError.unsupportedFile }
        let staged = rootURL.appendingPathComponent(Self.importPrefix + UUID().uuidString, isDirectory: false)
        let name = try serialized {
            try prepare()
            let sourceValues = try sourceURL.resourceValues(forKeys: resourceKeys)
            guard sourceValues.isRegularFile == true, sourceValues.isSymbolicLink != true
            else { throw MediaLibraryError.unsupportedFile }
            try requireDirectory(try resolvedPath(folder ?? "", allowRoot: true))
            let name = try validatedName(requested)
            try ensureFreeSpace(byteCount: Int64(sourceValues.fileSize ?? 0))
            return name
        }

        // Finds nothing once the file has been moved into place.
        defer { try? fileManager.removeItem(at: staged) }
        do {
            try copyFile(sourceURL, staged)
        } catch {
            if (error as NSError).domain == NSCocoaErrorDomain,
               (error as NSError).code == CocoaError.Code.fileWriteOutOfSpace.rawValue {
                throw MediaLibraryError.insufficientSpace
            }
            throw error
        }
        // A copy keeps the lock of a locked or read-only original, and a
        // locked file can be neither moved, renamed nor deleted.
        try? fileManager.setAttributes([.immutable: false], ofItemAtPath: staged.path)

        return try serialized {
            let destinationFolder = try resolvedPath(folder ?? "", allowRoot: true)
            // Moving the last file out of a folder removes the folder, and that
            // can happen while a file is being copied for it.
            try fileManager.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
            try requireDirectory(destinationFolder)
            let destination = try MediaFilename.place(staged, named: name, in: destinationFolder)
            do {
                let relative = try relativePath(of: destination)
                let before = catalog?[relative]
                catalog?[relative] = Record(importedAt: Date())
                do {
                    let item = try item(at: destination, relativePath: relative, kind: kind)
                    if deferIndex { hasPendingImports = true } else { try saveCatalog() }
                    return item
                } catch {
                    catalog?[relative] = before
                    throw error
                }
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
        }
    }

    @discardableResult
    public func createFolder(named name: String, in folder: String? = nil) throws -> URL {
        try serialized {
            try prepare()
            let destination = try placeForNewFolder(named: name, in: folder)
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: false)
            return destination
        }
    }

    /// Where `createFolder` would make a folder. It throws what that would, and
    /// makes nothing. A look at the folder is enough for it, so it does not wait
    /// for a scan that is under way.
    @discardableResult
    public func placeForNewFolder(named name: String, in folder: String? = nil) throws -> URL {
        let parent = try resolvedPath(folder ?? "", allowRoot: true)
        try requireDirectory(parent)
        let destination = parent.appendingPathComponent(try validatedName(name), isDirectory: true)
        guard !MediaFilename.isTooLong(destination) else { throw MediaLibraryError.nameTooLong }
        guard !entryExists(destination) else {
            throw MediaLibraryError.destinationExists(destination.lastPathComponent)
        }
        return destination
    }

    @discardableResult
    public func rename(item original: MediaItem, to newName: String) throws -> MediaItem {
        try serialized {
            try prepare()
            let source = try mutationURL(for: original)
            var filename = try validatedName(newName)
            if (filename as NSString).pathExtension.isEmpty, !source.pathExtension.isEmpty {
                filename += "." + source.pathExtension
            }
            guard MediaKind.classify(fileExtension: (filename as NSString).pathExtension) == original.kind else {
                throw MediaLibraryError.unsupportedFile
            }
            let destination = source.deletingLastPathComponent().appendingPathComponent(filename)
            if source.path == destination.path { return try item(at: source, relativePath: original.relativePath) }
            guard !MediaFilename.isTooLong(destination) else { throw MediaLibraryError.nameTooLong }
            guard !entryExists(destination) else { throw MediaLibraryError.destinationExists(filename) }
            let oldCatalog = catalog ?? [:]
            let newRelative = try relativePath(of: destination)
            try fileManager.moveItem(at: source, to: destination)
            let movedRecord = catalog?.removeValue(forKey: original.relativePath)
            catalog?[newRelative] = movedRecord
            do {
                try verifyVersion(of: original, at: destination)
                let renamed = try item(at: destination, relativePath: newRelative)
                try saveCatalog()
                return renamed
            } catch {
                try? fileManager.moveItem(at: destination, to: source)
                catalog = oldCatalog
                throw error
            }
        }
    }

    /// Gives a folder another name. What is in it keeps its import dates,
    /// lengths and resume points.
    @discardableResult
    public func renameFolder(at path: String, to newName: String) throws -> MediaRelocation {
        try serialized {
            try prepare()
            let source = try existingFolder(at: path)
            let destination = source.deletingLastPathComponent()
                .appendingPathComponent(try validatedName(newName), isDirectory: true)
            if source.path == destination.path { return MediaRelocation([:]) }
            guard !MediaFilename.isTooLong(destination) else { throw MediaLibraryError.nameTooLong }
            guard !entryExists(destination) else {
                throw MediaLibraryError.destinationExists(destination.lastPathComponent)
            }
            let newPath = try relativePath(of: destination)
            return try relocate([Relocation(source: source, destination: destination,
                                            from: path, to: newPath, item: nil)]).relocation
        }
    }

    /// All destinations are validated before moving anything. A failed move
    /// rolls back completed moves, preventing a partial selection from moving.
    @discardableResult
    public func move(items: [MediaItem], to folder: String?) throws -> [MediaItem] {
        try serialized {
            try prepare()
            let result = try moveSelection(folders: [], items: items, to: folder ?? "")
            return items.map { result.items[result.relocation.path(after: $0.relativePath)] ?? $0 }.uniquedByID()
        }
    }

    /// Moves a mixed selection of folders and files, all of it or nothing. A
    /// folder inside another selected folder, and a file inside a selected
    /// folder, go with that folder.
    @discardableResult
    public func move(folders folderPaths: [String], items: [MediaItem], to folder: String?) throws -> MediaRelocation {
        try serialized {
            try prepare()
            return try moveSelection(folders: folderPaths, items: items, to: folder ?? "").relocation
        }
    }

    /// Moves a selection into a folder made for it in `parent`. When it cannot
    /// be moved, there is no new folder either.
    @discardableResult
    public func move(folders folderPaths: [String], items: [MediaItem],
                     toNewFolder name: String, in parent: String?) throws -> MediaRelocation {
        try serialized {
            let made = try createFolder(named: name, in: parent)
            do {
                return try moveSelection(folders: folderPaths, items: items, to: try relativePath(of: made)).relocation
            } catch {
                _ = removeEmptyDirectory(at: made)
                throw error
            }
        }
    }

    /// One folder or file on its way to another place in the library.
    private struct Relocation {
        let source: URL
        let destination: URL
        let from: String
        let to: String
        /// None for a folder.
        let item: MediaItem?
    }

    private func moveSelection(folders folderPaths: [String], items: [MediaItem], to folder: String) throws
        -> (relocation: MediaRelocation, items: [String: MediaItem]) {
        let destinationFolder = try resolvedPath(folder, allowRoot: true)
        try requireDirectory(destinationFolder)
        let folders = outermostFolders(of: folderPaths)
        // A folder can go neither into itself nor into one that goes with it.
        guard !folders.contains(where: { folder == $0 || folder.hasPrefix($0 + "/") }) else {
            throw MediaLibraryError.invalidPath
        }
        var planned: [Relocation] = []
        var taken = Set<String>()
        func plan(_ source: URL, from path: String, item: MediaItem?) throws {
            let destination = destinationFolder.appendingPathComponent(source.lastPathComponent, isDirectory: item == nil)
            if source.path == destination.path { return }
            let newPath = try relativePath(of: destination)
            guard !entryExists(destination), taken.insert(newPath).inserted else {
                throw MediaLibraryError.destinationExists(destination.lastPathComponent)
            }
            planned.append(Relocation(source: source, destination: destination, from: path, to: newPath, item: item))
        }
        for path in folders { try plan(try existingFolder(at: path), from: path, item: nil) }
        var seen = Set<String>()
        for original in items where seen.insert(original.relativePath).inserted {
            guard !folders.contains(where: { original.relativePath.hasPrefix($0 + "/") }) else { continue }
            try plan(try mutationURL(for: original), from: original.relativePath, item: original)
        }
        let result = try relocate(planned)
        pruneEmptyAncestors(startingAt: Array(Set(planned.map { $0.source.deletingLastPathComponent() })),
                            protecting: [destinationFolder.path])
        return result
    }

    /// Moves all of them or none. What the index knows about a file goes with
    /// it, whether it was moved itself or a folder it is in.
    private func relocate(_ moves: [Relocation]) throws -> (relocation: MediaRelocation, items: [String: MediaItem]) {
        let relocation = MediaRelocation(Dictionary(uniqueKeysWithValues: moves.map { ($0.from, $0.to) }))
        guard !moves.isEmpty else { return (relocation, [:]) }
        let oldCatalog = catalog ?? [:]
        var followed: [String: Record] = [:]
        var records = oldCatalog
        for move in moves { records.removeValue(forKey: move.to) }
        for (path, record) in oldCatalog {
            let newPath = relocation.path(after: path)
            guard newPath != path else { continue }
            followed[newPath] = record
            records.removeValue(forKey: path)
        }
        // A folder goes to any depth the system allows it to have. The files in
        // it could then not be opened any more.
        if let longest = followed.keys.max(by: { $0.utf8.count < $1.utf8.count }),
           MediaFilename.isTooLong(rootURL.appendingPathComponent(longest, isDirectory: false)) {
            throw MediaLibraryError.nameTooLong
        }
        records.merge(followed) { _, moved in moved }

        var completed: [Relocation] = []
        do {
            for move in moves {
                try fileManager.moveItem(at: move.source, to: move.destination)
                completed.append(move)
                if let item = move.item { try verifyVersion(of: item, at: move.destination) }
            }
            catalog = records
            var items: [String: MediaItem] = [:]
            for move in moves where move.item != nil {
                items[move.to] = try item(at: move.destination, relativePath: move.to)
            }
            try saveCatalog()
            return (relocation, items)
        } catch {
            for move in completed.reversed() { try? fileManager.moveItem(at: move.destination, to: move.source) }
            catalog = oldCatalog
            throw error
        }
    }

    /// Moves the selection into a hidden staging directory before committing
    /// its removal. Files are recoverable if a filesystem move fails mid-batch.
    public func delete(items: [MediaItem]) throws {
        try delete(folders: [], items: items)
    }

    public func deleteFolder(at path: String) throws {
        try delete(folders: [path], items: [])
    }

    /// Slot names are derived from the position in this list. Original paths
    /// and the affected index records are durable before the first file moves.
    private struct DeleteJournal: Codable {
        let version: Int
        var paths: [String]
        var records: [String: Record]
    }

    /// Removes a mixed selection of folders and files as one operation. The
    /// whole selection is validated first and every entry is staged before the
    /// index is committed, so a failure restores all of it. A folder inside
    /// another selected folder, and a file inside a selected folder, leave with
    /// that folder. Ancestors that become empty are removed afterwards, as with
    /// `delete(items:)` and `deleteFolder(at:)`.
    public func delete(folders folderPaths: [String], items: [MediaItem]) throws {
        try serialized {
            try prepare()
            let outermost = outermostFolders(of: folderPaths)
            func isInsideSelectedFolder(_ relativePath: String) -> Bool {
                outermost.contains { relativePath.hasPrefix($0 + "/") }
            }
            let folders = try outermost.map { try existingFolder(at: $0) }
            var seen = Set<String>()
            let files = try items
                .filter { seen.insert($0.relativePath).inserted && !isInsideSelectedFolder($0.relativePath) }
                .map { (item: $0, url: try mutationURL(for: $0)) }
            guard !folders.isEmpty || !files.isEmpty else { return }

            let id = UUID().uuidString
            let staging = rootURL.appendingPathComponent(".playit-delete-" + id, isDirectory: true)
            let purge = rootURL.appendingPathComponent(".playit-purge-" + id, isDirectory: true)
            let oldCatalog = catalog ?? [:]
            let sources = folders + files.map(\.url)
            let paths = try sources.map { try relativePath(of: $0) }
            let deletedFiles = Set(files.map { $0.item.relativePath })
            let records = oldCatalog.filter { deletedFiles.contains($0.key) || isInsideSelectedFolder($0.key) }
            let journal = DeleteJournal(version: 1, paths: paths, records: records)
            let data = try JSONEncoder().encode(journal)
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
            var indexWritten = false
            do {
                try data.write(to: staging.appendingPathComponent("journal.json"), options: .atomic)
                for (slot, source) in sources.enumerated() {
                    let staged = staging.appendingPathComponent(String(slot))
                    try fileManager.moveItem(at: source, to: staged)
                    // Another app can replace a path while a large batch is being
                    // prepared. Verify the staged file before committing deletion.
                    if slot >= folders.count {
                        try verifyVersion(of: files[slot - folders.count].item, at: staged)
                    }
                }
                for path in records.keys { catalog?.removeValue(forKey: path) }
                try saveCatalog()
                indexWritten = true
                // The rename on this volume is the commit point. Even if purging
                // stops halfway through, the directory name still records the decision.
                try fileManager.moveItem(at: staging, to: purge)
            } catch {
                catalog = oldCatalog
                if restoreFiles(journal, from: staging), !indexWritten || (try? saveCatalog()) != nil {
                    discardRestoredJournal(in: staging)
                }
                throw error
            }
            try? fileManager.removeItem(at: purge)
            pruneEmptyAncestors(startingAt: sources.map { $0.deletingLastPathComponent() })
        }
    }

    /// Removes old empty folder trees, returning only directories actually
    /// removed, with children preceding their parents. Call once on app startup;
    /// scans and folder creation deliberately leave new empty folders usable.
    /// Hidden/internal directories and symbolic links are never traversed.
    /// Unreadable or undeletable subtrees are retained without failing the pass.
    public func cleanupEmptyFolders() throws -> [String] {
        try serialized {
            try prepare()
            // Among thousands of files there are few folders, and only these count.
            func folders(in directory: URL) throws -> [URL] {
                let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey]
                return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys)
                    .filter { (try? $0.resourceValues(forKeys: Set(keys)))?.isDirectory == true }
                    .sorted { $0.path > $1.path }
            }
            var stack = try folders(in: rootURL).map { (url: $0, visited: false) }
            var removed: [String] = []
            while let entry = stack.popLast() {
                guard let path = emptyFolderCandidatePath(entry.url) else { continue }
                if entry.visited {
                    if removeEmptyDirectory(at: entry.url) { removed.append(path) }
                    continue
                }
                guard let subfolders = try? folders(in: entry.url) else { continue }
                stack.append((entry.url, true))
                stack.append(contentsOf: subfolders.map { ($0, false) })
            }
            return removed
        }
    }

    /// Returns immediate subfolders; counts include all their descendants.
    public func folders(in folder: String? = nil) throws -> [MediaFolder] {
        try folderIndex(containing: folder).children(in: folder)
    }

    /// The library's folders. Throws when `folder` is not one of them.
    public func folderIndex(containing folder: String? = nil) throws -> MediaFolderIndex {
        try serialized {
            try prepare()
            try requireDirectory(try resolvedPath(folder ?? "", allowRoot: true))
            return try scanLocked(includeItems: false).folders
        }
    }

    /// A file already under Documents should be opened in place. Resolve the
    /// same system aliases (e.g. /var and /private/var) as the library root.
    public func openedMediaPath(for url: URL) throws -> String? {
        try serialized {
            guard url.isFileURL else { throw MediaLibraryError.invalidPath }
            let canonical = url.standardizedFileURL.resolvingSymlinksInPath()
            guard canonical.path.hasPrefix(rootURL.path + "/") else { return nil }
            return try relativePath(of: canonical)
        }
    }

    /// Invalid externally-constructed items resolve to a non-existing, hidden
    /// sentinel inside the library, never an arbitrary external filesystem URL.
    public func url(for item: MediaItem) -> URL {
        serialized {
            (try? resolvedPath(item.relativePath, allowRoot: false))
                ?? rootURL.appendingPathComponent(".invalid-media-item")
        }
    }

    /// Caches optional metadata obtained from the platform's actual decoder.
    /// A later size/modification-time change automatically invalidates it.
    public func setMetadata(
        for original: MediaItem,
        duration: Double?,
        pixelWidth: Int?,
        pixelHeight: Int?
    ) throws {
        try serialized {
            try prepare()
            guard try recordMetadataLocked(for: original, duration: duration,
                                           pixelWidth: pixelWidth, pixelHeight: pixelHeight) else { return }
            try saveCatalog()
        }
    }

    /// Caches decoder metadata for many files with a single index write, using
    /// each item's own duration and pixel size. A large import otherwise
    /// rewrites the whole index once per file. Files that were replaced or
    /// removed after they were read are skipped rather than failing the batch.
    public func setMetadata(_ items: [MediaItem]) throws {
        try serialized {
            try prepare()
            var changed = false
            for original in items {
                let recorded = try? recordMetadataLocked(for: original, duration: original.duration,
                                                         pixelWidth: original.pixelWidth,
                                                         pixelHeight: original.pixelHeight)
                if recorded == true { changed = true }
            }
            if changed { try saveCatalog() }
        }
    }

    /// Updates one catalog record without saving. Returns false when the file
    /// no longer matches the version the decoder read.
    private func recordMetadataLocked(
        for original: MediaItem,
        duration: Double?,
        pixelWidth: Int?,
        pixelHeight: Int?
    ) throws -> Bool {
        let source = try existingMediaURL(for: original)
        let current = try item(at: source, relativePath: original.relativePath)
        // The decoder may have been reading while USB replaced the file.
        // Never attach results from an old version to a new fingerprint.
        guard current.matchesVersion(of: original) else { return false }
        var record = catalog?[original.relativePath] ?? Record(importedAt: current.importedAt)
        record.duration = duration.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        record.pixelWidth = pixelWidth.flatMap { $0 > 0 ? $0 : nil }
        record.pixelHeight = pixelHeight.flatMap { $0 > 0 ? $0 : nil }
        record.metadataVersion = Self.metadataVersion
        record.byteCount = current.byteCount
        record.modifiedAt = current.modifiedAt
        catalog?[original.relativePath] = record
        return true
    }

    /// Remembers where playback stopped. A nil position forgets it, for example
    /// after the video was watched to the end. Replaced files are never updated.
    public func setPlaybackPosition(for original: MediaItem, position: Double?, playedAt: Date = Date()) throws {
        try serialized {
            try prepare()
            let source = try existingMediaURL(for: original)
            let current = try item(at: source, relativePath: original.relativePath)
            guard current.matchesVersion(of: original) else { return }
            var record = catalog?[original.relativePath] ?? Record(importedAt: current.importedAt)
            record.playbackPosition = position.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
            record.lastPlayedAt = playedAt
            record.byteCount = current.byteCount
            record.modifiedAt = current.modifiedAt
            catalog?[original.relativePath] = record
            try saveCatalog()
        }
    }

    private func serialized<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    private func prepare() throws {
        guard rootURL.isFileURL else { throw MediaLibraryError.invalidPath }
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        try requireDirectory(rootURL)
        if catalog == nil {
            let index = rootURL.appendingPathComponent(indexFilename)
            // The catalog is a regenerable cache. A corrupt cache never hides
            // otherwise valid media files from the user.
            catalog = (try? Data(contentsOf: index)).flatMap {
                try? JSONDecoder().decode([String: Record].self, from: $0)
            } ?? [:]
            recoverDeletions()
            removeInterruptedImports()
        }
    }

    /// Copies cut off when the app was closed. Their originals are untouched.
    private func removeInterruptedImports() {
        let names = (try? fileManager.contentsOfDirectory(atPath: rootURL.path)) ?? []
        for name in names where name.hasPrefix(Self.importPrefix)
            && UUID(uuidString: String(name.dropFirst(Self.importPrefix.count))) != nil {
            try? fileManager.removeItem(at: rootURL.appendingPathComponent(name))
        }
    }

    private func scanLocked(includeItems: Bool) throws -> (items: [MediaItem], folders: MediaFolderIndex) {
        var enumerationError: Error?
        guard let enumerator = fileManager.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles],
            errorHandler: { url, error in
                if url.standardizedFileURL == self.rootURL { enumerationError = error; return false }
                return true
            }
        ) else { throw MediaLibraryError.fileNotFound }

        var results: [MediaItem] = []
        var discovered = Set<String>()
        var folders = Set<String>()
        var created: [String: Date] = [:]
        var counts: [String: (videos: Int, images: Int)] = [:]
        // Each folder's path is checked once, and those of its files follow
        // from it: the enumerator enters no link, and a link among the files is
        // skipped below. Checking every file's whole path again took most of
        // the time, three seconds for 10,000 files.
        var checkedFolders: [String: String] = [:]
        func path(of entry: URL) throws -> String {
            let name = entry.lastPathComponent
            guard MediaFilename.isValid(name) else { throw MediaLibraryError.invalidPath }
            let folder = entry.deletingLastPathComponent()
            let parent: String
            if let checked = checkedFolders[folder.path] {
                parent = checked
            } else {
                parent = folder.standardizedFileURL.path == rootURL.path ? "" : try relativePath(of: folder)
                checkedFolders[folder.path] = parent
            }
            return parent.isEmpty ? name : parent + "/" + name
        }
        let previous = catalog
        for case let url as URL in enumerator {
            do {
                let values = try url.resourceValues(forKeys: resourceKeys)
                if values.isSymbolicLink == true || values.isHidden == true || url.lastPathComponent.hasPrefix(".") {
                    enumerator.skipDescendants()
                    continue
                }
                if values.isDirectory == true {
                    let folder = try path(of: url)
                    folders.insert(folder)
                    created[folder] = values.creationDate
                    continue
                }
                guard values.isRegularFile == true,
                      let kind = MediaKind.classify(fileExtension: url.pathExtension)
                else { continue }
                let relative = try path(of: url)
                if includeItems {
                    results.append(try item(at: url, relativePath: relative, kind: kind, values: values))
                    discovered.insert(relative)
                }
                let parent = parentPath(of: relative)
                switch kind {
                case .video: counts[parent, default: (0, 0)].videos += 1
                case .image: counts[parent, default: (0, 0)].images += 1
                }
            } catch {
                // Files can disappear or be replaced during a Finder transfer.
                // One unavailable item must not blank the entire media library.
                continue
            }
        }
        if let enumerationError { throw enumerationError }
        if includeItems {
            catalog = catalog?.filter { discovered.contains($0.key) }
            if previous != catalog || hasPendingImports { try? saveCatalog() }
            results.sort { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        }
        return (results, MediaFolderIndex(paths: folders, created: created, directCounts: counts))
    }

    /// When a file came into its folder. Finder and the Files app put files into
    /// the library too, and a copy keeps the day on which the original was made.
    private func arrival(of url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
    }

    /// `values` are the file's `resourceKeys`, where they have just been read.
    private func item(at url: URL, relativePath: String, kind: MediaKind? = nil,
                      values known: URLResourceValues? = nil) throws -> MediaItem {
        let values = try known ?? url.resourceValues(forKeys: resourceKeys)
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let actualKind = kind ?? MediaKind.classify(fileExtension: url.pathExtension)
        else { throw MediaLibraryError.unsupportedFile }
        let modifiedAt = values.contentModificationDate ?? Date.distantPast
        let size = Int64(values.fileSize ?? 0)
        let number = fileNumber(at: url)
        var record = catalog?[relativePath]
            ?? Record(importedAt: [values.creationDate, arrival(of: url)].compactMap { $0 }.max() ?? modifiedAt)
        if let previousSize = record.byteCount, let previousModified = record.modifiedAt,
           previousSize != size || previousModified != modifiedAt ||
            (record.fileNumber != nil && record.fileNumber != number) {
            record.duration = nil
            record.pixelWidth = nil
            record.pixelHeight = nil
            // A replaced file is a different video; its old resume point is meaningless.
            record.playbackPosition = nil
            record.lastPlayedAt = nil
        }
        if actualKind == .image, (record.metadataVersion ?? 1) < Self.metadataVersion {
            record.pixelWidth = nil
            record.pixelHeight = nil
        }
        record.fileNumber = number
        record.byteCount = size
        record.modifiedAt = modifiedAt
        catalog?[relativePath] = record
        return MediaItem(
            relativePath: relativePath,
            filename: url.lastPathComponent,
            kind: actualKind,
            byteCount: size,
            importedAt: record.importedAt,
            modifiedAt: modifiedAt,
            duration: record.duration,
            pixelWidth: record.pixelWidth,
            pixelHeight: record.pixelHeight,
            playbackPosition: record.playbackPosition,
            lastPlayedAt: record.lastPlayedAt,
            fileNumber: number
        )
    }

    private func fileNumber(at url: URL) -> UInt64? {
        var info = stat()
        return url.withUnsafeFileSystemRepresentation { path in
            guard let path, lstat(path, &info) == 0 else { return nil }
            return UInt64(info.st_ino)
        }
    }

    private func mutationURL(for original: MediaItem) throws -> URL {
        let url = try existingMediaURL(for: original)
        try verifyVersion(of: original, at: url)
        return url
    }

    private func verifyVersion(of original: MediaItem, at url: URL) throws {
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        guard Int64(values.fileSize ?? -1) == original.byteCount,
              values.contentModificationDate == original.modifiedAt,
              original.fileNumber == nil || fileNumber(at: url) == original.fileNumber
        else { throw MediaLibraryError.fileChanged }
    }

    private func existingMediaURL(for item: MediaItem) throws -> URL {
        let url = try resolvedPath(item.relativePath, allowRoot: false)
        guard entryExists(url) else { throw MediaLibraryError.fileNotFound }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              MediaKind.classify(fileExtension: url.pathExtension) != nil
        else { throw MediaLibraryError.unsupportedFile }
        return url
    }

    private func existingFolder(at path: String) throws -> URL {
        let url = try resolvedPath(path, allowRoot: false)
        guard entryExists(url) else { throw MediaLibraryError.fileNotFound }
        try requireDirectory(url)
        return url
    }

    /// The folders of a selection that are in no other one of it.
    private func outermostFolders(of paths: [String]) -> [String] {
        let selected = Set(paths)
        return selected.filter { path in !selected.contains { path.hasPrefix($0 + "/") } }.sorted()
    }

    private func saveCatalog() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(catalog ?? [:])
        try data.write(to: rootURL.appendingPathComponent(indexFilename), options: .atomic)
        hasPendingImports = false
    }

    /// Idempotent after an interruption midway through rollback. A newly
    /// created file at the original location is never overwritten.
    private func restoreFiles(_ journal: DeleteJournal, from staging: URL) -> Bool {
        var restored = true
        for (slot, path) in journal.paths.enumerated().reversed() {
            let staged = staging.appendingPathComponent(String(slot))
            guard entryExists(staged) else { continue }
            do {
                let destination = try resolvedPath(path, allowRoot: false)
                guard !entryExists(destination) else { restored = false; continue }
                let parent = destination.deletingLastPathComponent()
                try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
                try requireDirectory(parent)
                // Never restore a link as a user-visible staged root.
                let values = try staged.resourceValues(forKeys: [.isSymbolicLinkKey])
                guard values.isSymbolicLink != true else { restored = false; continue }
                try fileManager.moveItem(at: staged, to: destination)
            } catch { restored = false }
        }
        return restored
    }

    private func discardRestoredJournal(in directory: URL) {
        // Never recursively remove unexpected entries in an uncommitted transaction.
        let names = try? fileManager.contentsOfDirectory(atPath: directory.path)
        guard let names, names.allSatisfy({ $0 == "journal.json" }) else { return }
        if !names.isEmpty { try? fileManager.removeItem(at: directory.appendingPathComponent("journal.json")) }
        _ = removeEmptyDirectory(at: directory)
    }

    /// When another file has taken the original name, recover both. Persist the
    /// revised slot and record paths before moving, so a second interruption
    /// cannot produce a duplicate or attach a resume point to the replacement.
    private func recoverableJournal(_ original: DeleteJournal, in directory: URL) throws -> DeleteJournal {
        var result = original
        var reserved = Set(original.paths)
        for (slot, path) in original.paths.enumerated() {
            guard entryExists(directory.appendingPathComponent(String(slot))) else { continue }
            let destination = try resolvedPath(path, allowRoot: false)
            guard entryExists(destination) else { continue }
            let alternate = uniqueDestination(name: destination.lastPathComponent,
                                              in: destination.deletingLastPathComponent(),
                                              excluding: reserved)
            let newPath = try relativePath(of: alternate)
            reserved.insert(newPath)
            result.paths[slot] = newPath
            for (key, record) in original.records where key == path || key.hasPrefix(path + "/") {
                result.records.removeValue(forKey: key)
                result.records[newPath + String(key.dropFirst(path.count))] = record
            }
        }
        if result.paths != original.paths {
            try JSONEncoder().encode(result).write(to: directory.appendingPathComponent("journal.json"), options: .atomic)
        }
        return result
    }

    private func recoverDeletions() {
        let deletePrefix = ".playit-delete-", purgePrefix = ".playit-purge-"
        let candidates = (try? fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
        for directory in candidates {
            let name = directory.lastPathComponent
            let prefix = name.hasPrefix(purgePrefix) ? purgePrefix : deletePrefix
            guard name.hasPrefix(prefix), UUID(uuidString: String(name.dropFirst(prefix.count))) != nil,
                  let values = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  values.isDirectory == true, values.isSymbolicLink != true else { continue }
            let marker = directory.appendingPathComponent(".committed")
            if prefix == purgePrefix || fileManager.fileExists(atPath: marker.path) {
                try? fileManager.removeItem(at: directory)
                continue
            }
            // Old builds did not record the original names. Keep those bytes intact.
            let manifest = directory.appendingPathComponent("journal.json")
            guard let info = try? manifest.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  info.isRegularFile == true, info.isSymbolicLink != true,
                  let data = try? Data(contentsOf: manifest),
                  let original = try? JSONDecoder().decode(DeleteJournal.self, from: data),
                  original.version == 1,
                  let journal = try? recoverableJournal(original, in: directory),
                  restoreFiles(journal, from: directory) else { continue }
            // A crash between writing the index and the commit rename must also
            // restore resume positions. Never overwrite newer catalog entries.
            for (path, record) in journal.records where catalog?[path] == nil {
                guard let url = try? resolvedPath(path, allowRoot: false),
                      let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                      record.byteCount == values.fileSize.map({ Int64($0) }),
                      record.modifiedAt == values.contentModificationDate else { continue }
                catalog?[path] = record
            }
            if (try? saveCatalog()) != nil { discardRestoredJournal(in: directory) }
        }
    }

    /// This is best-effort housekeeping after a committed mutation. Other
    /// files, including hidden and unsupported entries, keep a folder alive.
    @discardableResult
    private func pruneEmptyAncestors(startingAt directories: [URL], protecting protectedPaths: Set<String> = []) -> [String] {
        var removed: [String] = []
        for initial in directories {
            var directory = initial
            while directory.standardizedFileURL.path != rootURL.path {
                guard !protectedPaths.contains(directory.path),
                      let path = emptyFolderCandidatePath(directory),
                      removeEmptyDirectory(at: directory) else { break }
                removed.append(path)
                directory.deleteLastPathComponent()
            }
        }
        return removed
    }

    private func emptyFolderCandidatePath(_ url: URL) -> String? {
        // Its path last: checking it takes longest, and most entries are files.
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isHiddenKey]),
              values.isDirectory == true, values.isSymbolicLink != true,
              values.isHidden != true, !url.lastPathComponent.hasPrefix(".") else { return nil }
        return try? relativePath(of: url)
    }

    private func removeEmptyDirectory(at url: URL) -> Bool {
        // Unlike FileManager.removeItem, rmdir cannot recursively delete a file
        // that arrives between checking a directory and removing it. The OS
        // atomically refuses any nonempty directory, including hidden entries.
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return rmdir(path) == 0
        }
    }

    private func resolvedPath(_ relativePath: String, allowRoot: Bool) throws -> URL {
        if relativePath.isEmpty {
            guard allowRoot else { throw MediaLibraryError.invalidPath }
            return rootURL
        }
        let components = relativePath.unicodeScalars
            .split(separator: "/", omittingEmptySubsequences: false).map { String($0) }
        // Length is left to the file system: a file it holds must not be
        // missing from the library because of its long name.
        guard components.allSatisfy(MediaFilename.isValid) else { throw MediaLibraryError.invalidPath }
        let candidate = rootURL.appendingPathComponent(relativePath).standardizedFileURL
        let canonical = candidate.resolvingSymlinksInPath()
        guard canonical.path.hasPrefix(rootURL.path + "/"), canonical.path == candidate.path else {
            throw MediaLibraryError.invalidPath
        }
        // Also reject symlinks that point back inside the library.
        var ancestor = rootURL
        for component in components {
            ancestor.appendPathComponent(component)
            if let values = try? ancestor.resourceValues(forKeys: [.isSymbolicLinkKey]), values.isSymbolicLink == true {
                throw MediaLibraryError.invalidPath
            }
        }
        return candidate
    }

    private func relativePath(of url: URL) throws -> String {
        let path = url.standardizedFileURL.path
        let prefix = rootURL.path + "/"
        guard path.hasPrefix(prefix) else { throw MediaLibraryError.invalidPath }
        let relative = String(path.dropFirst(prefix.count))
        _ = try resolvedPath(relative, allowRoot: false)
        return relative
    }

    private func validatedName(_ name: String) throws -> String {
        guard let name = MediaFilename.validated(name) else { throw MediaLibraryError.invalidName }
        return name
    }

    private func requireDirectory(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw MediaLibraryError.invalidPath }
    }

    private func entryExists(_ url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path) || (try? fileManager.attributesOfItem(atPath: url.path)) != nil
    }

    private func uniqueDestination(name: String, in directory: URL, excluding reserved: Set<String>) -> URL {
        let rootPrefix = rootURL.path.count + 1
        var number = 1
        while true {
            let candidate = MediaFilename.destination(for: name, number: number, in: directory)
            if !entryExists(candidate), !reserved.contains(String(candidate.path.dropFirst(rootPrefix))) { return candidate }
            number += 1
        }
    }

    private func ensureFreeSpace(byteCount: Int64) throws {
        if let available = StorageCapacity.available(at: rootURL), available < byteCount {
            throw MediaLibraryError.insufficientSpace
        }
    }
}

private extension Array where Element == MediaItem {
    func uniquedByID() -> [MediaItem] {
        var seen = Set<String>()
        return filter { seen.insert($0.id).inserted }
    }
}
