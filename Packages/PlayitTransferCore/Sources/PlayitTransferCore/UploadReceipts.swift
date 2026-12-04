import Foundation

/// Owned by one receiver session on its serial queue. A new user selection
/// gets a new ID, even when its name and length are identical to an earlier one.
public struct UploadReceipts: Sendable {
    public struct Receipt: Equatable, Sendable {
        public let originalName: String
        public let byteCount: Int64
        public let savedName: String
    }

    private var saved = [UUID: Receipt]()
    public init() {}

    public subscript(id: UUID) -> Receipt? { saved[id] }

    /// Call only after the file has been moved into the library.
    public mutating func record(id: UUID, originalName: String, byteCount: Int64, savedName: String) {
        guard saved[id] == nil else { return }
        saved[id] = Receipt(originalName: originalName, byteCount: byteCount, savedName: savedName)
    }
}
