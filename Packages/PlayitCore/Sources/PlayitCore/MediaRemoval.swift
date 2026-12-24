import Foundation

/// Files and folders that are gone. What was in a folder is gone with it.
public struct MediaRemoval: Equatable, Sendable {
    private let files: Set<String>
    private let folders: Set<String>

    /// Paths inside the library, as `MediaItem` and `MediaFolder` have them.
    public init(files: Set<String> = [], folders: Set<String> = []) {
        self.files = files
        self.folders = folders
    }

    public var isEmpty: Bool { files.isEmpty && folders.isEmpty }

    public func includes(_ item: MediaItem) -> Bool {
        files.contains(item.relativePath) || includesFolder(at: parentPath(of: item.relativePath))
    }

    /// Whether the folder is one of them or in one of them. The library's own is
    /// never gone.
    public func includesFolder(at path: String) -> Bool {
        guard !folders.isEmpty else { return false }
        var folder = path
        while !folder.isEmpty {
            if folders.contains(folder) { return true }
            folder = parentPath(of: folder)
        }
        return false
    }
}
