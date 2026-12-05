import Foundation

/// When a video switches to lighter rendering, and when frames are drawn that way.
///
/// mpv draws every frame at full quality: Lanczos and Hermite scaling in linear
/// light, dithering and, for HDR video, measuring each frame's brightness for
/// tone mapping. A phone that cannot keep up drops frames. Once frames drop at
/// separate moments within a short time (`FrameDropTally` decides which drops
/// count), the rest of the video plays with mpv's `fast` settings: bilinear
/// scaling, no dithering and no brightness measurement. A single drop, or one
/// burst while a system banner slides in, changes nothing.
///
/// A paused or stepped frame is always drawn at full quality, so a frame being
/// inspected never shows the lighter rendering.
public struct LightRenderingPolicy: Equatable, Sendable {
    /// Moments with dropped frames that choose lighter rendering…
    public static let dropMoments = 3
    /// …when they fall within this many seconds.
    public static let window: Double = 10
    /// Drops closer than this to the moment before belong to it: one stall
    /// drops several frames in a row.
    public static let momentSpacing: Double = 0.5

    /// Lighter rendering was chosen for this video. It stays chosen: full
    /// quality would bring the drops back.
    public private(set) var isChosen = false
    private var moments: [Double] = []

    public init() {}

    /// The tally counted more dropped frames at `now`. Returns true when this
    /// chooses lighter rendering.
    @discardableResult
    public mutating func recordDrops(at now: Double) -> Bool {
        guard !isChosen, now.isFinite else { return false }
        if let last = moments.last {
            // A clock that went back starts over.
            if now < last { moments.removeAll() }
            else if now - last < Self.momentSpacing { return false }
        }
        moments.removeAll { now - $0 > Self.window }
        moments.append(now)
        guard moments.count >= Self.dropMoments else { return false }
        isChosen = true
        moments.removeAll()
        return true
    }

    /// Whether frames are drawn the lighter way now: only while the video plays.
    public func rendersLight(playing: Bool) -> Bool { isChosen && playing }
}
