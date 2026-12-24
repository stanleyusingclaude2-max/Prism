import Foundation
import XCTest
@testable import PlayitCore

final class MediaFolderOrderTests: XCTestCase {
    private func file(_ path: String, bytes: Int64 = 0, imported: TimeInterval = 0, played: TimeInterval? = nil,
                      duration: Double? = nil) -> MediaItem {
        MediaItem(relativePath: path, kind: .video, byteCount: bytes, importedAt: Date(timeIntervalSince1970: imported),
                  duration: duration, lastPlayedAt: played.map(Date.init(timeIntervalSince1970:)))
    }

    /// In the order of their names, as a page has them.
    private func folders(_ paths: String..., made: [String: TimeInterval] = [:]) -> [MediaFolder] {
        paths.map { MediaFolder(path: $0, createdAt: made[$0].map(Date.init(timeIntervalSince1970:))) }
    }

    private func order(_ sort: MediaSort, _ direction: SortDirection, _ folders: [MediaFolder], _ files: [MediaItem]) -> [String] {
        MediaFolderOrder(sort: sort, direction: direction, items: files).apply(to: folders).map(\.path)
    }

    /// What came into a folder last counts, at any depth, or that it was made if
    /// nothing came later. Files that were moved into it keep their own time.
    func testTheLatestImportDecidesInBothDirections() {
        let shown = folders("A", "B", "C", "D", made: ["A": 30, "B": 10, "C": 40, "D": 20])
        let files = [file("A/old.mp4", imported: 5), file("B/x/y/new.mp4", imported: 50), file("B/older.mp4", imported: 11),
                     file("D/a.mp4", imported: 21), file("loose.mp4", imported: 99)]
        XCTAssertEqual(order(.importedAt, .descending, shown, files), ["B", "C", "A", "D"])
        XCTAssertEqual(order(.importedAt, .ascending, shown, files), ["D", "A", "C", "B"])
    }

    func testSizesAddUpAndAnEmptyFolderHasNone() {
        let shown = folders("A", "B", "C")
        let files = [file("A/1.mp4", bytes: 60), file("B/1.mp4", bytes: 40), file("B/x/2.mp4", bytes: 30), file("B/x/y/3.mp4", bytes: 1)]
        XCTAssertEqual(order(.fileSize, .descending, shown, files), ["B", "A", "C"])
        XCTAssertEqual(order(.fileSize, .ascending, shown, files), ["C", "A", "B"])
        XCTAssertEqual(order(.fileSize, .descending, folders("B/x", "B/z"), files), ["B/x", "B/z"])
    }

    func testLengthsAddUpAndFoldersWithoutOneStayLast() {
        let shown = folders("A", "B", "C", "D", "E")
        let files = [file("A/a.mp4"), file("B/a.mp4", duration: 50), file("C/a.mp4", duration: 30), file("C/x/b.mp4", duration: 30),
                     file("C/c.mp4", duration: .nan), file("D/a.mp4", duration: 0)]
        XCTAssertEqual(order(.duration, .descending, shown, files), ["C", "B", "D", "A", "E"])
        XCTAssertEqual(order(.duration, .ascending, shown, files), ["D", "B", "C", "A", "E"])
    }

    func testTheLatestPlaybackDecidesAndUnplayedFoldersStayLast() {
        let shown = folders("A", "B", "C", "D")
        let files = [file("A/a.mp4"), file("B/a.mp4", played: 10), file("B/b.mp4", played: 30), file("C/x/a.mp4", played: 20)]
        XCTAssertEqual(order(.lastPlayedAt, .descending, shown, files), ["B", "C", "A", "D"])
        XCTAssertEqual(order(.lastPlayedAt, .ascending, shown, files), ["C", "B", "A", "D"])
    }

    func testNamesDecideAloneOrBetweenEqualFolders() {
        let shown = folders("clip 2", "clip 10", "旅行")
        XCTAssertEqual(order(.name, .ascending, shown, []), ["clip 2", "clip 10", "旅行"])
        XCTAssertEqual(order(.name, .descending, shown, []), ["旅行", "clip 10", "clip 2"])
        for direction in SortDirection.allCases {
            for sort in MediaSort.allCases where sort != .name {
                XCTAssertEqual(order(sort, direction, shown, [file("a.mp4", bytes: 9)]), shown.map(\.path), "\(sort) \(direction)")
            }
        }
        XCTAssertTrue(order(.importedAt, .ascending, [], []).isEmpty)
    }

    func testAFolderIsNotTakenForOneWithALongerName() {
        let files = [file("旅行/海边/a.mp4", bytes: 1), file("旅行社/a.mp4", bytes: 5), file("其他/旅行/a.mp4", bytes: 9)]
        XCTAssertEqual(order(.fileSize, .ascending, folders("旅行", "旅行社"), files), ["旅行", "旅行社"])
        XCTAssertEqual(order(.fileSize, .descending, folders("旅行", "旅行社"), files), ["旅行社", "旅行"])
    }
}
