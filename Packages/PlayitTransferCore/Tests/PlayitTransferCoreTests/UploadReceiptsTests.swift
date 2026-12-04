import Foundation
import XCTest
import PlayitTransferCore

final class UploadReceiptsTests: XCTestCase {
    func testStatusAndUploadShareJobIDOverHTTP() throws {
        let id = UUID()
        for route in ["GET /demo/status", "POST /demo/upload?name=a.mp4"] {
            let raw = "\(route) HTTP/1.1\r\nHost: phone.test\r\nX-Prism-Upload-ID: \(id.uuidString.lowercased())\r\n\r\n"
            let request = try XCTUnwrap(TransferRequestHead.parse(Data(raw.utf8)))
            let header = try XCTUnwrap(request.head.headers["x-prism-upload-id"])
            XCTAssertEqual(UUID(uuidString: header), id)
        }
    }

    func testRetryKeepsFirstCommittedNameAndNewSelectionsRemainIndependent() {
        var receipts = UploadReceipts()
        let first = UUID(), second = UUID()
        XCTAssertNil(receipts[first])
        receipts.record(id: first, originalName: "a.mp4", byteCount: 3, savedName: "a (1).mp4")
        receipts.record(id: first, originalName: "a.mp4", byteCount: 3, savedName: "a (2).mp4")
        XCTAssertEqual(receipts[first]?.savedName, "a (1).mp4")
        XCTAssertEqual(receipts[first]?.originalName, "a.mp4")
        XCTAssertEqual(receipts[first]?.byteCount, 3)
        XCTAssertNil(receipts[second])
        receipts.record(id: second, originalName: "a.mp4", byteCount: 3, savedName: "a (2).mp4")
        XCTAssertEqual(receipts[second]?.savedName, "a (2).mp4")
        XCTAssertNil(UploadReceipts()[first])
    }
}
