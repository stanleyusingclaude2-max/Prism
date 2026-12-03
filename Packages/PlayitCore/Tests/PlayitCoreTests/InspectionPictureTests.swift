import XCTest
@testable import PlayitCore

final class ClearViewTuningTests: XCTestCase {
    /// 256 bins with `count` pixels spread evenly over `range` (inclusive levels 0–255).
    private func histogram(_ parts: [(ClosedRange<Int>, Double)]) -> [Double] {
        var bins = [Double](repeating: 0, count: 256)
        for (range, count) in parts {
            for index in range { bins[index] += count / Double(range.count) }
        }
        return bins
    }

    func testEmptyHistogramLeavesTheFrameAlone() {
        XCTAssertEqual(ClearViewTuning(histogram: []), .identity)
        XCTAssertEqual(ClearViewTuning(histogram: [Double](repeating: 0, count: 256)), .identity)
    }

    func testNightFrameIsBrightenedByTheCurve() {
        // Mostly near black with a few lights: a night street or a dim room.
        let tuning = ClearViewTuning(histogram: histogram([(0...40, 9_000), (41...120, 900), (200...255, 100)]))
        XCTAssertLessThan(tuning.gamma, 0.8)
        XCTAssertGreaterThanOrEqual(tuning.gamma, ClearViewTuning.strongestGamma)
        XCTAssertGreaterThanOrEqual(tuning.shadowLift, 0.3)
        XCTAssertLessThanOrEqual(tuning.shadowLift, ClearViewTuning.strongestLift)
        XCTAssertLessThan(tuning.blackPoint, 0.05)
    }

    func testBacklitSubjectGetsAStrongShadowLift() {
        // A dark face against a bright window: the average is fine, so the curve
        // stays put and the local shadow lift does the work.
        let backlit = ClearViewTuning(histogram: histogram([(0...30, 4_000), (200...255, 6_000)]))
        let normal = ClearViewTuning(histogram: histogram([(10...245, 10_000)]))
        XCTAssertEqual(backlit.gamma, 1, accuracy: 0.000_001)
        XCTAssertGreaterThan(backlit.shadowLift, normal.shadowLift + 0.1)
    }

    func testWellExposedFrameIsOnlyLightlyTouched() {
        let tuning = ClearViewTuning(histogram: histogram([(10...245, 10_000)]))
        XCTAssertEqual(tuning.gamma, 1, accuracy: 0.000_001)
        XCTAssertLessThan(tuning.shadowLift, 0.5)
        XCTAssertLessThan(tuning.blackPoint, 0.06)
        XCTAssertGreaterThan(tuning.whitePoint, 0.94)
    }

    func testBrightFrameKeepsItsMidTones() {
        let tuning = ClearViewTuning(histogram: histogram([(180...255, 10_000)]))
        XCTAssertEqual(tuning.gamma, 1, accuracy: 0.000_001)
        XCTAssertLessThanOrEqual(tuning.blackPoint, ClearViewTuning.maximumBlack)
    }

    func testHazyFrameIsStretchedWithinLimits() {
        // Fog or a washed-out surveillance image: everything between 40% and 60%.
        let tuning = ClearViewTuning(histogram: histogram([(102...153, 10_000)]))
        XCTAssertLessThanOrEqual(tuning.blackPoint, ClearViewTuning.maximumBlack)
        XCTAssertGreaterThanOrEqual(tuning.whitePoint, ClearViewTuning.minimumWhite)
        XCTAssertGreaterThanOrEqual(tuning.whitePoint - tuning.blackPoint, ClearViewTuning.minimumRange - 0.000_001)
    }

    func testAllBlackFrameGetsTheStrongestCurveOnly() {
        let tuning = ClearViewTuning(histogram: histogram([(0...0, 10_000)]))
        XCTAssertEqual(tuning.gamma, ClearViewTuning.strongestGamma, accuracy: 0.000_001)
        XCTAssertEqual(tuning.shadowLift, ClearViewTuning.strongestLift, accuracy: 0.000_001)
    }

    func testNegativeOrInvalidCountsAreIgnored() {
        var bins = histogram([(10...245, 10_000)])
        bins[0] = -50_000
        XCTAssertEqual(ClearViewTuning(histogram: bins), ClearViewTuning(histogram: histogram([(10...245, 10_000)])))
    }
}

final class InspectionCropTests: XCTestCase {
    private typealias Rectangle = VideoSurfaceLayout.Rectangle

