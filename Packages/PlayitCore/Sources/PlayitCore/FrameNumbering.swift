import Foundation

/// Numbers the frame on screen (“第 N 帧”) from its presentation time and the
/// stream's nominal frame rate, and finds where a jump of several frames lands.
///
/// Constant frame rate video has its frames on a grid of 1/fps, so its numbers
/// are exact. The grid's phase is taken from the first frame seen: an audio
/// track that starts first shifts every video frame by the same amount. A frame
/// off that grid (variable frame rate, dropped or repeated frames, a wrong
/// nominal rate) makes every number approximate, shown as “约”.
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
    public private(set) var isApproximate = false
    /// Where frames sit within a period, in [-0.2, 0.8); 0 until a frame is seen.
    public private(set) var phase: Double = 0
    private var hasPhase = false

    /// Nil for rates no video has, which containers report when they do not know.
    public init?(fps: Double) {
        guard fps.isFinite, fps >= 1, fps <= 1_000 else { return nil }
        self.fps = fps
    }

    /// The frame shown at `time`, counted from 0.
    public func index(at time: Double) -> Int? {
        guard time.isFinite, time >= 0 else { return nil }
        // Rounds halfway between grid points, so rounded timestamps keep their frame.
        let position = time * fps - phase + 0.5
        guard position < 1e12 else { return nil }
        return max(0, Int(position.rounded(.down)))
    }

    /// The number shown for the frame at `time`, counted from 1.
    public func number(at time: Double) -> Int? {
        index(at: time).map { $0 + 1 }
    }

    /// The time to seek to (exactly) for frame `index`: half a period before
    /// the frame, plus mpv's tolerance, reaches it and not a neighbour even
    /// when timestamps are rounded.
    public func seekTarget(forIndex index: Int) -> Double {
        let expected = (Double(max(0, index)) + phase) / fps
        return max(0, expected - 0.5 / fps + Self.seekTolerance)
    }

    /// Records a frame shown at `time`. Returns true when numbering changed:
    /// the first frame fixes the grid's phase, and a frame off the grid makes
    /// the numbers approximate.
    @discardableResult
    public mutating func observe(frameAt time: Double) -> Bool {
        guard !isApproximate, time.isFinite, time >= 0 else { return false }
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
        isApproximate = true
        return true
    }
}
