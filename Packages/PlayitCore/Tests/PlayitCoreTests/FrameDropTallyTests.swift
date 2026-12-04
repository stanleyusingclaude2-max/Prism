import PlayitCore
import XCTest

final class FrameDropTallyTests: XCTestCase {
    private func record(_ tally: inout FrameDropTally, _ total: Int64, at now: Double, playing: Bool = true,
                        rate: Double = 1, frameRate: Double = 30, displayRate: Double = 60) {
        tally.record(total: total, at: now, playing: playing, rate: rate, frameRate: frameRate, displayRate: displayRate)
    }

    func testCountsDropsDuringSteadyNormalSpeedPlayback() {
        var tally = FrameDropTally()
        tally.restart(at: 10)
        record(&tally, 2, at: 12)
        record(&tally, 5, at: 13)
        XCTAssertEqual(tally.dropped, 5)
    }

    func testIgnoresDropsJustAfterARestart() {
        var tally = FrameDropTally()
        tally.restart(at: 10)
        record(&tally, 3, at: 10.5)
        XCTAssertEqual(tally.dropped, 0)
        // Only drops after the settle time count, not the earlier ones again.
        record(&tally, 4, at: 11.2)
        XCTAssertEqual(tally.dropped, 1)
    }

    func testIgnoresDropsAtOtherSpeedsAndWhilePaused() {
        var tally = FrameDropTally()
        record(&tally, 10, at: 5, rate: 2)
        record(&tally, 12, at: 6, rate: 0.5)
        record(&tally, 13, at: 7, playing: false)
        XCTAssertEqual(tally.dropped, 0)
        record(&tally, 14, at: 8)
        XCTAssertEqual(tally.dropped, 1)
    }

    func testIgnoresFootageFasterThanTheScreen() {
        var tally = FrameDropTally()
        record(&tally, 30, at: 5, frameRate: 120, displayRate: 60)
        record(&tally, 60, at: 6, frameRate: 240, displayRate: 120)
        XCTAssertEqual(tally.dropped, 0)
        record(&tally, 61, at: 7, frameRate: 120, displayRate: 120)
        record(&tally, 62, at: 8, frameRate: 0, displayRate: 60)
        XCTAssertEqual(tally.dropped, 2)
    }

    func testASmallerTotalStartsOver() {
        var tally = FrameDropTally()
        record(&tally, 8, at: 5)
        record(&tally, 2, at: 6)
        record(&tally, 3, at: 7)
        XCTAssertEqual(tally.dropped, 9)
    }

    func testRejectsNonFiniteInput() {
        var tally = FrameDropTally()
        tally.restart(at: .nan)
        record(&tally, 1, at: .infinity)
        record(&tally, 2, at: 5, rate: .nan)
        XCTAssertEqual(tally.dropped, 0)
        record(&tally, 3, at: 6)
        XCTAssertEqual(tally.dropped, 1)
    }
}
