import Foundation

/// The server accepts one HTTP/1.1 request per connection. Bodies are streamed
/// directly to disk by the receiver, never accumulated in this parser.
public struct TransferRequestHead: Equatable {
    public let method: String
    public let target: String
    public let headers: [String: String]
    public let contentLength: Int64?

    public static let maximumHeaderBytes = 16_384

    public static func parse(_ bytes: Data) throws -> (head: Self, consumed: Int)? {
        let marker = Data([13, 10, 13, 10])
        guard let end = bytes.range(of: marker) else {
            if bytes.count > maximumHeaderBytes { throw TransferHTTPError.headersTooLarge }
            return nil
        }
        let length = bytes.distance(from: bytes.startIndex, to: end.upperBound)
        guard length <= maximumHeaderBytes else { throw TransferHTTPError.headersTooLarge }
        guard let raw = String(data: bytes[..<end.lowerBound], encoding: .utf8),
              !raw.contains("\0") else { throw TransferHTTPError.invalidRequest }
        let lines = raw.components(separatedBy: "\r\n")
        guard let first = lines.first else { throw TransferHTTPError.invalidRequest }
        let parts = first.split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[2] == "HTTP/1.1",
              ["GET", "HEAD", "POST"].contains(String(parts[0])),
              parts[1].hasPrefix("/"), !parts[1].hasPrefix("//"),
              !parts[1].contains("#") else { throw TransferHTTPError.invalidRequest }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard !line.hasPrefix(" "), !line.hasPrefix("\t"),
                  let colon = line.firstIndex(of: ":") else {
                throw TransferHTTPError.invalidRequest
            }
            let name = String(line[..<colon]).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty,
                  name.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }),
                  !value.contains("\r"), !value.contains("\n"),
                  headers[name] == nil else { throw TransferHTTPError.invalidRequest }
            headers[name] = value
        }
        guard let host = headers["host"], !host.isEmpty,
              !host.contains("/"), !host.contains("@"),
              headers["transfer-encoding"] == nil else {
            throw TransferHTTPError.invalidRequest
        }
        var contentLength: Int64?
        if let field = headers["content-length"] {
            guard !field.isEmpty, field.utf8.allSatisfy({ (48...57).contains($0) }),
                  let number = Int64(field), number >= 0 else {
                throw TransferHTTPError.invalidRequest
            }
            contentLength = number
        }
        let head = Self(method: String(parts[0]), target: String(parts[1]),
                        headers: headers, contentLength: contentLength)
        return (head, length)
    }
}

public enum TransferHTTPError: Error, Equatable {
    case invalidRequest
    case headersTooLarge
    case invalidFilename
    case unsupportedFile
}

/// Read-only web routes; upload requests still require the exact session path.
public enum TransferWebRoute: Equatable, Sendable {
    case redirect(String)
    case page
    case status
    case font(String)
    case notFound
}

/// A path monitor can publish an initial unavailable snapshot while starting.
/// Stop an established receiver on loss, rather than cancelling it at startup.
public struct TransferNetworkContinuity: Sendable {
    private var hasUsableWiFi = false

    public init() {}

    public mutating func shouldStop(isSatisfied: Bool, hasOriginalAddress: Bool) -> Bool {
        if isSatisfied {
            guard hasOriginalAddress else { return true }
            hasUsableWiFi = true
            return false
        }
        return hasUsableWiFi
    }
}

/// What an upload says about its file: the name, and the folder of the library
/// it goes into when a whole folder is sent ("旅行/第 1 天"), "" otherwise.
public struct UploadDestination: Equatable, Sendable {
    public let filename: String
    public let folder: String

    public init(filename: String, folder: String = "") {
        self.filename = filename
        self.folder = folder
    }

    public var path: String { folder.isEmpty ? filename : folder + "/" + filename }
}

public enum TransferFilePolicy {
    /// The first UUID field contains 32 random bits. Eight lowercase hex digits
    /// keep the temporary local-network address practical to type by hand.
    public static func makeSessionToken() -> String {
        String(UUID().uuidString.prefix(8)).lowercased()
    }

