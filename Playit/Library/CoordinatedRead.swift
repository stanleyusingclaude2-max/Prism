import Foundation
import PlayitCore

/// Reads a file picked outside Prism through a file coordinator, as the system
/// asks for. A file that is still in iCloud, or with another provider, is
/// fetched first; the call waits for it, so make it away from the main thread.
func coordinatedRead<Value>(of url: URL, _ read: (URL) throws -> Value) throws -> Value {
    var coordinationError: NSError?
    var result: Result<Value, Error>?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { granted in
        result = Result { try read(granted) }
    }
    if let result { return try result.get() }
    throw coordinationError ?? MediaLibraryError.fileNotFound
}
