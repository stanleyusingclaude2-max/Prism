import Foundation
import XCTest
@testable import PlayitCore

/// Names files arrive with, and what a copy that takes long, fails or is cut
/// off leaves behind. The file system decides which names are too long, so the
/// tests expect the most from Apple's and only what must hold from the others.
final class LibraryImportTests: XCTestCase {
    private var fixture: URL!
    private var root: URL!
    private var repository: MediaLibraryRepository!

    override func setUpWithError() throws {
        fixture = FileManager.default.temporaryDirectory.appendingPathComponent("playit-import-" + UUID().uuidString)
        root = fixture.appendingPathComponent("Library")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        repository = MediaLibraryRepository(rootURL: root)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: fixture)
    }

    /// The name is passed separately, as a photo picker does, so a test can use
    /// one the file system itself would not take.
    private func source(bytes: [UInt8] = [1, 2, 3, 4]) throws -> URL {
        let url = fixture.appendingPathComponent(UUID().uuidString + ".tmp")
        try Data(bytes).write(to: url)
        return url
    }

    private func names(in folder: String = "") throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path)
    }

    private func leftovers() throws -> [String] {
        try names().filter { $0.hasPrefix(".playit-import-") }
    }

    // MARK: Names

    func testLongNamesAreKeptUpToTheFileSystemsLimit() throws {
        // 120 Chinese characters are 360 bytes: common for downloaded clips,
        // and refused until 0.3.12, which allowed 240 bytes.
        let stem = String(repeating: "海", count: 120)
        let input = try source()
        let first = try repository.importFile(from: input, named: stem + ".mp4")
        let second = try repository.importFile(from: input, named: stem + ".mp4")
        #if canImport(Darwin)
        XCTAssertEqual(first.filename, stem + ".mp4")
        XCTAssertEqual(second.filename, stem + " (2).mp4")
        #endif
        XCTAssertTrue(first.filename.hasPrefix(String(repeating: "海", count: 80)))
        XCTAssertTrue(second.filename.hasSuffix(" (2).mp4"))
        XCTAssertEqual(Set(try repository.scan().map(\.filename)), [first.filename, second.filename])
    }

    func testNamesBeyondTheLimitAreCutBeforeTheExtension() throws {
        _ = try repository.createFolder(named: "旅行")
        let input = try source()
        #if canImport(Darwin)
        // Apple's file system takes 255 characters whatever their bytes, 4 of
        // them for ".MOV" here. The system splits é into two and 한 into three
        // before it stores them, and the emoji is four characters joined up.
        let fitting = ["a": 251, "海": 251, "é": 125, "한": 83, "🏃‍♂️": 50]
        #endif
        for character in ["a", "海", "é", "한", "🏃‍♂️"] {
            let stem = String(repeating: character, count: 400)
            let first = try repository.importFile(from: input, named: stem + ".MOV", into: "旅行")
            let second = try repository.importFile(from: input, named: stem + ".MOV", into: "旅行")
            XCTAssertTrue(first.filename.hasSuffix(character + ".MOV"), first.filename)
            XCTAssertTrue(second.filename.hasSuffix(character + " (2).MOV"), second.filename)
            // As much of the name as fits: one more character is too long.
            let kept = first.displayTitle
            XCTAssertTrue(stem.hasPrefix(kept))
            let longer = root.appendingPathComponent("旅行").appendingPathComponent(kept + character + ".MOV")
            XCTAssertTrue(MediaFilename.isTooLong(longer), "\(kept.count) of “\(character)” kept")
            #if canImport(Darwin)
            XCTAssertGreaterThanOrEqual(kept.count, fitting[character]!, character)
            #endif
        }
        XCTAssertEqual(try repository.scan().count, 10)
    }

    /// What the file system calls too long when asked is what it refuses.
    func testLookupsAndNewFilesAgreeOnTheLimit() throws {
        for character in ["a", "海", "é", "한", "😀"] {
            for count in stride(from: 40, through: 300, by: 1) {
                let url = root.appendingPathComponent(String(repeating: character, count: count) + ".mp4")
                let tooLong = MediaFilename.isTooLong(url)
                let written = (try? Data([1]).write(to: url, options: .withoutOverwriting)) != nil
                XCTAssertEqual(written, !tooLong, "\(count) × \(character)")
                if tooLong || !written { break }
                try FileManager.default.removeItem(at: url)
            }
        }
    }

    func testFilesCopiedInWithLongNamesAppearInTheLibrary() throws {
        // As the Files app or a USB transfer does, without asking the library.
        #if canImport(Darwin)
        let count = 150
        #else
        let count = 80
        #endif
        let folder = String(repeating: "旅", count: count)
        let name = String(repeating: "海", count: count) + ".mp4"
        try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: false)
        try Data([1]).write(to: root.appendingPathComponent(folder).appendingPathComponent(name))
        let item = try XCTUnwrap(repository.scan().first)
        XCTAssertEqual(item.relativePath, folder + "/" + name)
        XCTAssertEqual(try repository.folders().map(\.videoCount), [1])
        XCTAssertEqual(try repository.rename(item: item, to: "短").filename, "短.mp4")
    }

    func testNewNamesThatAreTooLongAreRefusedWithTheirOwnReason() throws {
        let item = try repository.importFile(from: source(), named: "clip.mp4")
        let long = String(repeating: "海", count: 300)
        XCTAssertThrowsError(try repository.createFolder(named: long)) {
            XCTAssertEqual($0 as? MediaLibraryError, .nameTooLong)
        }
        XCTAssertThrowsError(try repository.rename(item: item, to: long)) {
            XCTAssertEqual($0 as? MediaLibraryError, .nameTooLong)
        }
        XCTAssertEqual(try repository.scan().map(\.filename), ["clip.mp4"])
        XCTAssertTrue(try repository.folders().isEmpty)
    }

    func testNamesWithJoinedEmojiAndWritingMarksAreAccepted() throws {
        // Zero-width joiners and non-joiners, direction marks and a soft hyphen.
        let stems = ["晨跑🏃‍♂️", "心动❤️‍🔥", "می‌خواهم", "क्‍ष", "\u{200E}clip", "co\u{AD}op"]
        for stem in stems {
            let folder = try repository.createFolder(named: stem).lastPathComponent
            XCTAssertEqual(try repository.importFile(from: source(), named: stem + ".mp4").filename, stem + ".mp4")
            XCTAssertEqual(try repository.importFile(from: source(), named: stem + ".mp4", into: folder).folderPath, stem)
        }
        let items = try repository.scan()
        XCTAssertEqual(items.count, stems.count * 2)
        XCTAssertEqual(Set(items.map(\.displayTitle)), Set(stems))
        XCTAssertEqual(Set(try repository.folders().map(\.path)), Set(stems))
        let renamed = try repository.rename(item: try XCTUnwrap(items.first { $0.folderPath.isEmpty }), to: "👨‍👩‍👧 合影")
        XCTAssertEqual(renamed.filename, "👨‍👩‍👧 合影.mp4")
    }

    func testNamesThatPointElsewhereOrHideAreStillRefused() throws {
        let input = try source()
        for name in ["", "  ", ".hidden", "..", "a/b", "/a", "a\\b", "a\nb", "a\0b", "a\u{7F}b", "a\u{85}b",
                     "..\u{2F}\u{301}escape", ".\u{301}hidden"] {
            XCTAssertNil(MediaFilename.validated(name), name.debugDescription)
            XCTAssertThrowsError(try repository.importFile(from: input, named: name + ".mp4"), name.debugDescription)
            XCTAssertThrowsError(try repository.createFolder(named: name), name.debugDescription)
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fixture.path).count, 2)
        XCTAssertTrue(try repository.scan().isEmpty)
        XCTAssertEqual(MediaFilename.validated(" 海边.mp4\n"), "海边.mp4")
        XCTAssertEqual(try repository.importFile(from: input, named: " 海边.mp4 ").filename, "海边.mp4")
    }

    // MARK: Copies

    /// A copy that stops halfway until the test lets it go on.
    private final class PausedCopy: @unchecked Sendable {
        let started = DispatchSemaphore(value: 0)
        let resume = DispatchSemaphore(value: 0)
        func callAsFunction(_ source: URL, _ target: URL) throws {
            let data = try Data(contentsOf: source)
            try data.prefix(data.count / 2).write(to: target)
            started.signal()
            resume.wait()
            try data.write(to: target)
        }
    }

    func testTheLibraryStaysUsableWhileAFileIsCopied() throws {
        _ = try repository.createFolder(named: "旅行")
        let old = try repository.importFile(from: source(), named: "old.mp4")
        let copy = PausedCopy()
        let busy = MediaLibraryRepository(rootURL: root) { try copy($0, $1) }
        let input = try source(bytes: [5, 6, 7, 8])
        let finished = expectation(description: "import")
        let imported = Received<MediaItem>()
        DispatchQueue.global().async {
            imported.value = Result { try busy.importFile(from: input, named: "big.mp4", into: "旅行") }
            finished.fulfill()
        }
        copy.started.wait()
        // Until 0.3.12 each of these waited for the copy to end, so a folder
        // opened meanwhile said that it was empty.
        XCTAssertEqual(try busy.folders().map(\.path), ["旅行"])
        XCTAssertEqual(try busy.scan().map(\.filename), ["old.mp4"], "Half a file must not appear.")
        XCTAssertEqual(try busy.rename(item: old, to: "new").filename, "new.mp4")
        try busy.setPlaybackPosition(for: try XCTUnwrap(busy.scan().first), position: 12)
        copy.resume.signal()
        wait(for: [finished], timeout: 10)
        let item = try XCTUnwrap(imported.value).get()
        XCTAssertEqual(item.relativePath, "旅行/big.mp4")
        XCTAssertEqual(try Data(contentsOf: busy.url(for: item)), Data([5, 6, 7, 8]))
        XCTAssertEqual(try busy.scan().count, 2)
        XCTAssertTrue(try leftovers().isEmpty)
    }

    func testAFolderEmptiedDuringACopyStillReceivesTheFile() throws {
        _ = try repository.createFolder(named: "旅行")
        _ = try repository.createFolder(named: "海边", in: "旅行")
        let only = try repository.importFile(from: source(), named: "only.mp4", into: "旅行/海边")
        let copy = PausedCopy()
        let busy = MediaLibraryRepository(rootURL: root) { try copy($0, $1) }
        let input = try source()
        let finished = expectation(description: "import")
        let imported = Received<MediaItem>()
        DispatchQueue.global().async {
            imported.value = Result { try busy.importFile(from: input, named: "next.mp4", into: "旅行/海边") }
            finished.fulfill()
        }
        copy.started.wait()
        try busy.delete(items: [only])
        XCTAssertTrue(try busy.folders().isEmpty)
        copy.resume.signal()
        wait(for: [finished], timeout: 10)
        XCTAssertEqual(try XCTUnwrap(imported.value).get().relativePath, "旅行/海边/next.mp4")
        XCTAssertEqual(try busy.scan().map(\.relativePath), ["旅行/海边/next.mp4"])
    }

    func testAFailedCopyLeavesNothingBehind() throws {
        let failing = MediaLibraryRepository(rootURL: root) { _, target in
            try Data([1]).write(to: target)
            throw CocoaError(.fileWriteOutOfSpace)
        }
        XCTAssertThrowsError(try failing.importFile(from: source(), named: "big.mp4")) {
            XCTAssertEqual($0 as? MediaLibraryError, .insufficientSpace)
        }
        XCTAssertTrue(try failing.scan().isEmpty)
        XCTAssertTrue(try leftovers().isEmpty)
    }

    func testCopiesCutOffByClosingTheAppAreRemovedAtTheNextLaunch() throws {
        let kept = try repository.importFile(from: source(), named: "kept.mp4")
        // What a closed app leaves, and two names that only look like it.
        for name in [".playit-import-" + UUID().uuidString, ".playit-import-notes", "playit-import-" + UUID().uuidString] {
            try Data([1, 2]).write(to: root.appendingPathComponent(name))
        }
        XCTAssertEqual(try repository.scan().map(\.id), [kept.id])
        let relaunched = MediaLibraryRepository(rootURL: root)
        XCTAssertEqual(try relaunched.scan().map(\.id), [kept.id])
        XCTAssertEqual(try names().filter { $0.contains("playit-import-") }.count, 2)
        XCTAssertEqual(try leftovers(), [".playit-import-notes"])
    }

    #if canImport(Darwin)
    /// Read-only files on a USB stick arrive locked, and a locked file cannot
    /// be renamed or deleted.
    func testLockedOriginalsArriveUnlocked() throws {
        let input = try source()
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: input.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: input.path) }
        let item = try repository.importFile(from: input, named: "locked.mp4")
        let renamed = try repository.rename(item: item, to: "unlocked")
        try repository.delete(items: [renamed])
        XCTAssertTrue(try repository.scan().isEmpty)
        XCTAssertTrue(try leftovers().isEmpty)
        let original = try FileManager.default.attributesOfItem(atPath: input.path)
        XCTAssertEqual(original[.immutable] as? Bool, true, "The original stays as it was.")
    }
    #endif

    // MARK: Photo sizes

    func testPhotoSizesFromOlderVersionsAreReadAgain() throws {
        let photo = try repository.importFile(from: source(), named: "photo.heic")
        let clip = try repository.importFile(from: source(), named: "clip.mov")
        try repository.setMetadata(for: photo, duration: nil, pixelWidth: 4032, pixelHeight: 3024)
        try repository.setMetadata(for: clip, duration: 5, pixelWidth: 1080, pixelHeight: 1920)
        XCTAssertEqual(try MediaLibraryRepository(rootURL: root).scan().map(\.pixelWidth), [1080, 4032])

        let index = root.appendingPathComponent(".playit-index.json")
        var catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: index)) as? [String: [String: Any]])
        for key in catalog.keys { catalog[key]?.removeValue(forKey: "metadataVersion") }
        try JSONSerialization.data(withJSONObject: catalog).write(to: index)

        let updated = MediaLibraryRepository(rootURL: root)
        let items = try updated.scan()
        XCTAssertEqual(items.map(\.filename), ["clip.mov", "photo.heic"])
        XCTAssertEqual(items.map(\.pixelWidth), [1080, nil], "Only photo sizes were read without the rotation.")
        XCTAssertEqual(items[0].duration, 5)
        try updated.setMetadata(for: items[1], duration: nil, pixelWidth: 3024, pixelHeight: 4032)
        XCTAssertEqual(try MediaLibraryRepository(rootURL: root).scan()[1].pixelHeight, 4032)
    }

    // MARK: Folders

    func testDescendantsCoverEveryLevelNearestFirst() throws {
        for path in ["旅行", "旅行/海边", "旅行/海边/日落", "旅行/山里", "工作", "工作/海边"] {
            let parts = path.split(separator: "/").map(String.init)
            _ = try repository.createFolder(named: parts.last!, in: parts.dropLast().joined(separator: "/"))
        }
        let index = try repository.folderIndex()
        XCTAssertEqual(Set(index.descendants(of: "旅行").map(\.path)), ["旅行/海边", "旅行/山里", "旅行/海边/日落"])
        XCTAssertEqual(index.descendants(of: "旅行").last?.path, "旅行/海边/日落")
        XCTAssertTrue(index.descendants(of: "工作/海边").isEmpty)
        XCTAssertEqual(index.descendants(), index.all)
        XCTAssertEqual(index.descendants().count, 6)
        XCTAssertNoThrow(try repository.folderIndex(containing: "旅行/海边"))
        XCTAssertThrowsError(try repository.folderIndex(containing: "旅行/不存在"))
    }
}

/// A result handed from one thread to the test's.
private final class Received<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Result<Value, Error>?
    var value: Result<Value, Error>? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}
