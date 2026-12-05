import CoreGraphics
import Foundation
import ImageIO
import Libmpv

/// A video frame from mpv's `screenshot-raw` command.
///
/// MPVKit builds FFmpeg without image encoders (no PNG, no MJPEG) and mpv
/// without libjpeg, so `screenshot-to-file` cannot write any image format in
/// this app. The raw pixels are turned into a `CGImage` here and written with
/// ImageIO instead. mpv has already applied the video's rotation and display
/// aspect to the frame.
struct MPVRawFrame: @unchecked Sendable {
    /// Immutable, so a frame may be handed to another queue for encoding.
    let image: CGImage

    /// - Parameter result: the result of a successful `screenshot-raw`: a map
    ///   with `w`, `h`, `stride`, `format` and the pixels in `data`. The pixels
    ///   are copied, so the node may be freed afterwards.
    init?(_ result: mpv_node) {
        guard result.format == MPV_FORMAT_NODE_MAP, let list = result.u.list?.pointee,
              let keys = list.keys, let values = list.values else { return nil }
        var width = 0, height = 0, stride = 0
        var format = ""
        var pixels: Data?
        for index in 0..<Int(list.num) {
            guard let rawKey = keys[index] else { continue }
            let key = String(cString: rawKey)
            let value = values[index]
            if value.format == MPV_FORMAT_INT64 {
                switch key {
                case "w": width = Int(value.u.int64)
                case "h": height = Int(value.u.int64)
                case "stride": stride = Int(value.u.int64)
                default: break
                }
            } else if key == "format", value.format == MPV_FORMAT_STRING, let text = value.u.string {
                format = String(cString: text)
            } else if key == "data", value.format == MPV_FORMAT_BYTE_ARRAY,
                      let array = value.u.ba?.pointee, let base = array.data {
                pixels = Data(bytes: base, count: array.size)
            }
        }
        // "bgr0" holds blue, green, red and an unused byte in memory order: a
        // little-endian 32-bit pixel whose first (highest) byte is skipped.
        guard format == "bgr0" || format == "bgra", width > 0, height > 0, stride >= width * 4,
              let pixels, pixels.count >= stride * height,
              let provider = CGDataProvider(data: pixels as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: stride, space: space,
                                  bitmapInfo: CGBitmapInfo(rawValue: Self.pixelLayout),
                                  provider: provider, decode: nil, shouldInterpolate: true,
                                  intent: .defaultIntent) else { return nil }
        self.image = image
    }

    fileprivate static let pixelLayout = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue

    /// The frame scaled down so its longer side is at most `maxPixels`.
    func image(fitting maxPixels: Int) -> CGImage {
        image.opaqueImage(fitting: maxPixels)
    }

    /// Writes the frame as a PNG file; false if the file could not be written.
    func writePNG(to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination)
    }
}

extension CGImage {
    /// An opaque copy scaled down so its longer side is at most `maxPixels`, or
    /// this image when it is already that small. Video frames only: any alpha
    /// is dropped.
    func opaqueImage(fitting maxPixels: Int) -> CGImage {
        let longest = max(width, height)
        guard maxPixels > 0, longest > maxPixels else { return self }
        let scale = Double(maxPixels) / Double(longest)
        let scaledWidth = max(1, Int((Double(width) * scale).rounded()))
        let scaledHeight = max(1, Int((Double(height) * scale).rounded()))
        guard let space = colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: scaledWidth, height: scaledHeight, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space, bitmapInfo: MPVRawFrame.pixelLayout) else { return self }
        context.interpolationQuality = .high
        context.draw(self, in: CGRect(x: 0, y: 0, width: scaledWidth, height: scaledHeight))
        return context.makeImage() ?? self
    }
}
