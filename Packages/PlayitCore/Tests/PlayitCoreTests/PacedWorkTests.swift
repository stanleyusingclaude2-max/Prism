import XCTest
@testable import PlayitCore

@MainActor
final class PacedWorkTests: XCTestCase {
    func testEventsThatFollowQuicklyShareRunsAndNoneIsForgotten() async throws {
        var events = 0
        var seen: [Int] = []
        let work = PacedWork(shortestRest: .milliseconds(100)) { seen.append(events) }
        for _ in 0..<40 {
            events += 1
            work.request()
            try await Task.sleep(for: .milliseconds(5))
        }
        try await wait { seen.last == 40 }
        XCTAssertEqual(seen.first, 1, "The first one waited.")
        XCTAssertLessThan(seen.count, 20)
        XCTAssertEqual(seen, seen.sorted())
    }

    func testTheRestGrowsWithTheWork() async throws {
        var starts: [ContinuousClock.Instant] = []
        let work = PacedWork(shortestRest: .milliseconds(1)) {
            starts.append(.now)
            try? await Task.sleep(for: .milliseconds(50))
        }
        work.request()
        try await wait { starts.count == 1 }
        work.request()
        try await wait { starts.count == 2 }
        XCTAssertGreaterThanOrEqual(starts[0].duration(to: starts[1]), .milliseconds(250))
    }

    func testItStartsAgainAfterItCameToAnEnd() async throws {
        var runs = 0
        let work = PacedWork(shortestRest: .milliseconds(1)) { runs += 1 }
        work.request()
        try await wait { runs == 1 }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(runs, 1)
        work.request()
        try await wait { runs == 2 }
    }

    private func wait(for condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line) async throws {
        for _ in 0..<1000 where !condition() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(condition(), "It never came.", file: file, line: line)
    }
}
