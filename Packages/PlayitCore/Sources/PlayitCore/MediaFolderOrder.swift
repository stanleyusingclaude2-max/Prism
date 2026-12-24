import Foundation

/// Puts folders in the order that was chosen for the files. A folder stands for
/// what is in it and in its subfolders: the latest import, the latest playback,
/// all lengths and all sizes together. That it was made counts as an import, so
/// a new folder has its place before there is anything in it.
public struct MediaFolderOrder: Sendable {
    private let sort: MediaSort
    private let direction: SortDirection
    /// What is compared, by the path of the folder. None for one without it.
    private let values: [String: Double]

    /// `items` are the files of the whole library.
    public init(sort: MediaSort, direction: SortDirection, items: [MediaItem]) {
        self.sort = sort
        self.direction = direction
        let latest = sort == .importedAt || sort == .lastPlayedAt
        func add(_ value: Double, to folder: String, in values: inout [String: Double]) {
            guard let known = values[folder] else { values[folder] = value; return }
            values[folder] = latest ? max(known, value) : known + value
        }
        // The files of one folder are taken together first. Then each folder
        // goes only once through those around it, however many files it has.
        var direct = [String: Double]()
        for item in items {
            guard let value = Self.value(of: item, for: sort) else { continue }
            add(value, to: parentPath(of: item.relativePath), in: &direct)
        }
        var all = direct
        for (path, value) in direct {
            var folder = parentPath(of: path)
            while !folder.isEmpty {
                add(value, to: folder, in: &all)
                folder = parentPath(of: folder)
            }
        }
        values = all
    }

    /// `folders` come in the order of their names, which also decides between
    /// equal ones. Those with nothing to compare are the last in both directions,
    /// as with the files.
    public func apply(to folders: [MediaFolder]) -> [MediaFolder] {
        guard sort != .name else { return direction == .ascending ? folders : folders.reversed() }
        return folders.enumerated()
            .map { (offset: $0.offset, folder: $0.element, value: value(of: $0.element)) }
            .sorted { left, right in
                guard let first = left.value, let second = right.value, first != second else {
                    let bothOrNone = (left.value == nil) == (right.value == nil)
                    return bothOrNone ? left.offset < right.offset : left.value != nil
                }
                return direction == .ascending ? first < second : first > second
            }
            .map(\.folder)
    }

    private static func value(of item: MediaItem, for sort: MediaSort) -> Double? {
        switch sort {
        case .name: return nil
        case .importedAt: return item.importedAt.timeIntervalSinceReferenceDate
        case .lastPlayedAt: return item.lastPlayedAt?.timeIntervalSinceReferenceDate
        case .duration: return item.knownDuration
        case .fileSize: return Double(item.byteCount)
        }
    }

    private func value(of folder: MediaFolder) -> Double? {
        let value = values[folder.path]
        switch sort {
        case .importedAt:
            guard let made = folder.createdAt?.timeIntervalSinceReferenceDate else { return value }
            return max(value ?? made, made)
        case .fileSize: return value ?? 0
        case .name, .lastPlayedAt, .duration: return value
        }
    }
}
