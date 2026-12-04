import XCTest
@testable import PlayitCore

final class MediaSelectionTests: XCTestCase {
    func testHiddenFilesAndFoldersAreExcludedFromDefaultScope() {
        let marked = MediaSelection(files: ["A/one.mp4", "B/two.mp4"], folders: ["A", "B"])
        let visible = MediaSelection(files: ["B/two.mp4", "B/three.jpg"], folders: ["B"])
        let scoped = marked.restricted(to: visible)
        XCTAssertEqual(scoped, MediaSelection(files: ["B/two.mp4"], folders: ["B"]))
        XCTAssertEqual(marked.count - scoped.count, 2)
        XCTAssertFalse(marked.covers(visible))
    }

    func testSelectAndDeselectAllOnlyAffectsCurrentResult() {
        let earlier = MediaSelection(files: ["other.jpg"], folders: ["old"])
        let current = MediaSelection(files: ["one.jpg", "two.jpg"], folders: ["new"])
        let expanded = earlier.togglingAll(in: current)
        XCTAssertTrue(expanded.covers(current))
        XCTAssertEqual(expanded.count, 5)
        XCTAssertEqual(expanded.togglingAll(in: current), earlier)
    }

    func testEmptyResultNeverOperatesOnHiddenSelection() {
        let previous = MediaSelection(files: ["keep.mp4"])
        XCTAssertEqual(previous.restricted(to: MediaSelection()).count, 0)
        XCTAssertFalse(previous.covers(MediaSelection()))
        XCTAssertEqual(previous.togglingAll(in: MediaSelection()), previous)
    }
}

extension MediaSelectionTests {
    func testFolderBytesExcludeSimilarNamesAndCountMarkedChildrenOnce() {
        let items = ["A/B/photo.jpg", "A/movie.mp4", "AA/movie.mp4", "other.mp4"].map {
            MediaItem(relativePath: $0, kind: .video, byteCount: 10)
        }
        let selected = MediaSelection(files: ["A/B/photo.jpg", "other.mp4"], folders: ["A", "A/B"])
        XCTAssertEqual(selected.mediaBytes(in: items), 30)
    }
}
