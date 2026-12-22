#if canImport(ImageIO)
import Foundation
import ImageIO

public enum PhotoPixelSize {
    /// The size of a photo as it is shown. A camera stores the picture as the
    /// sensor saw it, with a note on how to turn it; `PixelWidth` and
    /// `PixelHeight` ignore the note. Notes 5 to 8 turn the picture by a
    /// quarter, as for every photo taken with an upright phone.
    public static func read(at url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        return (5...8).contains(orientation) ? (height, width) : (width, height)
    }
}
#endif
