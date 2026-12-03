import Foundation

/// Dragging along the progress bar. Touching the bar goes to that point; then
/// moving the finger up, away from the bar, slows the drag to ½, ¼ and ⅛, so a
/// long video can be searched to the frame. A change of speed never moves the
/// position: from then on the drag is relative to where the finger is.
public struct FineScrubbing: Equatable, Sendable {
    /// Distances above the bar's centre, in points, where ½, ¼ and ⅛ begin;
    /// the first leaves room for a finger that drifts while dragging.
    public static let bands: [Double] = [48, 96, 144]
    public static let speeds: [Double] = [1, 0.5, 0.25, 0.125]
    /// A slower speed ends this far below its band, so a finger resting on a
    /// boundary does not flip between speeds.
    public static let hysteresis: Double = 8

    public private(set) var time: Double
    /// 0 for full speed, then 1, 2 and 3 for ½, ¼ and ⅛.
    public private(set) var level = 0
    private var isRelative = false
    private var anchorX: Double
    private var anchorTime: Double

    public var speed: Double { Self.speeds[level] }

    public init(x: Double, width: Double, duration: Double) {
        time = Self.absoluteTime(x: x, width: width, duration: duration)
        anchorX = x.isFinite ? x : 0
        anchorTime = time
    }

    /// Follows the finger: `x` along the bar, `distanceAbove` how far above it.
    /// Returns true when the speed changed.
    @discardableResult
    public mutating func move(toX x: Double, distanceAbove: Double, width: Double, duration: Double) -> Bool {
        guard x.isFinite, width.isFinite, width > 0, duration.isFinite, duration > 0 else { return false }
        if isRelative {
            let target = anchorTime + (x - anchorX) / width * duration * speed
            time = min(max(target, 0), duration)
            if time != target {
                // At an end: moving back starts moving the position at once.
                anchorX = x
                anchorTime = time
            }
        } else {
            time = Self.absoluteTime(x: x, width: width, duration: duration)
        }
        let newLevel = Self.level(after: level, distanceAbove: distanceAbove.isFinite ? distanceAbove : 0)
        guard newLevel != level else { return false }
        level = newLevel
        isRelative = true
        anchorX = x
        anchorTime = time
        return true
    }

    static func level(after current: Int, distanceAbove: Double) -> Int {
        var level = current
        while level < bands.count, distanceAbove >= bands[level] { level += 1 }
        while level > 0, distanceAbove < bands[level - 1] - hysteresis { level -= 1 }
        return level
    }

    private static func absoluteTime(x: Double, width: Double, duration: Double) -> Double {
        guard x.isFinite, width.isFinite, width > 0, duration.isFinite, duration > 0 else { return 0 }
        return min(max(x / width, 0), 1) * duration
    }
}
