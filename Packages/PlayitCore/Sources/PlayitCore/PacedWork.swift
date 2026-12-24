import Foundation

/// Work for events that can follow each other quickly, such as the files of a
/// folder that come in one after the other. The first event starts it at once.
/// Those that come meanwhile share the next run, after a rest: four times as
/// long as the work took, so it never keeps the phone busy.
@MainActor
public final class PacedWork {
    private let shortestRest: Duration
    private let work: @MainActor () async -> Void
    private var isDue = false
    private var isRunning = false

    public init(shortestRest: Duration = .milliseconds(200), _ work: @escaping @MainActor () async -> Void) {
        self.shortestRest = shortestRest
        self.work = work
    }

    public func request() {
        isDue = true
        guard !isRunning else { return }
        isRunning = true
        Task {
            while isDue {
                isDue = false
                let start = ContinuousClock.now
                await work()
                try? await Task.sleep(for: max(shortestRest, start.duration(to: .now) * 4))
            }
            isRunning = false
        }
    }
}
