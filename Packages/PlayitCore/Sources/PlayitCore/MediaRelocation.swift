import Foundation

/// The path of the folder that holds `relative`, "" for the library's own.
/// Scalars are compared: a slash with a combining mark after it is another
/// character, but still a slash on disk.
func parentPath(of relative: String) -> String {
    guard let slash = relative.unicodeScalars.lastIndex(of: "/") else { return "" }
    return String(relative[..<slash])
}

/// Where folders and files went: the new path for each old one. What is in a
/// folder goes with it.
public struct MediaRelocation: Equatable, Sendable {
    private let destinations: [String: String]

    init(_ destinations: [String: String]) { self.destinations = destinations }

    /// Everything stays where it is.
    public init() { self.init([:]) }

    /// Nothing had to move.
    public var isEmpty: Bool { destinations.isEmpty }

    /// The old paths, without those of what a folder took along.
    public var sources: [String] { destinations.keys.sorted() }

    /// The path a file or folder has now. One that stayed keeps its own.
    public func path(after path: String) -> String {
        if let moved = destinations[path] { return moved }
        var folder = parentPath(of: path)
        while !folder.isEmpty {
            if let moved = destinations[folder] {
                return moved + String(path.unicodeScalars.dropFirst(folder.unicodeScalars.count))
            }
            folder = parentPath(of: folder)
        }
        return path
    }

    /// The folder all of them went into, with what they brought. `folders` and
    /// `files` are the ones that were picked. Those that went along in another
    /// one of them are counted there. None when it is the library itself.
    public func destination(of folders: [MediaFolder], files: [MediaItem]) -> MediaFolder? {
        guard let first = destinations.values.first else { return nil }
        let path = parentPath(of: first)
        guard !path.isEmpty else { return nil }
        func arrived(_ old: String) -> Bool { parentPath(of: self.path(after: old)) == path }
        var videos = 0, images = 0
        for folder in folders where arrived(folder.path) {
            videos += folder.videoCount
            images += folder.imageCount
        }
        for file in files where arrived(file.relativePath) {
            if file.kind == .video { videos += 1 } else { images += 1 }
        }
        return MediaFolder(path: path, videoCount: videos, imageCount: images)
    }
}

extension Array where Element == MediaItem {
    /// The same files where they are now.
    public func following(_ relocation: MediaRelocation) -> [MediaItem] {
        guard !relocation.isEmpty else { return self }
        return map { item in
            let path = relocation.path(after: item.relativePath)
            return path == item.relativePath ? item : item.moved(to: path)
        }
    }
}

extension Array where Element == MediaFolder {
    /// The same folders where they are now.
    public func following(_ relocation: MediaRelocation) -> [MediaFolder] {
        map { folder in
            let path = relocation.path(after: folder.path)
            return path == folder.path ? folder
                : MediaFolder(path: path, videoCount: folder.videoCount, imageCount: folder.imageCount,
                              createdAt: folder.createdAt)
        }
    }
}

private extension MediaItem {
    func moved(to path: String) -> MediaItem {
        MediaItem(relativePath: path, kind: kind, byteCount: byteCount, importedAt: importedAt, modifiedAt: modifiedAt,
                  duration: duration, pixelWidth: pixelWidth, pixelHeight: pixelHeight,
                  playbackPosition: playbackPosition, lastPlayedAt: lastPlayedAt, fileNumber: fileNumber)
    }
}
