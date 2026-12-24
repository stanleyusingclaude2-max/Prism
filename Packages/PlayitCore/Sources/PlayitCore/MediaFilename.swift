import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Names for files and folders arriving in the library. A name stays as it is
/// unless the file system refuses it or it is taken.
public enum MediaFilename {
    /// The name without spaces around it, or nil when it cannot be used.
    public static func validated(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return isValid(trimmed) ? trimmed : nil
    }

    /// False for a name that is empty, hidden or able to point somewhere else.
    /// Scalars are compared rather than characters: a slash followed by a
    /// combining mark is another character, but still a slash on disk. Only
    /// real control characters are refused: `CharacterSet.controlCharacters`
    /// also holds the joiner inside emoji such as 🏃‍♂️ and the marks that
    /// Persian and Hindi words are written with.
    static func isValid(_ name: String) -> Bool {
        guard let first = name.unicodeScalars.first, first != "." else { return false }
        return !name.unicodeScalars.contains {
            $0 == "/" || $0 == "\\" || $0.value < 0x20 || (0x7F...0x9F).contains($0.value)
        }
    }

    /// Whether the file system finds this name, or the whole path, too long.
    /// It is asked instead of counted here: Apple's file system counts
    /// characters, so 255 Chinese ones fit, while others count bytes.
    public static func isTooLong(_ url: URL) -> Bool { lookUp(url) == ENAMETOOLONG }

    /// 0 when there is something at `url`, otherwise the system's reason.
    private static func lookUp(_ url: URL) -> Int32 {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return ENAMETOOLONG }
            var info = stat()
            return lstat(path, &info) == 0 ? 0 : errno
        }
    }

    /// Where the file called `name` goes in `directory`: "clip.mp4", or
    /// "clip (2).mp4" as number 2. A name the file system finds too long loses
    /// the end of its stem; the number and the extension stay.
    public static func destination(for name: String, number: Int = 1, in directory: URL) -> URL {
        if number == 1 {
            let url = directory.appendingPathComponent(name, isDirectory: false)
            if !isTooLong(url) { return url }
        }
        let fileExtension = (name as NSString).pathExtension
        let stem = Array((name as NSString).deletingPathExtension)
        let ending = (number > 1 ? " (\(number))" : "") + (fileExtension.isEmpty ? "" : "." + fileExtension)
        func url(keeping length: Int) -> URL {
            let kept = length < stem.count ? String(stem.prefix(length)).trimmingCharacters(in: .whitespaces) : String(stem)
            return directory.appendingPathComponent(kept + ending, isDirectory: false)
        }
        let complete = url(keeping: stem.count)
        if !isTooLong(complete) { return complete }
        var fitting = 0
        var tooLong = stem.count
        while tooLong - fitting > 1 {
            let middle = (fitting + tooLong) / 2
            if isTooLong(url(keeping: middle)) { tooLong = middle } else { fitting = middle }
        }
        // When not even one character fits, the folder's own path is the
        // problem, and moving the file reports it.
        return url(keeping: max(1, fitting))
    }

    /// The folder at `path` in `root`, with every folder on the way to it that
    /// is not there yet. A file or a link in the way is never followed: a
    /// computer names the path when it sends a whole folder.
    public static func folder(at path: String, in root: URL) throws -> URL {
        guard !path.isEmpty else { return root }
        let names = path.unicodeScalars.split(separator: "/", omittingEmptySubsequences: false).map { String($0) }
        guard names.allSatisfy(isValid) else { throw MediaLibraryError.invalidPath }
        var folder = root
        for name in names {
            folder.appendPathComponent(name, isDirectory: true)
            if lookUp(folder) == ENOENT {
                // Another writer may make it at the same moment.
                do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false) }
                catch { guard lookUp(folder) == 0 else { throw error } }
            }
            let values = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else { throw MediaLibraryError.invalidPath }
        }
        return folder
    }

    /// Moves a finished file into `directory` under `name`, or under the next
    /// free number. A file that is already there is never replaced.
    public static func place(_ file: URL, named name: String, in directory: URL) throws -> URL {
        for number in 1...10_000 {
            let target = Self.destination(for: name, number: number, in: directory)
            guard lookUp(target) != 0 else { continue }
            do {
                try FileManager.default.moveItem(at: file, to: target)
                return target
            } catch let error as NSError where error.domain == NSCocoaErrorDomain
                && error.code == CocoaError.Code.fileWriteFileExists.rawValue {
                continue  // Another writer took the name just now.
            }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
