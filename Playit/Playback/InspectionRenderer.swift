import Foundation
import CoreGraphics
import CoreImage
import Metal
import PlayitCore

/// Builds the still pictures shown over a paused video: the decoded frame at
/// its full resolution, with 看清 applied when it is on, and a sharp redraw of
/// the magnified region.
///
/// 看清 uses only classic image processing (levels, a gamma curve, a shadow
/// lift, local contrast, noise reduction and sharpening), tuned per frame from
/// its histogram. It shows what the frame already contains more clearly and
/// adds nothing: no learned model, no generated detail. It changes what is
/// displayed only; the video and saved frames are untouched.
final class InspectionRenderer: @unchecked Sendable {
    static let shared = InspectionRenderer()

    /// The longest side a still is kept at; larger frames (8K) are scaled down
    /// first, so memory stays bounded. 4K stays whole. Devices with less than
    /// 3 GB keep smaller stills, as they keep a smaller render target.
    static let maxFramePixels = ProcessInfo.processInfo.physicalMemory < 3 * 1_024 * 1_024 * 1_024 ? 3072 : 4096

    private let context: CIContext

    private init() {
        // Levels and curves are defined on encoded (sRGB) values, as in photo
        // editors, so the filters work in that space rather than linear light.
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let options: [CIContextOption: Any] = [.workingColorSpace: space, .outputColorSpace: space,
                                               .cacheIntermediates: false]
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device, options: options)
        } else {
            context = CIContext(options: options)
        }
    }

    /// The frame as it is shown while paused: with 看清 applied, or unchanged.
    func picture(from frame: CGImage, clearView: Bool) -> CGImage? {
        guard clearView else { return frame }
        let tuning = ClearViewTuning(histogram: Self.lumaHistogram(of: frame))
        let input = CIImage(cgImage: frame)
        return context.createCGImage(enhance(input, tuning: tuning), from: input.extent)
    }

    /// The visible region of a magnified picture, redrawn at the screen's
    /// resolution with Lanczos resampling, sharper than stretching the
    /// picture on screen.
    func crop(_ picture: CGImage, region: InspectionCrop) -> CGImage? {
        let source = region.sourceRect
        // Core Image measures from the bottom left; the crop from the top left.
        let rect = CGRect(x: source.x, y: Double(picture.height) - source.y - source.height,
                          width: source.width, height: source.height)
        guard rect.width > 0, rect.height > 0 else { return nil }
        let scaleX = Double(region.pixelWidth) / rect.width
        let scaleY = Double(region.pixelHeight) / rect.height
        let image = CIImage(cgImage: picture)
            .clampedToExtent()
            .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scaleY,
                                                                   kCIInputAspectRatioKey: scaleX / scaleY])
        return context.createCGImage(image, from: CGRect(x: 0, y: 0, width: region.pixelWidth,
                                                         height: region.pixelHeight))
    }

    private func enhance(_ input: CIImage, tuning: ClearViewTuning) -> CIImage {
        let extent = input.extent
        let longSide = Double(max(extent.width, extent.height))
        // Noise and compression blocks first, so brightening does not amplify them.
        var image = input.applyingFilter("CINoiseReduction", parameters: ["inputNoiseLevel": 0.03,
                                                                          "inputSharpness": 0.35])
        let range = tuning.whitePoint - tuning.blackPoint
        if range > 0, range < 0.999 || tuning.blackPoint > 0.001 {
            let scale = 1 / range
            let bias = -tuning.blackPoint * scale
            image = image
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: scale, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: scale, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: scale, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0)
                ])
                .applyingFilter("CIColorClamp")
        }
        if tuning.gamma < 0.999 {
            image = image.applyingFilter("CIGammaAdjust", parameters: ["inputPower": tuning.gamma])
        }
        image = image.applyingFilter("CIHighlightShadowAdjust", parameters: [
            "inputShadowAmount": tuning.shadowLift,
            "inputHighlightAmount": 1.0,
            "inputRadius": min(10, max(1, longSide / 400))
        ])
        // Local contrast: a wide, gentle unsharp mask brings out shapes in flat areas.
        image = image.applyingFilter("CIUnsharpMask", parameters: ["inputRadius": max(4, longSide / 150),
                                                                   "inputIntensity": 0.25])
        // Fine detail, on brightness only so colour noise is not sharpened.
        image = image.applyingFilter("CISharpenLuminance", parameters: ["inputSharpness": 0.45,
                                                                       "inputRadius": 1.5])
        return image.cropped(to: extent)
    }

    /// Brightness histogram (256 bins) of a small copy of the frame.
    static func lumaHistogram(of frame: CGImage) -> [Double] {
        let side = 256
        let scale = min(1, Double(side) / Double(max(frame.width, frame.height)))
        let width = max(1, Int(Double(frame.width) * scale))
        let height = max(1, Int(Double(frame.height) * scale))
        var bins = [Double](repeating: 0, count: 256)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
              let data = context.data else { return bins }
        context.interpolationQuality = .medium
        context.draw(frame, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        for index in 0..<(width * height) {
            let red = Double(pixels[index * 4])
            let green = Double(pixels[index * 4 + 1])
            let blue = Double(pixels[index * 4 + 2])
            let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            bins[min(255, max(0, Int(luma.rounded())))] += 1
        }
        return bins
    }
}
