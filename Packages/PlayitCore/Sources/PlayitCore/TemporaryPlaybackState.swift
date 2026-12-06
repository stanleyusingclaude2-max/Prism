import Foundation

/// The speeds a long press on the picture can play at. Chosen in the player's
/// 更多 sheet (长按倍速) and kept across videos.
public enum HoldPlaybackSpeed {
    /// The UserDefaults key of the chosen speed, stored as a Double.
    public static let defaultsKey = "player.holdSpeed"
    public static let choices: [Double] = [1.5, 2, 3]
    public static let standard: Double = 2

    /// The stored speed if it is one of the choices; otherwise 2×. A key that
    /// was never set reads as 0, and another version may have stored a speed
    /// this one does not offer.
    public static func resolve(_ stored: Double) -> Double {
        choices.contains(stored) ? stored : standard
    }
}

/// Keeps a temporary speed gesture separate from the user's persistent speed.
/// A cancelled gesture restores the speed but never starts playback by itself.
public struct TemporaryPlaybackState: Sendable {
    public struct Snapshot: Equatable, Sendable {
        public let rate: Float
        public let isPlaying: Bool

        public init(rate: Float, isPlaying: Bool) {
            self.rate = rate
            self.isPlaying = isPlaying
        }
    }

    private var original: Snapshot?
    public var isActive: Bool { original != nil }

    public init() {}

    /// - Parameter rate: the speed to play at while held (HoldPlaybackSpeed);
    ///   one that is not a usable speed plays at 2×.
    public mutating func begin(originalRate: Float, wasPlaying: Bool,
                               rate: Float = Float(HoldPlaybackSpeed.standard)) -> Snapshot? {
        guard original == nil, originalRate.isFinite, originalRate > 0 else { return nil }
        original = Snapshot(rate: originalRate, isPlaying: wasPlaying)
        let held = rate.isFinite && rate > 0 ? rate : Float(HoldPlaybackSpeed.standard)
        return Snapshot(rate: held, isPlaying: true)
    }

    public mutating func end(reachedEnd: Bool = false) -> Snapshot? {
        guard let saved = original else { return nil }
        original = nil
        return Snapshot(rate: saved.rate, isPlaying: reachedEnd ? false : saved.isPlaying)
    }

    public mutating func cancel() -> Snapshot? {
        guard let saved = original else { return nil }
        original = nil
        return Snapshot(rate: saved.rate, isPlaying: false)
    }
}