    func testCompleteImageMapsToTheWholeFrame() throws {
        // A 1920×1080 frame fitted into a 393-point-wide portrait view.
        let layout = try XCTUnwrap(VideoSurfaceLayout(viewportWidth: 393, viewportHeight: 852,
                                                      geometry: VideoDisplayGeometry(width: 1920, height: 1080, rotationDegrees: 0)))
        let crop = try XCTUnwrap(InspectionCrop(viewportWidth: 393, viewportHeight: 852,
                                                videoFrame: try XCTUnwrap(layout.videoFrame),
                                                frameWidth: 1920, frameHeight: 1080, displayScale: 3))
        XCTAssertEqual(crop.viewRect, try XCTUnwrap(layout.videoFrame))
        XCTAssertEqual(crop.sourceRect.x, 0, accuracy: 0.000_001)
        XCTAssertEqual(crop.sourceRect.y, 0, accuracy: 0.000_001)
        XCTAssertEqual(crop.sourceRect.width, 1920, accuracy: 0.000_001)
        XCTAssertEqual(crop.sourceRect.height, 1080, accuracy: 0.000_001)
        XCTAssertEqual(crop.pixelWidth, 1179)
    }

    func testCentredMagnificationShowsTheMiddleOfTheFrame() throws {
        // A portrait 1080×1920 frame filling a 393×852 view (slightly letterboxed), at 4×.
        let geometry = try XCTUnwrap(VideoDisplayGeometry(width: 1080, height: 1920, rotationDegrees: 0))
        let layout = try XCTUnwrap(VideoSurfaceLayout(viewportWidth: 393, viewportHeight: 852,
                                                      geometry: geometry, zoomScale: 4))
        let crop = try XCTUnwrap(InspectionCrop(viewportWidth: 393, viewportHeight: 852,
                                                videoFrame: try XCTUnwrap(layout.videoFrame),
                                                frameWidth: 1080, frameHeight: 1920, displayScale: 3))
        // The whole view is covered by the image.
        XCTAssertEqual(crop.viewRect, Rectangle(x: 0, y: 0, width: 393, height: 852))
        // A quarter of the frame's width, centred.
        XCTAssertEqual(crop.sourceRect.width, 270, accuracy: 0.001)
        XCTAssertEqual(crop.sourceRect.x + crop.sourceRect.width / 2, 540, accuracy: 0.001)
        XCTAssertEqual(crop.sourceRect.y + crop.sourceRect.height / 2, 960, accuracy: 0.001)
        XCTAssertEqual(crop.pixelWidth, 1179)
        XCTAssertEqual(crop.pixelHeight, 2556)
    }

    func testPannedToAnEdgeTheCropTouchesThatEdge() throws {
        let geometry = try XCTUnwrap(VideoDisplayGeometry(width: 1920, height: 1080, rotationDegrees: 0))
        // Far past the left limit: the layout clamps to the image's left edge.
        let layout = try XCTUnwrap(VideoSurfaceLayout(viewportWidth: 852, viewportHeight: 393, geometry: geometry,
                                                      zoomScale: 8, offsetX: 1_000_000, offsetY: 0))
        let crop = try XCTUnwrap(InspectionCrop(viewportWidth: 852, viewportHeight: 393,
                                                videoFrame: try XCTUnwrap(layout.videoFrame),
                                                frameWidth: 1920, frameHeight: 1080, displayScale: 3))
        XCTAssertEqual(crop.sourceRect.x, 0, accuracy: 0.001)
        XCTAssertEqual(crop.viewRect.x, 0, accuracy: 0.001)
        XCTAssertEqual(crop.viewRect.width, 852, accuracy: 0.001)
    }

    func testOutputSizeIsLimitedWithoutChangingItsShape() throws {
        let frame = Rectangle(x: 0, y: 0, width: 1366, height: 1024)
        let crop = try XCTUnwrap(InspectionCrop(viewportWidth: 1366, viewportHeight: 1024, videoFrame: frame,
                                                frameWidth: 3840, frameHeight: 2160, displayScale: 3, maxPixels: 2048))
        XCTAssertEqual(crop.pixelWidth, 2048)
        XCTAssertEqual(Double(crop.pixelWidth) / Double(crop.pixelHeight), 1366.0 / 1024.0, accuracy: 0.002)
    }

    func testAnImageOutsideTheViewHasNoCrop() {
        let frame = Rectangle(x: 500, y: 0, width: 100, height: 100)
        XCTAssertNil(InspectionCrop(viewportWidth: 400, viewportHeight: 400, videoFrame: frame,
                                    frameWidth: 100, frameHeight: 100, displayScale: 2))
        XCTAssertNil(InspectionCrop(viewportWidth: 400, viewportHeight: 400, videoFrame: Rectangle(x: 0, y: 0, width: 0, height: 10),
                                    frameWidth: 100, frameHeight: 100, displayScale: 2))
    }
}
