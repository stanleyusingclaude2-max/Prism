import XCTest
@testable import PlayitCore

final class TemporaryPlaybackStateTests: XCTestCase {
    func testPlayingGestureRestoresCustomRateAndPlayback() {
        var state = TemporaryPlaybackState()
        XCTAssertEqual(state.begin(originalRate: 1.5, wasPlaying: true), .init(rate: 2, isPlaying: true))
        XCTAssertTrue(state.isActive)
        XCTAssertEqual(state.end(), .init(rate: 1.5, isPlaying: true))
        XCTAssertFalse(state.isActive)
    }

    func testPausedGestureTemporarilyPlaysAndRestoresPause() {
        var state = TemporaryPlaybackState()
        XCTAssertEqual(state.begin(originalRate: 0.75, wasPlaying: false), .init(rate: 2, isPlaying: true))
        XCTAssertEqual(state.end(), .init(rate: 0.75, isPlaying: false))
    }

    func testRepeatedBeginDoesNotOverwriteOriginalState() {
        var state = TemporaryPlaybackState()
        _ = state.begin(originalRate: 1.25, wasPlaying: false)
        XCTAssertNil(state.begin(originalRate: 2, wasPlaying: true))
        XCTAssertEqual(state.end(), .init(rate: 1.25, isPlaying: false))
    }

    func testBackgroundCancellationRestoresRateWithoutResuming() {
        var state = TemporaryPlaybackState()
        _ = state.begin(originalRate: 1.5, wasPlaying: true)
        XCTAssertEqual(state.cancel(), .init(rate: 1.5, isPlaying: false))
        XCTAssertFalse(state.isActive)
    }

    func testLateReleaseAfterCancellationCannotResume() {
        var state = TemporaryPlaybackState()
        _ = state.begin(originalRate: 1, wasPlaying: true)
        _ = state.cancel()
        XCTAssertNil(state.end())
        XCTAssertNil(state.cancel())
    }

    func testReachingEndDoesNotRestartVideoOnRelease() {
        var state = TemporaryPlaybackState()
        _ = state.begin(originalRate: 0.5, wasPlaying: true)
        XCTAssertEqual(state.end(reachedEnd: true), .init(rate: 0.5, isPlaying: false))
    }

    func testSubsequentGestureUsesItsOwnPlaybackState() {
        var state = TemporaryPlaybackState()
        _ = state.begin(originalRate: 1.5, wasPlaying: true)
        _ = state.end()
        _ = state.begin(originalRate: 0.25, wasPlaying: false)
        XCTAssertEqual(state.end(), .init(rate: 0.25, isPlaying: false))
    }

    func testChosenHoldSpeedPlaysAtThatRateAndRestores() {
        var state = TemporaryPlaybackState()
        XCTAssertEqual(state.begin(originalRate: 1, wasPlaying: false, rate: 3), .init(rate: 3, isPlaying: true))
        XCTAssertEqual(state.end(), .init(rate: 1, isPlaying: false))
        XCTAssertEqual(state.begin(originalRate: 1.25, wasPlaying: true, rate: 1.5), .init(rate: 1.5, isPlaying: true))
        XCTAssertEqual(state.end(), .init(rate: 1.25, isPlaying: true))
    }

    func testUnusableHoldSpeedPlaysAtStandardSpeed() {
        for rate in [Float.nan, .infinity, 0, -2] {
            var state = TemporaryPlaybackState()
            XCTAssertEqual(state.begin(originalRate: 1, wasPlaying: true, rate: rate), .init(rate: 2, isPlaying: true))
        }
    }

    func testStoredHoldSpeedMustBeOneOfTheChoices() {
        XCTAssertEqual(HoldPlaybackSpeed.choices, [1.5, 2, 3])
        for choice in HoldPlaybackSpeed.choices {
            XCTAssertEqual(HoldPlaybackSpeed.resolve(choice), choice)
        }
        // 0 is what UserDefaults returns for a key that was never set.
        for stored in [0, 2.5, 4, -1, .nan, .infinity] {
            XCTAssertEqual(HoldPlaybackSpeed.resolve(stored), 2)
        }
    }

    func testInvalidRatesDoNotCreateSession() {
        for rate in [Float.nan, .infinity, 0, -1] {
            var state = TemporaryPlaybackState()
            XCTAssertNil(state.begin(originalRate: rate, wasPlaying: true))
            XCTAssertFalse(state.isActive)
            XCTAssertNil(state.end())
        }
    }
}
