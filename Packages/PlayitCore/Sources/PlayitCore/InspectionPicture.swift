import Foundation

/// The adjustments 看清 makes to a paused frame, chosen from the frame's
/// brightness histogram. Every step redistributes brightness the frame already
/// has (levels, a gamma curve, a shadow lift); nothing is generated. Mid-tones
/// are never darkened; levels only stretch a washed-out frame's range.
public struct ClearViewTuning: Equatable, Sendable {
    /// Input brightness (0–1, as encoded) that becomes black and white.
    public let blackPoint: Double
    public let whitePoint: Double
    /// Power applied after the levels; below 1 brightens the mid-tones.
    public let gamma: Double
    /// How strongly shadows are lifted, 0–1 (Core Image's shadow amount).
    public let shadowLift: Double

    public static let identity = ClearViewTuning(blackPoint: 0, whitePoint: 1, gamma: 1, shadowLift: 0)

    /// The share of pixels clipped to black and to white by the levels.
    static let clip = 0.005
    /// Mid-tones of a frame darker than this are brightened towards it.
    static let targetMean = 0.45
    /// The levels never spread less than this range over the full scale, so
    /// flat, noisy frames are not stretched into noise.
    static let minimumRange = 0.3
    static let maximumBlack = 0.25
    static let minimumWhite = 0.55
    static let strongestGamma = 0.5
    static let strongestLift = 0.75

    public init(blackPoint: Double, whitePoint: Double, gamma: Double, shadowLift: Double) {
        self.blackPoint = blackPoint
        self.whitePoint = whitePoint
        self.gamma = gamma
        self.shadowLift = shadowLift
    }

    /// - Parameter histogram: pixel counts for equal brightness bins from black
    ///   to white (usually 256).
    public init(histogram: [Double]) {
        let bins = histogram.count
        let total = histogram.reduce(0) { $0 + max(0, $1) }
        guard bins > 1, total > 0, total.isFinite else {
            self = .identity
            return
        }
        func level(ofBin index: Int) -> Double { Double(index) / Double(bins - 1) }
        func percentile(_ share: Double) -> Double {
            var running = 0.0
            for (index, count) in histogram.enumerated() {
                running += max(0, count)
                if running >= share * total { return level(ofBin: index) }
            }
            return 1
        }
        var black = min(percentile(Self.clip), Self.maximumBlack)
        var white = max(percentile(1 - Self.clip), Self.minimumWhite)
        if white - black < Self.minimumRange {
            let middle = (white + black) / 2
            black = max(0, middle - Self.minimumRange / 2)
            white = min(1, black + Self.minimumRange)
            black = white - Self.minimumRange
        }
        func mapped(_ index: Int) -> Double {
            min(max((level(ofBin: index) - black) / (white - black), 0), 1)
        }
        var mean = 0.0
        for (index, count) in histogram.enumerated() where count > 0 { mean += mapped(index) * count }
        mean /= total
        var gamma = 1.0
        if mean > 0.001, mean < Self.targetMean {
            gamma = min(1, max(Self.strongestGamma, log(Self.targetMean) / log(mean)))
        } else if mean <= 0.001 {
            gamma = Self.strongestGamma
        }
        // Shadows still dark after the gamma curve (backlit faces, night corners)
        // get a stronger local lift; every frame gets a mild one.
        var dark = 0.0
        for (index, count) in histogram.enumerated() where count > 0 && pow(mapped(index), gamma) < 0.2 {
            dark += count
        }
        blackPoint = black
        whitePoint = white
        self.gamma = gamma
        shadowLift = min(Self.strongestLift, 0.3 + 0.8 * dark / total)
    }
}

/// The part of a magnified frame that is on screen: where it goes in the view
/// and which pixels of the frame it shows. That region is redrawn from the
/// full-resolution frame with a high-quality filter instead of being stretched.
public struct InspectionCrop: Equatable, Sendable {
    /// The visible part of the image, in view points.
    public let viewRect: VideoSurfaceLayout.Rectangle
    /// The matching region of the frame, in frame pixels from the top left.
    public let sourceRect: VideoSurfaceLayout.Rectangle
    /// Size of the redrawn picture in pixels.
    public let pixelWidth: Int
    public let pixelHeight: Int

    /// - Parameters:
    ///   - videoFrame: the complete, possibly magnified image in view points
    ///     (`VideoSurfaceLayout.videoFrame`).
    ///   - frameWidth/frameHeight: the frame's size in pixels, already rotated
    ///     and aspect-corrected like the image on screen.
    ///   - displayScale: screen pixels per point.
    ///   - maxPixels: limit for either side of the redrawn picture.
    public init?(viewportWidth: Double, viewportHeight: Double,
                 videoFrame: VideoSurfaceLayout.Rectangle,
                 frameWidth: Int, frameHeight: Int,
                 displayScale: Double, maxPixels: Int = 4096) {
        guard viewportWidth > 0, viewportHeight > 0, frameWidth > 0, frameHeight > 0,
              videoFrame.width > 0, videoFrame.height > 0,
              displayScale.isFinite, displayScale > 0, maxPixels > 0 else { return nil }
        let left = max(0, videoFrame.x)
        let top = max(0, videoFrame.y)
        let right = min(viewportWidth, videoFrame.maxX)
        let bottom = min(viewportHeight, videoFrame.maxY)
        guard right - left > 0.5, bottom - top > 0.5 else { return nil }
        viewRect = VideoSurfaceLayout.Rectangle(x: left, y: top, width: right - left, height: bottom - top)
        let pixelsPerPointX = Double(frameWidth) / videoFrame.width
        let pixelsPerPointY = Double(frameHeight) / videoFrame.height
        sourceRect = VideoSurfaceLayout.Rectangle(x: (left - videoFrame.x) * pixelsPerPointX,
                                                  y: (top - videoFrame.y) * pixelsPerPointY,
                                                  width: viewRect.width * pixelsPerPointX,
                                                  height: viewRect.height * pixelsPerPointY)
        var width = viewRect.width * displayScale
        var height = viewRect.height * displayScale
        let largest = max(width, height)
        if largest > Double(maxPixels) {
            width *= Double(maxPixels) / largest
            height *= Double(maxPixels) / largest
        }
        pixelWidth = max(1, Int(width.rounded()))
        pixelHeight = max(1, Int(height.rounded()))
    }
}
