import Foundation
import Libmpv
import PlayitCore
import UIKit

/// AVFoundation covers native formats first. Only fallback requests use a
/// single software decoder and a shared cache, including metadata requests.
actor MPVMediaProbe {
    static let shared = MPVMediaProbe()

    struct Result {
        var duration: Double?
        var width: Int?
        var height: Int?
        var image: UIImage?
    }

    private final class Cached: NSObject {
        let result: Result
        init(_ result: Result) { self.result = result }
    }

    private let queue = DispatchQueue(label: "app.prism.media-probe", qos: .utility)
    private let cache = NSCache<NSString, Cached>()
    private var pending: [String: Task<Result?, Never>] = [:]
    private var failures: [String: TimeInterval] = [:]

    init() {
        cache.countLimit = 96
        // Frames are kept at grid size, about 1 MB for a 16:9 video.
        cache.totalCostLimit = 64 * 1024 * 1024
    }

    func inspect(_ item: MediaItem, at url: URL) async -> Result? {
        let key = "\(url.path):\(item.modifiedAt.timeIntervalSince1970):\(item.byteCount)"
        if let cached = cache.object(forKey: key as NSString) { return cached.result }
        if let current = pending[key] { return await current.value }
        let now = ProcessInfo.processInfo.systemUptime
        if let retry = failures[key], retry > now { return nil }
        guard pending.count < 12 else { return nil }

        let task = Task.detached(priority: .utility) { [queue] () -> Result? in
            await withCheckedContinuation { continuation in
                queue.async { continuation.resume(returning: Self.probe(url)) }
            }
        }
        pending[key] = task
        let result = await task.value
        pending[key] = nil
        if let result {
            let cost = result.image?.cgImage.map { $0.bytesPerRow * $0.height } ?? 1
            cache.setObject(Cached(result), forKey: key as NSString, cost: cost)
        } else {
            if failures.count >= 512 { failures = failures.filter { $0.value > now } }
            if failures.count >= 512 { failures.removeAll(keepingCapacity: true) }
            failures[key] = ProcessInfo.processInfo.systemUptime + 120
        }
        return result
    }

    /// Scales frames to at most `ThumbnailSizing.maximumLongSide` on the longer
    /// side, never up. Sides are even: with zimg, which MPVKit leaves out,
    /// libmpv 0.37 read past the end of 4:2:0 frames with an odd height.
    /// Tested with libmpv 0.37 on 16:9, 2.39:1, 9:16, rotated, anamorphic and
    /// 4K files.
    static let frameFilter = "lavfi=[scale=w='min(iw,\(ThumbnailSizing.maximumLongSide))':h='min(ih,\(ThumbnailSizing.maximumLongSide))'"
        + ":force_original_aspect_ratio=decrease:force_divisible_by=2]"

    private static func probe(_ url: URL) -> Result? {
        guard url.isFileURL, let player = mpv_create() else { return nil }
        defer { mpv_terminate_destroy(player) }
        // Without these a probe could read user configuration, open a video or
        // audio output, or start playing.
        let required = [
            ("config", "no"), ("terminal", "no"), ("vo", "null"), ("aid", "no"), ("sid", "no"),
            ("hwdec", "no"), ("pause", "yes"), ("keep-open", "yes")
        ]
        // Tuning a libmpv build may leave out. MPVKit builds iOS without Lua, so
        // script options such as `ytdl` do not exist there; requiring one stopped
        // every Matroska and AVI file from getting a thumbnail or a duration.
        let preferred = [
            ("load-scripts", "no"), ("autoload-files", "no"), ("access-references", "no"),
            ("audio-display", "no"), ("vd-lavc-threads", "2"), ("screenshot-sw", "yes")
        ]
        for (key, value) in required {
            guard mpv_set_option_string(player, key, value) >= 0 else { return nil }
        }
        for (key, value) in preferred {
            _ = mpv_set_option_string(player, key, value)
        }
        // Let the decoder hand over a frame no larger than a grid cell needs;
        // the final size below also covers files with non-square sample pixels.
        guard mpv_set_option_string(player, "vf", Self.frameFilter) >= 0,
              mpv_initialize(player) >= 0,
              sendMPVCommand(player, ["loadfile", url.path, "replace"], id: 1) >= 0 else { return nil }

        let deadline = ProcessInfo.processInfo.systemUptime + 6
        var result = Result()
        var requestedImage = false
        while ProcessInfo.processInfo.systemUptime < deadline {
            guard let event = mpv_wait_event(player, 0.1)?.pointee else { break }
            switch event.event_id {
            case MPV_EVENT_FILE_LOADED, MPV_EVENT_VIDEO_RECONFIG:
                readMetadata(into: &result, player: player)
            case MPV_EVENT_PLAYBACK_RESTART:
                readMetadata(into: &result, player: player)
                if !requestedImage, result.width != nil {
                    requestedImage = true
                    // Raw pixels: this FFmpeg build has no PNG or JPEG encoder.
                    if sendMPVCommand(player, ["screenshot-raw", "video"], id: 2) < 0 {
                        return result
                    }
                }
            case MPV_EVENT_COMMAND_REPLY:
                if event.reply_userdata == 1 && event.error < 0 { return nil }
                if event.reply_userdata == 2 {
                    if event.error >= 0, let data = event.data,
                       let frame = MPVRawFrame(data.assumingMemoryBound(to: mpv_event_command.self).pointee.result) {
                        // Large enough to fill a grid cell; list rows scale it down.
                        let side = ThumbnailSizing.gridVideoLongSide(width: frame.image.width, height: frame.image.height)
                        result.image = UIImage(cgImage: frame.image(fitting: side))
                    }
                    return result
                }
            case MPV_EVENT_END_FILE, MPV_EVENT_SHUTDOWN:
                return result.duration == nil && result.width == nil ? nil : result
            default: break
            }
        }
        return result.duration == nil && result.width == nil ? nil : result
    }

    private static func readMetadata(into result: inout Result, player: OpaquePointer) {
        var duration: Double = 0
        if mpv_get_property(player, "duration", MPV_FORMAT_DOUBLE, &duration) >= 0,
           duration.isFinite, duration > 0 {
            result.duration = duration
        }
        guard let width = integer("video-params/w", player), width > 0,
              let height = integer("video-params/h", player), height > 0 else { return }
        let rotation = integer("video-params/rotate", player) ?? 0
        let sideways = rotation % 180 != 0
        result.width = sideways ? height : width
        result.height = sideways ? width : height
    }

    private static func integer(_ property: String, _ player: OpaquePointer) -> Int? {
        var value: Int64 = 0
        return mpv_get_property(player, property, MPV_FORMAT_INT64, &value) >= 0 ? Int(exactly: value) : nil
    }
}
