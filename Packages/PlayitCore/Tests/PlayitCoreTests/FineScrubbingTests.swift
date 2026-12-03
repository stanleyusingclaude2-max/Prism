import XCTest
@testable import PlayitCore

final class FineScrubbingTests: XCTestCase {
    // A 200-point bar over a 100-second video: one point is half a second.
    private let width = 200.0
    private let duration = 100.0

    func testOnTheBarTheFingerSetsThePosition() {
        var scrubbing = FineScrubbing(x: 50, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 25)
        XCTAssertFalse(scrubbing.move(toX: 100, distanceAbove: 0, width: width, duration: duration))
        XCTAssertEqual(scrubbing.time, 50)
        scrubbing.move(toX: 260, distanceAbove: 20, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 100)
        XCTAssertEqual(scrubbing.speed, 1)
    }

    func testMovingUpSlowsTheDragWithoutAJump() {
        var scrubbing = FineScrubbing(x: 100, width: width, duration: duration)
        XCTAssertTrue(scrubbing.move(toX: 100, distanceAbove: 50, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 0.5)
        XCTAssertEqual(scrubbing.time, 50)
        scrubbing.move(toX: 140, distanceAbove: 50, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 60)

        XCTAssertTrue(scrubbing.move(toX: 140, distanceAbove: 100, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 0.25)
        scrubbing.move(toX: 180, distanceAbove: 100, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 65)

        XCTAssertTrue(scrubbing.move(toX: 180, distanceAbove: 150, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 0.125)
        scrubbing.move(toX: 196, distanceAbove: 150, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 66)
    }

    func testBackOnTheBarFullSpeedContinuesFromThePosition() {
        var scrubbing = FineScrubbing(x: 100, width: width, duration: duration)
        scrubbing.move(toX: 100, distanceAbove: 150, width: width, duration: duration)
        scrubbing.move(toX: 116, distanceAbove: 150, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 51)
        XCTAssertTrue(scrubbing.move(toX: 116, distanceAbove: 0, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 1)
        XCTAssertEqual(scrubbing.time, 51, "no jump to the finger")
        scrubbing.move(toX: 120, distanceAbove: 0, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 53)
    }

    func testABoundaryDoesNotFlipTheSpeed() {
        var scrubbing = FineScrubbing(x: 100, width: width, duration: duration)
        XCTAssertFalse(scrubbing.move(toX: 100, distanceAbove: 45, width: width, duration: duration))
        XCTAssertTrue(scrubbing.move(toX: 100, distanceAbove: 49, width: width, duration: duration))
        XCTAssertFalse(scrubbing.move(toX: 100, distanceAbove: 44, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 0.5)
        XCTAssertTrue(scrubbing.move(toX: 100, distanceAbove: 39, width: width, duration: duration))
        XCTAssertEqual(scrubbing.speed, 1)
    }

    func testAFastLiftGoesStraightToTheSlowestSpeed() {
        var scrubbing = FineScrubbing(x: 100, width: width, duration: duration)
        XCTAssertTrue(scrubbing.move(toX: 100, distanceAbove: 200, width: width, duration: duration))
        XCTAssertEqual(scrubbing.level, 3)
        XCTAssertEqual(scrubbing.speed, 0.125)
    }

    func testAtAnEndMovingBackMovesAtOnce() {
        var scrubbing = FineScrubbing(x: 100, width: width, duration: duration)
        scrubbing.move(toX: 100, distanceAbove: 50, width: width, duration: duration)
        scrubbing.move(toX: -400, distanceAbove: 50, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 0)
        scrubbing.move(toX: -380, distanceAbove: 50, width: width, duration: duration)
        XCTAssertEqual(scrubbing.time, 5)
    }

    func testInvalidInputIsIgnored() {
        var scrubbing = FineScrubbing(x: 10, width: 0, duration: duration)
        XCTAssertEqual(scrubbing.time, 0)
        XCTAssertFalse(scrubbing.move(toX: .nan, distanceAbove: 200, width: width, duration: duration))
        XCTAssertFalse(scrubbing.move(toX: 50, distanceAbove: 200, width: width, duration: 0))
        XCTAssertEqual(scrubbing.speed, 1)
    }
}
