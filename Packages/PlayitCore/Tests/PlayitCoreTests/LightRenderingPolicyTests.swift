import XCTest
import PlayitCore

final class LightRenderingPolicyTests: XCTestCase {
    func testIsolatedDropsKeepFullQuality() {
        var policy = LightRenderingPolicy()
        XCTAssertFalse(policy.recordDrops(at: 10))
        XCTAssertFalse(policy.recordDrops(at: 14))
        XCTAssertFalse(policy.isChosen)
        XCTAssertFalse(policy.rendersLight(playing: true))
    }

    func testOneStallCountsAsOneMoment() {
        var policy = LightRenderingPolicy()
        // A stall drops several frames within a fraction of a second.
        for tick in stride(from: 20.0, to: 20.45, by: 1.0 / 30) {
            XCTAssertFalse(policy.recordDrops(at: tick))
        }
        XCTAssertFalse(policy.isChosen)
        // A second stall a few seconds later is still not enough.
        XCTAssertFalse(policy.recordDrops(at: 24))
        XCTAssertFalse(policy.recordDrops(at: 24.2))
        XCTAssertFalse(policy.isChosen)
    }

    func testRepeatedDropsChooseLighterRenderingOnce() {
        var policy = LightRenderingPolicy()
        XCTAssertFalse(policy.recordDrops(at: 5))
        XCTAssertFalse(policy.recordDrops(at: 5.6))
        XCTAssertTrue(policy.recordDrops(at: 6.2))
        XCTAssertTrue(policy.isChosen)
        // Later drops change nothing more.
        XCTAssertFalse(policy.recordDrops(at: 7))
        XCTAssertTrue(policy.isChosen)
    }

    func testAPhoneThatCannotKeepUpSwitchesWithinASecondAndAHalf() {
        var policy = LightRenderingPolicy()
        // A frame dropped every 200 ms, counted from 1 s after the start.
        var switchedAt: Double?
        for tick in stride(from: 1.0, to: 4, by: 0.2) where switchedAt == nil {
            if policy.recordDrops(at: tick) { switchedAt = tick }
        }
        XCTAssertNotNil(switchedAt)
        XCTAssertLessThanOrEqual(switchedAt ?? .infinity, 2.5)
    }

    func testDropsSpreadWiderThanTheWindowNeverSwitch() {
        var policy = LightRenderingPolicy()
        for tick in stride(from: 0.0, to: 120, by: 6) {
            XCTAssertFalse(policy.recordDrops(at: tick))
        }
        XCTAssertFalse(policy.isChosen)
    }

    func testDropsEveryFourSecondsSwitchAtTheThird() {
        var policy = LightRenderingPolicy()
        XCTAssertFalse(policy.recordDrops(at: 30))
        XCTAssertFalse(policy.recordDrops(at: 34))
        XCTAssertTrue(policy.recordDrops(at: 38))
    }

    func testPausedFramesAreAlwaysFullQuality() {
        var policy = LightRenderingPolicy()
        for tick in [1.0, 2, 3] { policy.recordDrops(at: tick) }
        XCTAssertTrue(policy.isChosen)
        XCTAssertTrue(policy.rendersLight(playing: true))
        XCTAssertFalse(policy.rendersLight(playing: false))
    }

    func testInvalidOrBackwardTimesDoNotSwitch() {
        var policy = LightRenderingPolicy()
        XCTAssertFalse(policy.recordDrops(at: .nan))
        XCTAssertFalse(policy.recordDrops(at: .infinity))
        XCTAssertFalse(policy.recordDrops(at: 50))
        XCTAssertFalse(policy.recordDrops(at: 51))
        // The clock went back: earlier moments no longer count.
        XCTAssertFalse(policy.recordDrops(at: 10))
        XCTAssertFalse(policy.recordDrops(at: 11))
        XCTAssertTrue(policy.recordDrops(at: 12))
    }
}
