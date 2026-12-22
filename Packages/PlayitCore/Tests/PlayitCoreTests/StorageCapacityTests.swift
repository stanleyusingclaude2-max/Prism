import XCTest
@testable import PlayitCore

final class StorageCapacityTests: XCTestCase {
    func testNeverSaysLessThanThePlainFreeSpace() throws {
        let folder = FileManager.default.temporaryDirectory
        let attributes = try FileManager.default.attributesOfFileSystem(forPath: folder.path)
        let free = try XCTUnwrap(attributes[.systemFreeSize] as? NSNumber).int64Value
        let available = try XCTUnwrap(StorageCapacity.available(at: folder))
        // Leaves room for what other programs write in between.
        XCTAssertGreaterThan(available, free - 1_000_000_000)
    }

    func testAsksTheParentOfAFolderThatDoesNotExistYet() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        XCTAssertNotNil(StorageCapacity.available(at: missing))
    }

    func testAFolderThatCannotBeReachedHasNoAnswer() {
        XCTAssertNil(StorageCapacity.available(at: URL(fileURLWithPath: "/missing-\(UUID().uuidString)/folder", isDirectory: true)))
    }
}
