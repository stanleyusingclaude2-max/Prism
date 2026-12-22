#if canImport(ImageIO)
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import PlayitCore

/// Real files, written by the system: how ImageIO reports a turned photo is
/// not in its documentation.
final class PhotoPixelSizeTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("playit-photos-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    /// Nil when this Mac cannot write the format, as HEIC on some virtual ones.
    private func photo(_ type: UTType, orientation: Int?) throws -> URL? {
        let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let url = directory.appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(try XCTUnwrap(type.preferredFilenameExtension))
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            return nil
        }
        let properties = orientation.map { [kCGImagePropertyOrientation: $0] as CFDictionary }
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()), properties)
        return CGImageDestinationFinalize(destination) ? url : nil
    }

    func testSizeFollowsTheRecordedRotation() throws {
        for type in [UTType.jpeg, .tiff, .heic] {
            let plain = try photo(type, orientation: nil)
            if type == .heic, plain == nil { continue }
            XCTAssertNotNil(plain, type.identifier)
            for orientation in [nil, 1, 2, 3, 4] as [Int?] {
                let url = try XCTUnwrap(photo(type, orientation: orientation))
                let size = try XCTUnwrap(PhotoPixelSize.read(at: url))
                XCTAssertTrue(size == (64, 48), "\(type.identifier), \(orientation ?? 0): \(size)")
            }
            for orientation in 5...8 {
                let url = try XCTUnwrap(photo(type, orientation: orientation))
                let size = try XCTUnwrap(PhotoPixelSize.read(at: url))
                XCTAssertTrue(size == (48, 64), "\(type.identifier), \(orientation): \(size)")
                // The picture ImageIO draws with the rotation has that size too.
                let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
                let shown = try XCTUnwrap(CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 64
                ] as CFDictionary))
                XCTAssertEqual([shown.width, shown.height], [48, 64], "\(type.identifier), \(orientation)")
            }
        }
    }

    func testFilesThatAreNotPicturesHaveNoSize() throws {
        let url = directory.appendingPathComponent("broken.jpg")
        try Data([1, 2, 3]).write(to: url)
        XCTAssertNil(PhotoPixelSize.read(at: url))
    }
}
#endif