    public static let supportedExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "avi", "webm", "ts", "mts", "m2ts",
        "mpg", "mpeg", "wmv", "flv", "3gp", "jpg", "jpeg", "png", "heic",
        "heif", "gif", "webp", "tif", "tiff", "bmp"
    ]

    public static func webRoute(target: String, token: String) -> TransferWebRoute {
        let root = "/\(token)/"
        if target == "/" || target == "/\(token)" { return .redirect(root) }
        switch target {
        case root: return .page
        case root + "status": return .status
        case root + "fonts/D-DIN.otf": return .font("D-DIN")
        case root + "fonts/D-DIN-Bold.otf": return .font("D-DIN-Bold")
        default: return .notFound
        }
    }

    /// The name to save an upload under, by the rules the library has for every
    /// import (`MediaFilename` in PlayitCore): spaces around it are dropped,
    /// and what is hidden or could point to another place is refused. Length
    /// is left to the receiver, which cuts a name the file system cannot take.
    /// Control characters are told by value, because
    /// `CharacterSet.controlCharacters` also holds the joiner inside emoji
    /// such as 🏃‍♂️.
    public static func validatedFilename(_ input: String) throws -> String {
        let name = try validatedName(input)
        guard (name as NSString).lastPathComponent == name else { throw TransferHTTPError.invalidFilename }
        let fileExtension = (name as NSString).pathExtension.lowercased()
        guard supportedExtensions.contains(fileExtension) else {
            throw TransferHTTPError.unsupportedFile
        }
        return name
    }

    /// The rules for a name, whether of a file or of a folder.
    private static func validatedName(_ input: String) throws -> String {
        let name = input.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = name.unicodeScalars.first, first != ".",
              !name.unicodeScalars.contains(where: {
                  $0 == "/" || $0 == "\\" || $0.value < 0x20 || (0x7F...0x9F).contains($0.value)
              }) else {
            throw TransferHTTPError.invalidFilename
        }
        return name
    }

    /// The way to a folder inside the library. Each name on it has to pass by
    /// itself, so none can lead out of the library or into a hidden folder.
    public static func validatedFolder(_ input: String) throws -> String {
        guard !input.isEmpty else { return "" }
        return try input.unicodeScalars.split(separator: "/", omittingEmptySubsequences: false)
            .map { try validatedName(String($0)) }
            .joined(separator: "/")
    }

    /// The URL must identify this receiver session exactly; a query cannot
    /// name a place outside the media root.
    public static func uploadDestination(target: String, token: String) throws -> UploadDestination? {
        guard let components = URLComponents(string: target),
              components.scheme == nil, components.host == nil,
              components.percentEncodedPath == "/\(token)/upload" else { return nil }
        let query = components.queryItems ?? []
        let names = query.filter { $0.name == "name" }
        let folders = query.filter { $0.name == "folder" }
        guard names.count == 1, let name = names.first?.value, folders.count <= 1 else {
            throw TransferHTTPError.invalidFilename
        }
        return UploadDestination(filename: try validatedFilename(name),
                                 folder: try validatedFolder(folders.first?.value ?? ""))
    }

    public static func isSameOrigin(_ origin: String?, authority: String) -> Bool {
        guard let origin else { return false }
        return origin == "http://\(authority)"
    }
}

/// Once a deadline passes only previously admitted uploads and their final
/// replies can outlive the session. Moving the wall clock back cannot reopen it.
public struct TransferLifetime: Sendable {
    public enum Phase: Equatable, Sendable { case accepting, draining, expired }
    public let expiresAt: Date
    public private(set) var phase: Phase = .accepting

    public init(start: Date = Date(), duration: TimeInterval = 3600) {
        expiresAt = start.addingTimeInterval(duration)
    }

    @discardableResult
    public mutating func update(now: Date, hasUploads: Bool) -> Phase {
        guard phase != .expired else { return .expired }
        if phase == .draining || now >= expiresAt {
            phase = hasUploads ? .draining : .expired
        }
        return phase
    }
}
