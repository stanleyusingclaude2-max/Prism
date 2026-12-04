/// Files and folders have independent identities. Search changes visibility,
/// while a bulk action uses the visible intersection unless explicitly expanded.
public struct MediaSelection: Equatable, Sendable {
    public let files: Set<String>
    public let folders: Set<String>
    public var count: Int { files.count + folders.count }

    public init(files: Set<String> = [], folders: Set<String> = []) {
        self.files = files
        self.folders = folders
    }

    /// Each media file contributes once even if its folder was also selected.
    public func mediaBytes(in items: [MediaItem]) -> Int64 {
        items.reduce(0) { total, item in
            if files.contains(item.id) { return total + item.byteCount }
            guard !folders.isEmpty else { return total }
            var path = item.relativePath[...]
            while let slash = path.lastIndex(of: "/") {
                path = path[..<slash]
                if folders.contains(String(path)) { return total + item.byteCount }
            }
            return total
        }
    }

    public func restricted(to visible: Self) -> Self {
        Self(files: files.intersection(visible.files), folders: folders.intersection(visible.folders))
    }

    public func covers(_ visible: Self) -> Bool {
        visible.count > 0 && files.isSuperset(of: visible.files) && folders.isSuperset(of: visible.folders)
    }

    public func togglingAll(in visible: Self) -> Self {
        if covers(visible) {
            return Self(files: files.subtracting(visible.files), folders: folders.subtracting(visible.folders))
        }
        return Self(files: files.union(visible.files), folders: folders.union(visible.folders))
    }
}
