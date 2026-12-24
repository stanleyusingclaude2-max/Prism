import Foundation
import XCTest
@testable import PlayitCore

/// Folders that get another name or another place, alone or with files.
final class FolderChangesTests: XCTestCase {
    private var fixture: URL!
    private var root: URL!
    private var repository: MediaLibraryRepository!

    override func setUpWithError() throws {
        fixture = FileManager.default.temporaryDirectory.appendingPathComponent("folder-tests-" + UUID().uuidString)
        root = fixture.appendingPathComponent("Library")
        try FileManager.default.createDirectory(at: fixture, withIntermediateDirectories: true)
        repository = MediaLibraryRepository(rootURL: root)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: fixture)
    }

    @discardableResult
    private func add(_ name: String, to folder: String? = nil) throws -> MediaItem {
        let source = fixture.appendingPathComponent(name)
        try Data(name.utf8).write(to: source)
        return try repository.importFile(from: source, into: folder)
    }

    private func makeFolders(_ paths: String...) throws {
        for path in paths {
            let parent = parentPath(of: path)
            _ = try repository.createFolder(named: parent.isEmpty ? path : String(path.dropFirst(parent.count + 1)), in: parent)
        }
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
    }

    /// As when the phone is full: the index cannot be written.
    private func blockIndex() throws {
        let index = root.appendingPathComponent(".playit-index.json")
        try? FileManager.default.removeItem(at: index)
        try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
    }

    /// It decides where the folder stands in the order of the imports.
    func testAFolderKeepsTheTimeItWasMade() throws {
        #if canImport(Darwin)
        let start = Date()
        try makeFolders("旅行", "旅行/海边", "目标")
        func made(_ path: String) throws -> Date? { try repository.folderIndex().all.first { $0.path == path }?.createdAt }
        let trip = try XCTUnwrap(try made("旅行")), beach = try XCTUnwrap(try made("旅行/海边"))
        XCTAssertEqual(trip.timeIntervalSince(start), 0, accuracy: 60)
        XCTAssertLessThan(trip, beach)
        try add("a.mp4", to: "旅行")
        try add("b.mp4", to: "旅行/海边")
        try repository.renameFolder(at: "旅行", to: "夏天")
        try repository.move(folders: ["夏天/海边"], items: [], to: "目标")
        XCTAssertEqual(try made("夏天"), trip)
        XCTAssertEqual(try made("目标/海边"), beach)
        XCTAssertEqual(try repository.scanSnapshot().folders, try repository.folderIndex())
        #else
        throw XCTSkip("Foundation on Linux has the time of the last change instead.")
        #endif
    }

    /// As when Finder or the Files app copies into the library. Up to 0.3.16 its
    /// import time was the day on which the original was made.
    func testAFileFromOutsideWasImportedWhenItCame() throws {
        #if canImport(Darwin)
        let source = fixture.appendingPathComponent("old.mp4"), start = Date()
        let old = Date(timeIntervalSince1970: 1_400_000_000)
        try Data([1]).write(to: source)
        try FileManager.default.setAttributes([.creationDate: old, .modificationDate: old], ofItemAtPath: source.path)
        try makeFolders("旅行")
        let copy = root.appendingPathComponent("旅行/old.mp4")
        try FileManager.default.copyItem(at: source, to: copy)
        XCTAssertEqual(try copy.resourceValues(forKeys: [.creationDateKey]).creationDate, old)
        let item = try XCTUnwrap(repository.scan().first)
        XCTAssertEqual(item.importedAt.timeIntervalSince(start), 0, accuracy: 60)
        XCTAssertEqual(item.modifiedAt, old)
        // It keeps the time from then on, under another name too.
        try repository.renameFolder(at: "旅行", to: "夏天")
        XCTAssertEqual(try repository.scan().map(\.importedAt), [item.importedAt])
        #else
        throw XCTSkip("Foundation on Linux does not know when a file came into its folder.")
        #endif
    }

    // MARK: Renaming

    func testRenamedFolderKeepsWhatTheLibraryKnowsAboutItsFiles() throws {
        try makeFolders("旅行", "旅行/海边", "旅行社")
        let top = try add("top.mp4", to: "旅行")
        let nested = try add("nested.mp4", to: "旅行/海边")
        let neighbour = try add("other.mp4", to: "旅行社")
        try repository.setMetadata(for: nested, duration: 40, pixelWidth: 1920, pixelHeight: 1080)
        let playedAt = Date(timeIntervalSince1970: 1_700_000_000)
        try repository.setPlaybackPosition(for: nested, position: 21, playedAt: playedAt)

        let relocation = try repository.renameFolder(at: "旅行", to: " 2026 夏天 ")

        XCTAssertEqual(relocation.path(after: "旅行"), "2026 夏天")
        XCTAssertEqual(relocation.path(after: "旅行/海边/nested.mp4"), "2026 夏天/海边/nested.mp4")
        XCTAssertEqual(relocation.path(after: "旅行社/other.mp4"), "旅行社/other.mp4")
        XCTAssertEqual(relocation.sources, ["旅行"])
        XCTAssertFalse(exists("旅行"))
        // What is known survives, in this session and in the next one.
        for library in [repository!, MediaLibraryRepository(rootURL: root)] {
            let items = Dictionary(uniqueKeysWithValues: try library.scan().map { ($0.id, $0) })
            XCTAssertEqual(Set(items.keys), ["2026 夏天/top.mp4", "2026 夏天/海边/nested.mp4", neighbour.id])
            let moved = try XCTUnwrap(items["2026 夏天/海边/nested.mp4"])
            XCTAssertEqual(moved.duration, 40)
            XCTAssertEqual(moved.pixelWidth, 1920)
            XCTAssertEqual(moved.playbackPosition, 21)
            XCTAssertEqual(moved.lastPlayedAt, playedAt)
            XCTAssertEqual(moved.fileNumber, nested.fileNumber)
            XCTAssertEqual(moved.importedAt.timeIntervalSince1970, nested.importedAt.timeIntervalSince1970, accuracy: 0.001)
            XCTAssertEqual(try XCTUnwrap(items["2026 夏天/top.mp4"]).importedAt.timeIntervalSince1970,
                           top.importedAt.timeIntervalSince1970, accuracy: 0.001)
        }
        XCTAssertEqual(try repository.folders().map(\.path).sorted(), ["2026 夏天", "旅行社"].sorted())
    }

    func testRenameOfAFolderInAFolderStaysThere() throws {
        try makeFolders("旅行", "旅行/海边")
        try add("a.mp4", to: "旅行/海边")
        let relocation = try repository.renameFolder(at: "旅行/海边", to: "山里")
        XCTAssertEqual(relocation.path(after: "旅行/海边"), "旅行/山里")
        XCTAssertEqual(try repository.scan().map(\.id), ["旅行/山里/a.mp4"])
        XCTAssertEqual(try repository.folders(in: "旅行").map(\.name), ["山里"])
    }

    func testAnEmptyFolderCanBeRenamedAndStays() throws {
        try makeFolders("空")
        try repository.renameFolder(at: "空", to: "还是空")
        XCTAssertEqual(try repository.folders().map(\.path), ["还是空"])
    }

    func testRenameRefusesNamesThatCannotBeUsed() throws {
        try makeFolders("旅行", "工作")
        let item = try add("a.mp4", to: "旅行")
        try add("b.mp4", to: "工作")
        for name in ["", "  ", ".hidden", "a/b", "a\\b", "..", "a\nb"] {
            XCTAssertThrowsError(try repository.renameFolder(at: "旅行", to: name), name) {
                XCTAssertEqual($0 as? MediaLibraryError, .invalidName, name)
            }
        }
        XCTAssertThrowsError(try repository.renameFolder(at: "旅行", to: "工作")) {
            XCTAssertEqual($0 as? MediaLibraryError, .destinationExists("工作"))
        }
        XCTAssertThrowsError(try repository.renameFolder(at: "旅行", to: String(repeating: "名", count: 300))) {
            XCTAssertEqual($0 as? MediaLibraryError, .nameTooLong)
        }
        // Not a folder of the library.
        for path in ["", "..", "../Sources", "missing", item.relativePath, ".playit-index.json"] {
            XCTAssertThrowsError(try repository.renameFolder(at: path, to: "新"), path)
        }
        XCTAssertTrue(try repository.renameFolder(at: "旅行", to: "旅行").isEmpty)
        XCTAssertEqual(Set(try repository.scan().map(\.id)), ["旅行/a.mp4", "工作/b.mp4"])
    }

    func testRenameIsTakenBackWhenTheIndexCannotBeWritten() throws {
        try makeFolders("旅行")
        let item = try add("a.mp4", to: "旅行")
        try repository.setPlaybackPosition(for: item, position: 9)
        try blockIndex()
        XCTAssertThrowsError(try repository.renameFolder(at: "旅行", to: "新"))
        XCTAssertTrue(exists("旅行/a.mp4"))
        XCTAssertFalse(exists("新"))
        XCTAssertEqual(try repository.scan().first?.playbackPosition, 9)
    }

    /// The folder itself could have the name, and none of the files in it could
    /// be opened again.
    func testRenameRefusesAPathThatWouldBeTooLongForTheFiles() throws {
        try makeFolders("a")
        var folder = "a"
        while true {
            let deeper = folder + "/" + String(repeating: "d", count: 60)
            guard !MediaFilename.isTooLong(root.appendingPathComponent(deeper + "/" + String(repeating: "x", count: 80))) else { break }
            try makeFolders(deeper)
            folder = deeper
        }
        let item = try add("deep.mp4", to: folder)
        let name = String(repeating: "n", count: 200)
        XCTAssertFalse(MediaFilename.isTooLong(root.appendingPathComponent(name)))
        XCTAssertThrowsError(try repository.renameFolder(at: "a", to: name)) {
            XCTAssertEqual($0 as? MediaLibraryError, .nameTooLong)
        }
        XCTAssertEqual(try repository.scan().map(\.id), [item.id])
        try repository.renameFolder(at: "a", to: "b")
        XCTAssertEqual(try repository.scan().map(\.id), ["b" + item.id.dropFirst()])
    }

    func testRenameNeverFollowsALink() throws {
        let outside = fixture.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        _ = try repository.scan()
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: outside)
        XCTAssertThrowsError(try repository.renameFolder(at: "link", to: "folder"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
        XCTAssertNotNil(try? FileManager.default.destinationOfSymbolicLink(atPath: root.appendingPathComponent("link").path))
    }

    // MARK: Moving

    func testFoldersAndFilesMoveTogether() throws {
        try makeFolders("来源", "来源/海边", "来源/海边/日出", "目标")
        let deep = try add("deep.mp4", to: "来源/海边/日出")
        let loose = try add("loose.jpg", to: "来源")
        try repository.setPlaybackPosition(for: deep, position: 5)

        // A folder in a selected folder and a file in one go with it.
        let relocation = try repository.move(folders: ["来源/海边", "来源/海边/日出"], items: [deep, loose, loose], to: "目标")

        XCTAssertEqual(relocation.sources, ["来源/loose.jpg", "来源/海边"].sorted())
        XCTAssertEqual(relocation.path(after: deep.id), "目标/海边/日出/deep.mp4")
        XCTAssertEqual(relocation.path(after: loose.id), "目标/loose.jpg")
        let items = Dictionary(uniqueKeysWithValues: try MediaLibraryRepository(rootURL: root).scan().map { ($0.id, $0) })
        XCTAssertEqual(Set(items.keys), ["目标/海边/日出/deep.mp4", "目标/loose.jpg"])
        XCTAssertEqual(items["目标/海边/日出/deep.mp4"]?.playbackPosition, 5)
        // Nothing is left in the folder they came from.
        XCTAssertFalse(exists("来源"))
    }

    func testFolderMovesToTheTopOfTheLibrary() throws {
        try makeFolders("旅行", "旅行/海边")
        try add("a.mp4", to: "旅行")
        try add("b.mp4", to: "旅行/海边")
        try repository.move(folders: ["旅行/海边"], items: [], to: nil)
        XCTAssertEqual(Set(try repository.scan().map(\.id)), ["旅行/a.mp4", "海边/b.mp4"])
        // Where it is already, nothing happens.
        XCTAssertTrue(try repository.move(folders: ["海边"], items: [], to: nil).isEmpty)
        XCTAssertTrue(exists("海边/b.mp4"))
    }

    func testAFolderNeverGoesIntoItself() throws {
        try makeFolders("旅行", "旅行/海边", "旅行2")
        let item = try add("a.mp4", to: "旅行/海边")
        for destination in ["旅行", "旅行/海边"] {
            XCTAssertThrowsError(try repository.move(folders: ["旅行"], items: [], to: destination), destination)
        }
        XCTAssertEqual(try repository.scan().map(\.id), [item.id])
        // One whose name only begins the same way is another folder.
        try repository.move(folders: ["旅行"], items: [], to: "旅行2")
        XCTAssertEqual(try repository.scan().map(\.id), ["旅行2/旅行/海边/a.mp4"])
    }

    func testATakenNameLeavesTheWholeSelectionWhereItIs() throws {
        try makeFolders("旅行", "工作", "目标", "目标/工作")
        let first = try add("a.mp4", to: "旅行")
        let second = try add("b.mp4", to: "工作")
        let loose = try add("c.mp4")
        XCTAssertThrowsError(try repository.move(folders: ["旅行", "工作"], items: [loose], to: "目标")) {
            XCTAssertEqual($0 as? MediaLibraryError, .destinationExists("工作"))
        }
        XCTAssertEqual(Set(try repository.scan().map(\.id)), [first.id, second.id, loose.id])
        XCTAssertFalse(exists("目标/旅行"))
        // Two of the selection with the same name are as much in each other's way.
        try makeFolders("旅行/同名", "工作/同名")
        XCTAssertThrowsError(try repository.move(folders: ["旅行/同名", "工作/同名"], items: [], to: "目标"))
        XCTAssertTrue(exists("旅行/同名") && exists("工作/同名"))
    }

    func testMovedFoldersComeBackWhenTheIndexCannotBeWritten() throws {
        try makeFolders("来源", "来源/海边", "目标")
        let nested = try add("a.mp4", to: "来源/海边")
        let loose = try add("b.mp4")
        try blockIndex()
        XCTAssertThrowsError(try repository.move(folders: ["来源/海边"], items: [loose], to: "目标"))
        XCTAssertEqual(Set(try repository.scan().map(\.id)), [nested.id, loose.id])
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("目标").path).isEmpty)
    }

    func testSelectionMovesIntoAFolderMadeForIt() throws {
        try makeFolders("旅行", "旅行/海边")
        let nested = try add("a.mp4", to: "旅行/海边")
        let loose = try add("b.mp4", to: "旅行")
        try add("c.mp4", to: "旅行")
        let relocation = try repository.move(folders: ["旅行/海边"], items: [loose], toNewFolder: "精选", in: "旅行")
        XCTAssertEqual(relocation.path(after: nested.id), "旅行/精选/海边/a.mp4")
        XCTAssertEqual(Set(try repository.scan().map(\.id)),
                       ["旅行/精选/海边/a.mp4", "旅行/精选/b.mp4", "旅行/c.mp4"])
    }

    /// The new folder is known with its counts before the library is read again.
    func testTheFolderMadeForAMoveIsKnownAtOnce() throws {
        try makeFolders("旅行", "旅行/海边", "旅行/海边/日出")
        let nested = try add("a.mp4", to: "旅行/海边")
        try add("a.jpg", to: "旅行/海边/日出")
        let loose = try add("b.jpg", to: "旅行")
        try add("c.mp4", to: "旅行")
        let before = try repository.folderIndex()
        // The file and the inner folder go along with the outer one.
        let folders = before.descendants(of: "旅行"), files = [loose, nested]
        XCTAssertEqual(folders.map(\.path).sorted(), ["旅行/海边", "旅行/海边/日出"])
        let relocation = try repository.move(folders: folders.map(\.path), items: files, toNewFolder: " 精选 ", in: "旅行")
        var made = try XCTUnwrap(relocation.destination(of: folders, files: files))
        let found = try repository.folderIndex().children(in: "旅行")
        // The time is the only thing that the disk knows better.
        made.createdAt = found.first?.createdAt
        XCTAssertEqual(found, [made])
        XCTAssertEqual([made.path, made.name], ["旅行/精选", "精选"])
        XCTAssertEqual([made.videoCount, made.imageCount, made.mediaCount], [1, 2, 3])

        let back = try repository.move(folders: [], items: [try XCTUnwrap(repository.scan().first { $0.filename == "b.jpg" })], to: nil)
        XCTAssertNil(back.destination(of: [], files: [loose]), "The library itself is no folder of its own.")
        XCTAssertNil(MediaRelocation().destination(of: [], files: []))
    }

    func testAMoveThatFailsLeavesNoNewFolder() throws {
        try makeFolders("精选")
        let item = try add("a.mp4")
        XCTAssertThrowsError(try repository.move(folders: [], items: [item], toNewFolder: "精选", in: nil)) {
            XCTAssertEqual($0 as? MediaLibraryError, .destinationExists("精选"))
        }
        XCTAssertTrue(exists("精选"))
        let gone = MediaItem(relativePath: "gone.mp4", kind: .video)
        XCTAssertThrowsError(try repository.move(folders: [], items: [item, gone], toNewFolder: "新的", in: nil))
        XCTAssertFalse(exists("新的"))
        XCTAssertEqual(try repository.scan().map(\.id), [item.id])
    }

    /// The folder in which a file was deleted outside the app, and whose name
    /// came back: the old entry of the index does not describe the new file.
    func testANameForANewFolderIsCheckedBeforeOneIsMade() throws {
        try makeFolders("旅行", "旅行/海边")
        try add("clip.mp4")
        XCTAssertEqual(try repository.placeForNewFolder(named: " 山里 ", in: "旅行").lastPathComponent, "山里")
        XCTAssertFalse(exists("旅行/山里"))
        XCTAssertNoThrow(try repository.placeForNewFolder(named: "海边"))
        let refused: [(name: String, folder: String?, error: MediaLibraryError)] = [
            ("海边", "旅行", .destinationExists("海边")), ("clip.mp4", nil, .destinationExists("clip.mp4")),
            ("  ", nil, .invalidName), (".hidden", nil, .invalidName), ("a/b", nil, .invalidName),
            (String(repeating: "名", count: 300), nil, .nameTooLong),
        ]
        for (name, folder, error) in refused {
            XCTAssertThrowsError(try repository.placeForNewFolder(named: name, in: folder), name) {
                XCTAssertEqual($0 as? MediaLibraryError, error, name)
            }
        }
    }

    func testAStaleEntryOfTheIndexGivesWay() throws {
        try makeFolders("旅行", "目标")
        let old = try add("a.mp4", to: "目标")
        try repository.setPlaybackPosition(for: old, position: 30)
        try FileManager.default.removeItem(at: root.appendingPathComponent(old.relativePath))
        let new = try add("a.mp4", to: "旅行")
        try repository.move(folders: [], items: [new], to: "目标")
        XCTAssertNil(try repository.scan().first?.playbackPosition)
    }

    // MARK: Paths

    func testItemsFollowTheirFolders() throws {
        let relocation = MediaRelocation(["旅行": "2026/夏天", "a.mp4": "夹/a.mp4"])
        let items = [MediaItem(relativePath: "旅行/海边/b.mp4", kind: .video, byteCount: 7, duration: 3, playbackPosition: 1, fileNumber: 9),
                     MediaItem(relativePath: "a.mp4", kind: .video), MediaItem(relativePath: "旅行社/c.jpg", kind: .image)]
        let followed = items.following(relocation)
        XCTAssertEqual(followed.map(\.id), ["2026/夏天/海边/b.mp4", "夹/a.mp4", "旅行社/c.jpg"])
        XCTAssertEqual(followed[0].filename, "b.mp4")
        XCTAssertEqual(followed[0].byteCount, 7)
        XCTAssertEqual(followed[0].duration, 3)
        XCTAssertEqual(followed[0].playbackPosition, 1)
        XCTAssertEqual(followed[0].fileNumber, 9)
        XCTAssertEqual(followed[2], items[2])
        XCTAssertEqual(items.following(MediaRelocation([:])), items)
    }

    func testTheFoldersFollowTooAndKeepTheirCounts() {
        let folders = [MediaFolder(path: "旅行", videoCount: 2, imageCount: 1, createdAt: Date(timeIntervalSince1970: 7)),
                       MediaFolder(path: "旅行/海边", videoCount: 1),
                       MediaFolder(path: "旅行社", imageCount: 4)]
        let followed = folders.following(MediaRelocation(["旅行": "2026/夏天"]))
        XCTAssertEqual(followed.map(\.path), ["2026/夏天", "2026/夏天/海边", "旅行社"])
        XCTAssertEqual(followed.map(\.name), ["夏天", "海边", "旅行社"])
        XCTAssertEqual(followed.map(\.mediaCount), [3, 1, 4])
        XCTAssertEqual(followed.map(\.createdAt), folders.map(\.createdAt))
        XCTAssertEqual(followed[2], folders[2])
    }

    func testWhatWasInADeletedFolderIsGoneWithIt() {
        let removal = MediaRemoval(files: ["a.mp4", "夹/b.jpg"], folders: ["旅行/海边"])
        func isGone(_ path: String) -> Bool { removal.includes(MediaItem(relativePath: path, kind: .video)) }
        XCTAssertTrue(["a.mp4", "夹/b.jpg", "旅行/海边/c.mp4", "旅行/海边/早上/d.mp4"].allSatisfy(isGone))
        XCTAssertFalse(["c.mp4", "夹/a.mp4", "夹/c.jpg", "旅行/c.mp4", "旅行/海边的人/c.mp4"].contains(where: isGone))
        XCTAssertTrue(["旅行/海边", "旅行/海边/早上"].allSatisfy(removal.includesFolder(at:)))
        XCTAssertFalse(["", "旅行", "海边", "旅行/海边的人", "夹"].contains(where: removal.includesFolder(at:)))
        XCTAssertFalse(removal.isEmpty)
        XCTAssertTrue(MediaRemoval().isEmpty)
        XCTAssertFalse(MediaRemoval().includesFolder(at: "旅行"))
    }

    func testFoldersOfAnUploadAreMadeOnceAndNeverOutsideTheLibrary() throws {
        _ = try repository.scan()
        XCTAssertEqual(try MediaFilename.folder(at: "", in: root), root)
        for _ in 0..<2 {
            let folder = try MediaFilename.folder(at: "旅行/第 1 天", in: root)
            XCTAssertEqual(folder.path, root.appendingPathComponent("旅行/第 1 天").path)
            XCTAssertTrue(exists("旅行/第 1 天"))
        }
        for path in ["..", "../Outside", "a/../b", "/a", "a/", "a//b", ".hidden", "a/.b", "a\\b", "a\n"] {
            XCTAssertThrowsError(try MediaFilename.folder(at: path, in: root), path)
        }
        // A file or a link of that name is in the way.
        try Data([1]).write(to: root.appendingPathComponent("file"))
        XCTAssertThrowsError(try MediaFilename.folder(at: "file", in: root))
        XCTAssertThrowsError(try MediaFilename.folder(at: "file/inside", in: root))
        let outside = fixture.appendingPathComponent("Outside")
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: outside)
        XCTAssertThrowsError(try MediaFilename.folder(at: "link", in: root))
        XCTAssertThrowsError(try MediaFilename.folder(at: "link/inside", in: root))
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: outside.path).isEmpty)
    }
}
