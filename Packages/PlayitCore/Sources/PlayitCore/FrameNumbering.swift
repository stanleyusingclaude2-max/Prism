import Foundation

/// Estimates the frame ordinal and multi-step seek time on a nominal FPS grid.
/// A timestamp may lie exactly on that grid even when entire frames are missing.
/// Grid alignment alone can never establish a verified presentation ordinal.
public struct FrameNumbering: Equatable, Sendable {
    /// How far, in frame periods, a frame may sit from the grid and still be on
    /// it: containers round timestamps (Matroska to 1 ms, 0.12 of a period at 120 fps).
    public static let tolerance = 0.2
    /// Offsets this far into a period are a slightly early timestamp of the
    /// next frame rather than a late one.
    static let earlyOffset = 0.8
    /// mpv shows the first frame no earlier than this before an exact seek's target.
    static let seekTolerance = 0.005

    public let fps: Double
    /// Diagnostic only. False does not prove a constant frame rate.
    public private(set) var hasOffGridSamples = false
    /// Where frames sit within a period, in [-0.2, 0.8); 0 until a frame is seen.
    public private(set) var phase: Double = 0
    private var hasPhase = false

    /// Nil for rates no video has, which containers report when they do not know.
    public init?(fps: Double) {
        guard fps.isFinite, fps >= 1, fps <= 1_000 else { return nil }
        self.fps = fps
    }

    /// Estimated grid index at `time`, counted from 0.
    public func index(at time: Double) -> Int? {
        guard time.isFinite, time >= 0 else { return nil }
        // Rounds halfway between grid points, so rounded timestamps keep their frame.
        let position = time * fps - phase + 0.5
        guard position < 1e12 else { return nil }
        return max(0, Int(position.rounded(.down)))
    }

    /// Estimated 1-based number. Always label this as an estimate in the UI.
    ///
    /// At the end of a file mpv reports the end itself, a frame period after
    /// the last frame, which stays on screen. `duration`, where it is known,
    /// keeps the number from counting a frame that does not exist.
    public func estimatedNumber(at time: Double, duration: Double = 0) -> Int? {
        guard let index = index(at: time) else { return nil }
        let frames = (duration * fps - phase).rounded()
        guard frames.isFinite, frames >= 1, frames < 1e12 else { return index + 1 }
        return min(index + 1, Int(frames))
    }

    /// The time to seek to (exactly) for frame `index`: half a period before
    /// the frame, plus mpv's tolerance, reaches it and not a neighbour even
    /// when timestamps are rounded.
    public func seekTarget(forIndex index: Int) -> Double {
        let expected = (Double(max(0, index)) + phase) / fps
        return max(0, expected - 0.5 / fps + Self.seekTolerance)
    }

    /// Records a frame shown at `time`. Returns true when numbering changed:
    /// the first frame fixes the phase. Later observations can disprove the grid.
    @discardableResult
    public mutating func observe(frameAt time: Double) -> Bool {
        guard !hasOffGridSamples, time.isFinite, time >= 0 else { return false }
        let position = time * fps
        guard position < 1e12 else { return false }
        var offset = position - position.rounded(.down)
        if offset >= Self.earlyOffset { offset -= 1 }
        guard hasPhase else {
            phase = offset
            hasPhase = true
            return true
        }
        let distance = abs(offset - phase)
        guard min(distance, 1 - distance) > Self.tolerance else { return false }
        hasOffGridSamples = true
        return true
    }
}
