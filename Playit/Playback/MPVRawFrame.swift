import CoreGraphics
import Foundation
import ImageIO
import Libmpv

/// A video frame from mpv's `screenshot-raw` command.
///
/// MPVKit builds FFmpeg without image encoders (no PNG, no MJPEG) and mpv
/// without libjpeg, so `screenshot-to-file` cannot write any image format in
/// this app. The raw pixels are turned into a `CGImage` here and written with
/// ImageIO instead. mpv has applied the display aspect, and the video's
/// rotation to a frame it read from the GPU; a frame it took from the decoder
/// (`screenshot-sw`, in the Simulator) is turned upright here.
struct MPVRawFrame: @unchecked Sendable {
    /// Immutable, so a frame may be handed to another queue for encoding.
    let image: CGImage

    /// - Parameters:
    ///   - result: the result of a successful `screenshot-raw`: a map with `w`,
    ///     `h`, `stride`, `format` and the pixels in `data`. The pixels are
    ///     copied, so the node may be freed afterwards.
    ///   - rotation: degrees clockwise the frame still needs to be upright: mpv's
    ///     `video-out-params/rotate` for a frame from the decoder, otherwise 0.
    init?(_ result: mpv_node, rotation: Int = 0) {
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
                                  intent: .defaultIntent),
              let upright = image.rotated(clockwise: rotation) else { return nil }
        self.image = upright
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
    /// This image turned clockwise by `degrees`, a multiple of 90, or nil if it
    /// could not be drawn. Pixels are moved, never resampled. Video frames only:
    /// any alpha is dropped.
    func rotated(clockwise degrees: Int) -> CGImage? {
        let turns = ((degrees / 90) % 4 + 4) % 4
        guard turns != 0 else { return self }
        let sideways = turns % 2 == 1
        let w = CGFloat(width), h = CGFloat(height)
        guard let space = colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: sideways ? height : width, height: sideways ? width : height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: MPVRawFrame.pixelLayout) else { return nil }
        // Core Graphics counts y upwards. Exact matrices keep every pixel whole.
        switch turns {
        case 1: context.concatenate(CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w))
        case 2: context.concatenate(CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h))
        default: context.concatenate(CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0))
        }
        context.interpolationQuality = .none
        context.draw(self, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }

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
