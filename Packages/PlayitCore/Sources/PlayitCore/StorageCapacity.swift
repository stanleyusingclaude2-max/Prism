import Foundation

/// How much the phone can still take.
public enum StorageCapacity {
    /// Counts the space the system would clear for something the person asked
    /// for, such as caches and originals that are also in iCloud. The plain
    /// free space leaves that out and can be many gigabytes less than Settings
    /// shows, so a video that fits would be refused.
    ///
    /// The system does not know that number for every volume and then says 0.
    /// The plain free space also counts: it follows at once when files are
    /// deleted. `nil` if neither can be read.
    public static func available(at url: URL) -> Int64? {
        var path = url.path
        if !FileManager.default.fileExists(atPath: path) {
            path = url.deletingLastPathComponent().path
        }
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: path)
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value
        #if canImport(Darwin)
        // A URL keeps what it was asked before, so this asks through a new one.
        let volume = URL(fileURLWithPath: path, isDirectory: true)
        let values = try? volume.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let usable = values?.volumeAvailableCapacityForImportantUsage {
            return max(usable, free ?? 0)
        }
        #endif
        return free
    }
}
