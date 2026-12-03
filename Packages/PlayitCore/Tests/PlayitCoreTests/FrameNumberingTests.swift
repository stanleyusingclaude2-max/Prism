import XCTest
@testable import PlayitCore

final class FrameNumberingTests: XCTestCase {
    func testRatesNoVideoHasGiveNoNumbers() {
        for fps in [0, -1, 0.5, 1_001, .nan, .infinity] {
            XCTAssertNil(FrameNumbering(fps: fps), "\(fps)")
        }
        XCTAssertNotNil(FrameNumbering(fps: 1))
        XCTAssertNotNil(FrameNumbering(fps: 24_000.0 / 1_001))
        XCTAssertNotNil(FrameNumbering(fps: 1_000))
    }

    func testConstantRateFramesAreNumberedFromOne() throws {
        var numbering = try XCTUnwrap(FrameNumbering(fps: 25))
        for index in 0..<500 {
            let time = Double(index) / 25
            numbering.observe(frameAt: time)
            XCTAssertEqual(numbering.number(at: time), index + 1)
        }
        XCTAssertFalse(numbering.isApproximate)
        XCTAssertEqual(numbering.number(at: 10), 251)
    }

    func testMillisecondTimestampsStayExactForAnHour() throws {
        // Matroska rounds 29.97 fps timestamps to whole milliseconds.
        var numbering = try XCTUnwrap(FrameNumbering(fps: 30_000.0 / 1_001))
        for index in 0..<108_000 {
            let time = (Double(index) * 1_001 / 30).rounded() / 1_000
            numbering.observe(frameAt: time)
            guard numbering.number(at: time) == index + 1 else {
                return XCTFail("frame \(index) at \(time) numbered \(String(describing: numbering.number(at: time)))")
            }
        }
        XCTAssertFalse(numbering.isApproximate)
    }

    func testTruncatedTimestampsKeepTheirFrame() throws {
        // Timestamps cut down to the millisecond sit just before the grid.
        var numbering = try XCTUnwrap(FrameNumbering(fps: 60))
        for index in 1..<3_000 {
            let time = (Double(index) * 1_000 / 60).rounded(.down) / 1_000
            numbering.observe(frameAt: time)
            XCTAssertEqual(numbering.number(at: time), index + 1)
        }
        XCTAssertFalse(numbering.isApproximate)
        XCTAssertLessThan(numbering.phase, 0)
    }

    func testAnAudioTrackStartingFirstShiftsTheGridNotTheNumbers() throws {
        // Video frames start 21.3 ms after time 0; the first frame seen is in the middle.
        var numbering = try XCTUnwrap(FrameNumbering(fps: 30))
        for index in Array(1_000..<1_100) + Array(0..<50) {
            let time = 0.0213 + Double(index) / 30
            numbering.observe(frameAt: time)
            XCTAssertEqual(numbering.number(at: time), index + 1)
        }
        XCTAssertFalse(numbering.isApproximate)
        XCTAssertEqual(numbering.phase, 0.639, accuracy: 1e-9)
    }

    func testAFrameOffTheGridMakesNumbersApproximate() throws {
        var numbering = try XCTUnwrap(FrameNumbering(fps: 30))
        XCTAssertTrue(numbering.observe(frameAt: 0))
        XCTAssertFalse(numbering.observe(frameAt: 1.0 / 30))
        XCTAssertFalse(numbering.isApproximate)
        // Variable frame rate: the next frame comes half a period late.
        XCTAssertTrue(numbering.observe(frameAt: 2.5 / 30))
        XCTAssertTrue(numbering.isApproximate)
        // Numbers are still shown, as estimates.
        XCTAssertEqual(numbering.number(at: 1), 31)
        XCTAssertFalse(numbering.observe(frameAt: 0.5 / 30))
    }

    func testAWrongNominalRateIsNoticed() throws {
        // The container says 25 fps; frames come at 30.
        var numbering = try XCTUnwrap(FrameNumbering(fps: 25))
        var flags: [Bool] = []
        for index in 0..<4 {
            numbering.observe(frameAt: Double(index) / 30)
            flags.append(numbering.isApproximate)
        }
        XCTAssertEqual(flags, [false, false, true, true])
    }

    func testInvalidTimesAreIgnored() throws {
        var numbering = try XCTUnwrap(FrameNumbering(fps: 30))
        XCTAssertFalse(numbering.observe(frameAt: -1))
        XCTAssertFalse(numbering.observe(frameAt: .nan))
        XCTAssertNil(numbering.number(at: -0.5))
        XCTAssertNil(numbering.number(at: .infinity))
        XCTAssertEqual(numbering.number(at: 0), 1)
    }

    /// mpv's exact seek shows the first frame no earlier than 5 ms before the target.
    private func landing(at target: Double, frames: [Double]) -> Int? {
        frames.firstIndex { $0 >= target - 0.005 }
    }

    func testSeekTargetsLandOnTheFrame() throws {
        for fps in [24, 30_000.0 / 1_001, 30, 60, 240] {
            for phase in [-0.15, 0, 0.3, 0.79] {
                var numbering = try XCTUnwrap(FrameNumbering(fps: fps))
                numbering.observe(frameAt: (5 + phase) / fps)
                // The first frame is at 0 even when the others sit just before the grid.
                let frames = (0..<400).map { max(0, (Double($0) + phase) / fps) }
                for index in [0, 1, 2, 10, 100, 399] {
                    let target = numbering.seekTarget(forIndex: index)
                    XCTAssertEqual(landing(at: target, frames: frames), index, "\(fps) fps, phase \(phase), frame \(index)")
                }
            }
        }
    }

    func testSeekTargetsBeforeTheStartGoToTheFirstFrame() throws {
        let numbering = try XCTUnwrap(FrameNumbering(fps: 30))
        XCTAssertEqual(numbering.seekTarget(forIndex: -5), numbering.seekTarget(forIndex: 0))
        XCTAssertGreaterThanOrEqual(numbering.seekTarget(forIndex: 0), 0)
    }
}
