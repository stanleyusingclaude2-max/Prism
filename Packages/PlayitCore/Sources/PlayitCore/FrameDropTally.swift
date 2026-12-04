import Foundation

/// Counts the frames the player dropped while playback should have been smooth,
/// from mpv's running total (`frame-drop-count`).
///
/// Some drops say nothing about smoothness and are left out: those at a speed
/// other than 1×, where the screen cannot show every frame anyway; those of
/// footage faster than the screen refreshes (120 or 240 fps slow motion); and
/// those just after playback starts, resumes, seeks or changes speed.
public struct FrameDropTally: Equatable, Sendable {
    /// Drops this soon after a start, resume, seek or speed change are left out.
    public static let settleTime: Double = 1

    public private(set) var dropped = 0
    private var lastTotal: Int64 = 0
    private var countsFrom = 0.0

    public init() {}

    /// Playback started, resumed, finished a seek or changed speed at `now`.
    public mutating func restart(at now: Double) {
        guard now.isFinite else { return }
        countsFrom = now + Self.settleTime
    }

    /// mpv's running total became `total`.
    /// - Parameters:
    ///   - frameRate: the video's nominal frame rate; 0 when unknown.
    ///   - displayRate: the most frames per second the screen shows.
    public mutating func record(total: Int64, at now: Double, playing: Bool, rate: Double,
                                frameRate: Double, displayRate: Double) {
        let added = total - lastTotal
        // A smaller total means mpv started counting again.
        lastTotal = total
        guard added > 0, playing, now.isFinite, now >= countsFrom,
              rate.isFinite, abs(rate - 1) < 0.001 else { return }
        if frameRate.isFinite, displayRate.isFinite, frameRate > 0, displayRate > 0,
           frameRate > displayRate + 0.5 { return }
        dropped += Int(clamping: added)
    }
}
