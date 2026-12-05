import Foundation

/// How large library pictures are decoded for the photo and video grids.
///
/// Grid cells crop a picture to fill them, so the picture's shorter side has to
/// cover the cell. Grid thumbnails used to be at most 320 px on the longer
/// side. A 4:3 photo then showed 240 px in a cell about 400 px across on a 3×
/// iPhone, and a 16:9 frame showed 180 px in a video cell about 370 px tall:
/// enlarged 1.6 to 2 times, and a portrait video 3 times or more.
public enum ThumbnailSizing {
    /// A square photo grid cell, in pixels. Cells are at least 104 pt and at
    /// most about 139 pt wide when three or more fit across, so this covers
    /// any 3× screen.
    public static let photoCell = 420
    /// A 1.6 : 1 video grid cell, in pixels. Two cells across the widest
    /// iPhones (440 pt) are 198 pt wide: 594 × 371 px.
    public static let videoCellWidth = 600
    public static let videoCellHeight = 375
    /// Longer sides stop here, so a very tall video or a panorama does not
    /// decode a huge picture just to show a strip of it.
    public static let maximumLongSide = 1120

    /// The longer side to decode a photo of `width` × `height` pixels to.
    /// Unknown sizes count as 4:3, the shape of most camera photos.
    public static func gridPhotoLongSide(width: Int?, height: Int?) -> Int {
        coveringLongSide(width: width, height: height, cellWidth: photoCell, cellHeight: photoCell, assumedAspect: 4.0 / 3.0)
    }

    /// The longer side to decode a video frame of `width` × `height` pixels to,
    /// as shown (after rotation). Unknown sizes count as 16:9 landscape.
    public static func gridVideoLongSide(width: Int?, height: Int?) -> Int {
        coveringLongSide(width: width, height: height, cellWidth: videoCellWidth, cellHeight: videoCellHeight,
                         assumedAspect: 16.0 / 9.0)
    }

    /// The smallest longer side at which a picture, cropped to fill a cell, is
    /// not enlarged; at most `maximumLongSide`.
    static func coveringLongSide(width: Int?, height: Int?, cellWidth: Int, cellHeight: Int, assumedAspect: Double) -> Int {
        var aspect = assumedAspect
        if let width, let height, width > 0, height > 0 {
            aspect = Double(width) / Double(height)
        }
        // A picture `aspect` × 1 scaled by `scale` covers the cell when both
        // its sides reach the cell's.
        let scale = max(Double(cellHeight), Double(cellWidth) / aspect)
        let longSide = max(scale, scale * aspect)
        return min(Int(longSide.rounded(.up)), maximumLongSide)
    }

    /// The size of a `width` × `height` picture scaled to fit a box, never
    /// enlarged, the way ImageIO and AVFoundation fit thumbnails.
    public static func fitted(width: Int, height: Int, boxWidth: Int, boxHeight: Int) -> (width: Int, height: Int) {
        guard width > 0, height > 0, boxWidth > 0, boxHeight > 0 else { return (0, 0) }
        let scale = min(Double(boxWidth) / Double(width), Double(boxHeight) / Double(height), 1)
        return (max(1, Int((Double(width) * scale).rounded())), max(1, Int((Double(height) * scale).rounded())))
    }

    /// How much a picture is enlarged to fill a cell; at most 1 means sharp.
    public static func fillScale(width: Int, height: Int, cellWidth: Int, cellHeight: Int) -> Double {
        guard width > 0, height > 0 else { return .infinity }
        return max(Double(cellWidth) / Double(width), Double(cellHeight) / Double(height))
    }
}
