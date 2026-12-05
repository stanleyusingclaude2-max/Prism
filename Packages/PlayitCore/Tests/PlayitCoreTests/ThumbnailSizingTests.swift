import XCTest
import PlayitCore

final class ThumbnailSizingTests: XCTestCase {
    /// Photo grid cells on 3× iPhones, 375–440 pt wide: three or four across.
    private let photoCells = [318, 326, 371, 389, 398]
    /// Video grid cells on 3× iPhones: two across, 1.6 : 1.
    private let videoCells = [(width: 524, height: 327), (width: 537, height: 336), (width: 579, height: 362), (width: 594, height: 371)]

    private func decoded(_ width: Int, _ height: Int, longSide: Int) -> (width: Int, height: Int) {
        ThumbnailSizing.fitted(width: width, height: height, boxWidth: longSide, boxHeight: longSide)
    }

    func testTheOldLimitEnlargedGridPictures() {
        let photo = decoded(4032, 3024, longSide: 320)
        XCTAssertEqual(photo.width, 320)
        XCTAssertEqual(photo.height, 240)
        XCTAssertGreaterThan(ThumbnailSizing.fillScale(width: photo.width, height: photo.height, cellWidth: 389, cellHeight: 389), 1.6)
        let frame = decoded(1920, 1080, longSide: 320)
        XCTAssertGreaterThan(ThumbnailSizing.fillScale(width: frame.width, height: frame.height, cellWidth: 594, cellHeight: 371), 2)
        let portrait = decoded(1080, 1920, longSide: 320)
        XCTAssertGreaterThan(ThumbnailSizing.fillScale(width: portrait.width, height: portrait.height, cellWidth: 594, cellHeight: 371), 3)
    }

    func testGridPhotosFillTheirCellsWithoutEnlarging() {
        let shapes = [(4032, 3024), (3024, 4032), (4000, 2250), (2250, 4000), (3000, 3000), (4000, 1600), (1179, 2556)]
        for (width, height) in shapes {
            let picture = decoded(width, height, longSide: ThumbnailSizing.gridPhotoLongSide(width: width, height: height))
            for cell in photoCells {
                XCTAssertLessThanOrEqual(ThumbnailSizing.fillScale(width: picture.width, height: picture.height, cellWidth: cell, cellHeight: cell),
                                         1, "\(width)×\(height) in \(cell)")
            }
        }
    }

    func testGridVideosFillTheirCellsWithoutEnlarging() {
        let shapes = [(3840, 2160), (1920, 1080), (1920, 804), (1440, 1080), (1080, 1080), (1080, 1350), (1080, 1920), (2160, 3840)]
        for (width, height) in shapes {
            let frame = decoded(width, height, longSide: ThumbnailSizing.gridVideoLongSide(width: width, height: height))
            for cell in videoCells {
                XCTAssertLessThanOrEqual(ThumbnailSizing.fillScale(width: frame.width, height: frame.height,
                                                                   cellWidth: cell.width, cellHeight: cell.height),
                                         1, "\(width)×\(height) in \(cell)")
            }
        }
    }

    func testGridSizesFollowTheShapeOfThePicture() {
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 4032, height: 3024), 560)
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 3024, height: 4032), 560)
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 3000, height: 3000), 420)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 1920, height: 1080), 667)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 1440, height: 1080), 600)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 1920, height: 804), 896)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 1080, height: 1920), 1067)
        // Unknown sizes: a 4:3 photo, a 16:9 landscape video.
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: nil, height: nil), 560)
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 0, height: 3000), 560)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: nil, height: 1080), 667)
    }

    func testVeryTallOrWidePicturesStopAtTheLongSideLimit() {
        let limit = ThumbnailSizing.maximumLongSide
        // A screen recording: about 15% short of the widest video cells, not 4×.
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 886, height: 1920), limit)
        let recording = decoded(886, 1920, longSide: limit)
        XCTAssertLessThan(ThumbnailSizing.fillScale(width: recording.width, height: recording.height, cellWidth: 594, cellHeight: 371), 1.2)
        // A tall picture loses less than a fifth in the widest photo cells.
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 1200, height: 4000), limit)
        let tall = decoded(1200, 4000, longSide: limit)
        XCTAssertLessThan(ThumbnailSizing.fillScale(width: tall.width, height: tall.height, cellWidth: 398, cellHeight: 398), 1.2)
        XCTAssertEqual(ThumbnailSizing.gridPhotoLongSide(width: 12000, height: 1000), limit)
        XCTAssertEqual(ThumbnailSizing.gridVideoLongSide(width: 100, height: 10_000), limit)
    }

    func testSmallPicturesAreNeverEnlarged() {
        let small = decoded(640, 360, longSide: ThumbnailSizing.gridVideoLongSide(width: 640, height: 360))
        XCTAssertEqual(small.width, 640)
        XCTAssertEqual(small.height, 360)
        let tiny = decoded(180, 320, longSide: ThumbnailSizing.gridVideoLongSide(width: 180, height: 320))
        XCTAssertEqual(tiny.width, 180)
        XCTAssertEqual(tiny.height, 320)
        let empty = ThumbnailSizing.fitted(width: 0, height: 320, boxWidth: 640, boxHeight: 640)
        XCTAssertEqual(empty.width, 0)
        XCTAssertEqual(empty.height, 0)
    }
}
