import Darwin
import Foundation
import Libmpv
import os
import PlayitCore
import QuartzCore

/// libmpv is touched only on this queue. No decoder, seek, or file IO runs on the UI thread.
final class MPVEngine {
    struct Metadata: Sendable {
        let duration: Double
        let fps: Double
        let width: Int
        let height: Int
        let displayGeometry: VideoDisplayGeometry?
        let canStepFrames: Bool
    }

    /// What the decoder reports about smooth playback, for the 更多 sheet.
    struct Diagnostics: Sendable, Equatable {
        /// mpv's hardware decoder in use, such as `videotoolbox` or
        /// `videotoolbox-copy`; nil when the video is decoded in software.
        let hardwareDecoder: String?
        /// Frames dropped while playback should have been smooth (see FrameDropTally).
        let droppedFrames: Int
        /// Dropped frames chose lighter rendering for the rest of the video
        /// (see LightRenderingPolicy).
        let lightRendering: Bool
        /// Seconds from opening the player to the first frame on screen. The
        /// controller measures it; the engine starts later than the player opens.
        var firstFrameDelay: Double?
    }

    enum Event: Sendable {
        case loaded(Metadata)
        case time(Double)
        /// The presentation time of a frame on screen while paused or stepping.
        /// Unlike `time`, never a seek's target, which mpv reports until the
        /// seek's first frame is shown.
        case frameShown(Double)
        case firstFrameReady
        case duration(Double)
        case paused(Bool)
        case playbackEnded
        case buffering(Bool)
        case tracks([PlaybackTrack], [PlaybackTrack], Int?, Int?)
        case seekCommitted(UUID, Double, Bool)
        case frameExported(URL)
        case frameExportFailed(String)
        /// The paused frame for the inspection picture, or nil if it could not be read.
        case inspectionFrame(UInt64, MPVRawFrame?)
        case error(String)
        case failed(String)
    }

    private typealias Seek = PlaybackSeekCoordinator.Seek

    private final class WakeupContext {
        weak var engine: MPVEngine?
        init(engine: MPVEngine) { self.engine = engine }
    }

    private let queue = DispatchQueue(label: "app.playit.mpv", qos: .userInteractive)
    private let onEvent: @Sendable (Event) -> Void
    private var handle: OpaquePointer?
    private var retainedWakeupContext: UnsafeMutableRawPointer?
    private var retainedLayer: CAMetalLayer?
    private var fileAccess: PlaybackFileAccess?
    private var loaded = false
    private var stopping = false
    /// Which seek mpv is working on, which one waits, and how slow exact seeks are.
    private var seeks = PlaybackSeekCoordinator()
    private var seekSentAt: (id: UInt64, time: TimeInterval)?
    private var scrubSession: UUID?
    private var commandID: UInt64 = 100
    private var pauseRevision: UInt64 = 0
    private var stepping = false
    /// A forward step plays its frame with mpv's `mute` flag: mpv silences its
    /// audio output for the step and restores the gain when the stepped frame
    /// is shown. A step cut short (by a pause, another step, a seek or the end
    /// of the file) leaves the output silent; see restoreStepGain.
    private var stepMayHaveMuted = false
    /// A jump of several frames is decoding; further jumps wait for it, as mpv's
    /// own frame-back-step does.
    private var stepSeekID: UInt64?
    /// From mpv's SEEK event to its PLAYBACK_RESTART: time-pos is the target.
    private var mpvSeeking = false
    private var mpvPaused = false
    private var suspendedVideoID: Int?
    private var desiredRate: Double = 1
    private var desiredLooping = false
    private var desiredSubtitleScale: Double = 1
    private var refinePreview: DispatchWorkItem?
    private var frameExports: [UInt64: URL] = [:]
    /// Inspection captures in flight: mpv command id → the controller's token.
    private var inspectionCaptures: [UInt64: UInt64] = [:]
    /// Frames for 看清 and 保存原帧 come from the decoder instead of the GPU.
    /// Only in the iOS Simulator: there libplacebo's read-back stops the app.
    /// `pl_tex_download_pbo` imports mpv's image memory as host memory
    /// (VK_EXT_external_memory_host), MoltenVK wraps it with
    /// `newBufferWithBytesNoCopy`, and the Simulator's Metal shares such a
    /// buffer with the Mac over XPC, which traps when the memory is not a whole
    /// region of its own (`_xpc_api_misuse` in `xpc_shmem_create_readonly`).
    /// mpv's `screenshot-sw` copies the decoded frame and converts it with
    /// swscale instead: display aspect applied, but no tone mapping for HDR and
    /// no rotation, which MPVRawFrame applies. Devices read the GPU's frame.
    private var softwareScreenshots = false
    private var desiredClearView = false
    private var startupTime: TimeInterval?
    private var latestPosition = Double.nan
    private var drops = FrameDropTally()
    /// The most frames per second the screen shows, and the video's nominal rate.
    private var displayRate: Double = 60
    private var nominalFrameRate: Double = 0
    private var lightRendering = LightRenderingPolicy()
    /// `libplacebo-opts` as mpv reported it at start, and with the lighter
    /// values added; nil when it cannot be read, and then never changed.
    private var renderingOptions: (full: String, light: String)?
    private var rendersLight = false
    private var pendingLightRendering: DispatchWorkItem?
    private let metrics = Logger(subsystem: "com.playit.app", category: "PlaybackTiming")

    /// Lighter rendering resumes only after playback has continued this long.
    /// A forward frame step plays for one frame, and a step from playing first
    /// pauses: each would otherwise switch back and forth around the stepped frame.
    private static let lightRenderingDelay = 0.3

    /// mpv's `fast` profile (etc/builtin.conf in mpv 0.41: `scale`/`dscale=
    /// bilinear`, `dither=no`, `correct-downscaling=no`, `linear-downscaling=no`,
    /// `sigmoid-upscaling=no`, `hdr-compute-peak=no`) in the libplacebo 7.360
    /// terms vo_gpu_next maps those options to. `cscale` follows `scale` unless
    /// set, so the profile makes chroma bilinear too: `plane_upscaler`. As one
    /// `libplacebo-opts` value it switches with a single redraw of the frame:
    /// each of the seven mpv options would make mpv wait for the renderer and
    /// draw an in-between mix, whose shaders would also need compiling. No
    /// seek, decoder or swapchain change either way.
    private static let lightRenderingOptions =
        "upscaler=bilinear,downscaler=bilinear,plane_upscaler=bilinear,dither=no,skip_anti_aliasing=yes," +
        "disable_linear_scaling=yes,sigmoid=no,peak_detect=no"

    /// Where the renderer keeps compiled shaders, for later players and launches.
    /// `config=no` leaves mpv without a cache folder of its own (options/path.c
    /// gives no platform paths then), so each player compiled every shader again:
    /// GLSL to SPIR-V with shaderc, then SPIR-V to Metal in MoltenVK, before the
    /// first frame, and again on first switching to 看清 or lighter rendering.
    /// libplacebo keys each entry by the shader and the compiler or driver
    /// version, so an update compiles afresh. Under Caches, so iOS may clear it;
    /// mpv removes entries unused for a day once it holds 128 MB (vo_gpu_next.c).
    static let shaderCacheDirectory: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        // UI tests compare opening a video without the cache and from an empty one.
        if arguments.contains("-prism-no-shader-cache") { return nil }
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = caches.appendingPathComponent("MPVShaderCache", isDirectory: true)
        if arguments.contains("-prism-fresh-shader-cache") { try? FileManager.default.removeItem(at: folder) }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return folder.path
    }()

    init(onEvent: @escaping @Sendable (Event) -> Void) {
        self.onEvent = onEvent
    }

    deinit { shutdown() }

    /// - Parameter startPosition: a remembered position. mpv's `start` option seeks
    ///   before the first frame is shown, so a resumed video never flashes frame 0.
    ///   Looping still returns to the file's real start.
    func start(url: URL, layer: CAMetalLayer, fileAccess: PlaybackFileAccess? = nil, startPosition: Double? = nil,
               displayRate: Double = 60) {
        queue.async { [self] in
            guard handle == nil, !stopping else { return }
            if displayRate.isFinite, displayRate > 0 { self.displayRate = displayRate }
            retainedLayer = layer
            self.fileAccess = fileAccess
            startupTime = ProcessInfo.processInfo.systemUptime
            guard let context = mpv_create() else {
                onEvent(.failed(tr("无法创建视频解码器。")))
                return
            }
            handle = context
            do {
                // The official MPVKit moltenvk patch bridges wid to a CAMetalLayer pointer.
                var wid = Int64(Int(bitPattern: Unmanaged.passUnretained(layer).toOpaque()))
                try check(mpv_set_option(context, "wid", MPV_FORMAT_INT64, &wid))
                for (name, value) in [
                    ("vo", "gpu-next"), ("gpu-api", "vulkan"), ("gpu-context", "moltenvk"),
                    ("hwdec", "videotoolbox,videotoolbox-copy"), ("config", "no"), ("terminal", "no"),
                    ("keep-open", "yes"), ("keep-open-pause", "yes"), ("pause", "no"),
                    ("hr-seek", "always"), ("input-default-bindings", "no"),
                    ("keepaspect", "yes"), ("panscan", "0"), ("video-zoom", "0"),
                    ("video-align-x", "0"), ("video-align-y", "0"), ("sub-use-margins", "no"),
                    ("sub-scale-with-window", "no"),
                    ("input-vo-keyboard", "no"), ("load-scripts", "no"),
                    ("subs-match-os-language", "yes"), ("subs-fallback", "yes"),
                    ("access-references", "no"), ("target-prim", "bt.709"), ("target-trc", "srgb"),
                    ("tone-mapping", "bt.2390"),
                    // Without it mpv's iOS audio output (ao_audiounit.m in 0.41)
                    // makes the audio session mix with other apps, and iOS does
                    // not make a mixing app the Now Playing app: AirPods, wired
                    // remotes and Control Center would control another app.
                    ("audio-exclusive", "yes")
                ] {
                    try check(mpv_set_option_string(context, name, value))
                }
                #if targetEnvironment(simulator)
                softwareScreenshots = mpv_set_option_string(context, "screenshot-sw", "yes") >= 0
                #endif
                if let directory = Self.shaderCacheDirectory {
                    // Optional: without it shaders are compiled for each player, as before.
                    _ = mpv_set_option_string(context, "gpu-shader-cache-dir", directory)
                }
                if let startPosition, startPosition.isFinite, startPosition > 0 {
                    // Optional: a rejected value simply starts at the beginning.
                    let value = String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), startPosition)
                    _ = mpv_set_option_string(context, "start", value)
                }
                try check(mpv_initialize(context))
                setDouble("speed", desiredRate)
                setString("loop-file", desiredLooping ? "inf" : "no")
                setDouble("sub-scale", desiredSubtitleScale)
                applyClearView()
                // Unreadable, it is never changed, so full quality can always
                // be restored exactly. Later pairs win, so ours go last.
                renderingOptions = string("libplacebo-opts").map { full in
                    (full: full, light: full.isEmpty ? Self.lightRenderingOptions : full + "," + Self.lightRenderingOptions)
                }
                mpv_request_log_messages(context, "error")
                let observations: [(String, mpv_format)] = [
                    ("time-pos", MPV_FORMAT_DOUBLE), ("duration", MPV_FORMAT_DOUBLE),
                    ("pause", MPV_FORMAT_FLAG), ("paused-for-cache", MPV_FORMAT_FLAG),
                    ("eof-reached", MPV_FORMAT_FLAG), ("track-list", MPV_FORMAT_NONE),
                    ("dwidth", MPV_FORMAT_INT64), ("dheight", MPV_FORMAT_INT64),
                    ("video-out-params/rotate", MPV_FORMAT_INT64),
                    ("video-params/rotate", MPV_FORMAT_INT64),
                    ("aid", MPV_FORMAT_NONE), ("sid", MPV_FORMAT_NONE),
                    ("frame-drop-count", MPV_FORMAT_INT64)
                ]
                for (index, observation) in observations.enumerated() {
                    mpv_observe_property(context, UInt64(index + 1), observation.0, observation.1)
                }
                let callbackContext = Unmanaged.passRetained(WakeupContext(engine: self)).toOpaque()
                retainedWakeupContext = callbackContext
                mpv_set_wakeup_callback(context, { raw in
                    guard let raw else { return }
                    let context = Unmanaged<WakeupContext>.fromOpaque(raw).takeUnretainedValue()
                    context.engine?.scheduleEventDrain()
                }, callbackContext)
                let result = command(["loadfile", url.path, "replace"])
                if result < 0 { throw MPVFailure(code: result) }
                drainEvents()
            } catch {
                onEvent(.failed(tr("无法初始化播放：%@", userMessage(for: error))))
                shutdown()
            }
        }
    }

    func setPaused(_ paused: Bool) {
        queue.async { [self] in
            if paused { pauseRevision &+= 1 }
            let wasStepping = stepping
            stepping = false
            seeks.pictureMoved()
            if !paused {
                // mpv is not paused during a forward step, and would still stop
                // at the stepped frame: pausing first ends the step.
                if wasStepping { setFlag("pause", true) }
                restoreStepGain()
                if flag("eof-reached") { command(["seek", "0", "absolute+exact"]) }
            }
            setFlag("pause", paused)
        }
    }

    /// Gives back the audio gain a forward step cut short left at zero, before
    /// anything plays. Setting `mute` to the value it has changes nothing in
    /// mpv 0.41 (m_config_cache_write_opt skips equal values), so it is flipped
    /// and set back: each change makes mpv compute the gain again
    /// (audio_update_volume). mpv is paused meanwhile, so neither is heard.
    private func restoreStepGain() {
        guard stepMayHaveMuted else { return }
        stepMayHaveMuted = false
        let muted = flag("mute")
        setFlag("mute", !muted)
        setFlag("mute", muted)
    }

    func beginScrubbing(session: UUID) {
        queue.async { [self] in
            cancelPreviewRefinement()
            scrubSession = session
            // A seek mpv is already working on stays; its completion is drained.
            seeks.dropWaiting()
            seeks.pictureMoved()
            stepping = false
            setFlag("pause", true)
        }
    }

    func cancelScrubbing() {
        queue.async { [self] in
            cancelPreviewRefinement()
            scrubSession = nil
            seeks.dropWaiting()
            // Drain any command already sent to mpv before issuing a newer one.
        }
    }

    func seek(to target: Double, session: UUID, commit: Bool, resume: Bool, precisePreview: Bool = true) {
        queue.async { [self] in
            guard loaded, target.isFinite, session == scrubSession, !stopping else { return }
            cancelPreviewRefinement()
            if commit {
                submit(makeSeek(target: target, session: session, exact: true, commit: true, resume: resume))
                return
            }
            // Files whose exact frames decode slowly (long GOPs, usually long
            // videos) preview with keyframes; the rest keep exact previews.
            switch PlaybackSeekPolicy.preview(precise: precisePreview, exactSeeksAreSlow: seeks.exactSeeksAreSlow,
                                              target: target, renderedTime: latestPosition) {
            case .exact:
                submit(makeSeek(target: target, session: session, exact: true))
            case .keyframe:
                submit(makeSeek(target: target, session: session, exact: false))
                scheduleRefinement(target: target, session: session)
            case .waitForRest:
                seeks.dropWaitingPreview()
                scheduleRefinement(target: target, session: session)
            }
        }
    }

    /// Once the pointer rests, the preview becomes the exact frame.
    private func scheduleRefinement(target: Double, session: UUID) {
        let refine = DispatchWorkItem { [weak self] in
            guard let self, self.scrubSession == session else { return }
            self.refinePreview = nil
            self.submit(self.makeSeek(target: target, session: session, exact: true))
        }
        refinePreview = refine
        queue.asyncAfter(deadline: .now() + PlaybackSeekPolicy.refinementDelay, execute: refine)
    }

    private func makeSeek(target: Double, session: UUID, exact: Bool, commit: Bool = false, resume: Bool = false) -> Seek {
        commandID &+= 1
        return Seek(id: commandID, target: max(0, target), session: session, exact: exact,
                    commit: commit, resume: resume, pauseRevision: pauseRevision)
    }

    private func cancelPreviewRefinement() {
        refinePreview?.cancel()
        refinePreview = nil
    }

    private func submit(_ seek: Seek) {
        let previous = seeks.running
        let action = seeks.submit(seek, now: ProcessInfo.processInfo.systemUptime)
        if case .send? = action, let previous, let sent = seekSentAt, sent.id == previous.id {
            let elapsed = (ProcessInfo.processInfo.systemUptime - sent.time) * 1_000
            metrics.debug("Replaced an exact seek still decoding after \(elapsed, format: .fixed(precision: 0)) ms")
        }
        perform(action)
    }

    private func perform(_ action: PlaybackSeekCoordinator.Action?) {
        switch action {
        case .send(let seek)?: send(seek)
        case .finish(let commit)?:
            metrics.debug("Commit reused the exact frame on screen")
            finishCommit(commit)
        case nil: break
        }
    }

    /// Pausing is part of the button action, including a step clamped to the
    /// current frame. Confirm the decoder state even if no seek event follows.
    private func pauseForStep() -> Bool {
        guard loaded, !stopping else { return false }
        pauseRevision &+= 1
        seeks.pictureMoved()
        setFlag("pause", true)
        let paused = flag("pause")
        onEvent(.paused(paused))
        return paused
    }

    func stepFrame(_ direction: Int) {
        queue.async { [self] in
            guard pauseForStep(), seeks.running == nil, stepSeekID == nil else { return }
            stepping = true
            // These commands use decoded video frames / real presentation timestamps,
            // including VFR. There is deliberately no seconds-per-frame approximation.
            // A forward step plays one frame; with `mute` its audio is not heard.
            // mpv applies the gain as its audio output reads samples, and stops
            // reading on pausing at the frame before it restores the gain.
            let forward = direction >= 0
            if forward { stepMayHaveMuted = true }
            let result = command(forward ? ["frame-step", "1", "mute"] : ["frame-back-step"])
            if result < 0 {
                stepping = false
                onEvent(.error(tr("此文件暂时无法逐帧定位：%@", errorDescription(result))))
            }
        }
    }

    /// Moves `count` frames at once with an exact seek to where that frame is
    /// expected from the frame rate: exact for constant frame rate video and
    /// close otherwise (the frame number then shows 约). Presses while a jump is
    /// still decoding are ignored, so a held button never piles up jumps.
    func stepFrames(by count: Int, numbering: FrameNumbering) {
        queue.async { [self] in
            // While mpv seeks, its position is the target, not the frame on screen.
            guard pauseForStep(), seeks.running == nil, stepSeekID == nil, !mpvSeeking,
                  let current = numbering.index(at: double("time-pos") ?? latestPosition) else { return }
            var target = max(0, current + count)
            if let duration = double("duration"), duration > 0,
               let last = numbering.index(at: max(0, duration - 1 / numbering.fps)) {
                target = min(target, last)
            }
            guard target != current else { return }
            stepping = true
            commandID &+= 1
            let id = commandID
            stepSeekID = id
            let time = String(format: "%.9f", locale: Locale(identifier: "en_US_POSIX"), numbering.seekTarget(forIndex: target))
            let result = command(["seek", time, "absolute+exact"], userData: id)
            if result < 0 {
                stepSeekID = nil
                stepping = false
                onEvent(.error(tr("此文件暂时无法逐帧定位：%@", errorDescription(result))))
            }
        }
    }

    func setRate(_ rate: Double) {
        queue.async { [self] in
            desiredRate = rate
            setDouble("speed", rate)
            drops.restart(at: ProcessInfo.processInfo.systemUptime)
        }
    }

    /// Read on demand, so that playback itself sends the interface nothing more.
    func readDiagnostics(_ completion: @escaping @Sendable (Diagnostics?) -> Void) {
        queue.async { [self] in
            guard handle != nil, loaded, !stopping else {
                completion(nil)
                return
            }
            let decoder = string("hwdec-current").flatMap { $0.isEmpty || $0 == "no" ? nil : $0 }
            completion(Diagnostics(hardwareDecoder: decoder, droppedFrames: drops.dropped,
                                   lightRendering: lightRendering.isChosen && renderingOptions != nil))
        }
    }

    /// Once chosen, lighter rendering applies only while the video plays: a
    /// paused or stepped frame is redrawn at full quality at once, and playing
    /// draws lighter again after `lightRenderingDelay`. The drop tally ignores
    /// the second after a resume, while mpv may still prepare the other shaders.
    private func updateRendering() {
        pendingLightRendering?.cancel()
        pendingLightRendering = nil
        guard lightRendering.rendersLight(playing: !mpvPaused && !stepping) else {
            applyRendering(light: false)
            return
        }
        guard !rendersLight else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingLightRendering = nil
            if self.lightRendering.rendersLight(playing: !self.mpvPaused && !self.stepping) {
                self.applyRendering(light: true)
            }
        }
        pendingLightRendering = work
        queue.asyncAfter(deadline: .now() + Self.lightRenderingDelay, execute: work)
    }

    /// Sent without waiting: mpv then waits on its own thread for the renderer
    /// to take the change. mpv runs its queued requests in order, so a frame
    /// read with screenshot-raw after this sees the new value.
    private func applyRendering(light: Bool) {
        guard light != rendersLight, let options = renderingOptions else { return }
        rendersLight = light
        setStringAsync("libplacebo-opts", light ? options.light : options.full)
    }

    func setLooping(_ looping: Bool) {
        queue.async { [self] in
            if looping { configureABLoop(start: nil, end: nil) }
            desiredLooping = looping
            setString("loop-file", looping ? "inf" : "no")
        }
    }

    func setABLoop(start: Double?, end: Double?) {
        queue.async { [self] in configureABLoop(start: start, end: end) }
    }

    /// Scales text subtitles (and ASS, through mpv's default `sub-ass-override=scale`).
    func setSubtitleScale(_ scale: Double) {
        queue.async { [self] in
            guard scale.isFinite, scale > 0 else { return }
            desiredSubtitleScale = scale
            setDouble("sub-scale", scale)
        }
    }

    private func configureABLoop(start: Double?, end: Double?) {
        setString("ab-loop-b", "no")
        guard let start, let end, start.isFinite, end.isFinite, start >= 0, end > start else {
            setString("ab-loop-a", "no")
            return
        }
        desiredLooping = false
        setString("loop-file", "no")
        setDouble("ab-loop-a", start)
        setDouble("ab-loop-b", end)
    }

    func exportCurrentFrame(to url: URL) {
        queue.async { [self] in
            guard loaded, !stopping, frameExports.isEmpty else {
                onEvent(.frameExportFailed(tr("当前画面暂时无法保存，请稍后再试。")))
                return
            }
            commandID &+= 1
            let id = commandID
            frameExports[id] = url
            // mpv draws screenshots with the picture adjustments, and a saved
            // frame is the original: 看清's are off while it is read. The
            // controller has the still picture covering the video meanwhile.
            if desiredClearView { setPictureAdjustments(false) }
            // A saved frame is drawn at full quality. Saving pauses first,
            // but this can run before that pause's event arrives.
            applyRendering(light: false)
            // Raw pixels: MPVKit's FFmpeg has no PNG or JPEG encoder, so
            // `screenshot-to-file` fails for every image format.
            if command(["screenshot-raw", "video"], userData: id) < 0 {
                finishFrameExport(id: id, frame: nil)
            }
        }
    }

    /// Reads the frame on screen at its full resolution, with subtitles as shown,
    /// for the inspection picture. Independent of saving a frame.
    func captureInspectionFrame(token: UInt64) {
        queue.async { [self] in
            guard loaded, !stopping else {
                onEvent(.inspectionFrame(token, nil))
                return
            }
            commandID &+= 1
            let id = commandID
            inspectionCaptures[id] = token
            if command(["screenshot-raw", "subtitles"], userData: id) < 0 {
                inspectionCaptures.removeValue(forKey: id)
                onEvent(.inspectionFrame(token, nil))
            }
        }
    }

    /// 看清 while the video plays: mpv's GPU picture adjustments brighten the
    /// mid-tones and shadows a little and smooth banding in dark gradients. A
    /// paused frame gets the full treatment from the inspection renderer.
    func setClearView(_ on: Bool) {
        queue.async { [self] in
            desiredClearView = on
            applyClearView()
        }
    }

    private func applyClearView() {
        setPictureAdjustments(desiredClearView)
    }

    private func setPictureAdjustments(_ on: Bool) {
        setString("gamma", on ? "18" : "0")
        setString("contrast", on ? "8" : "0")
        setString("brightness", on ? "3" : "0")
        setString("deband", on ? "yes" : "no")
    }

    /// The frame a successful `screenshot-raw` returned, upright.
    private func rawFrame(from event: mpv_event) -> MPVRawFrame? {
        guard event.error >= 0, let data = event.data else { return nil }
        let rotation = softwareScreenshots ? Int(integer("video-out-params/rotate") ?? 0) : 0
        return MPVRawFrame(data.assumingMemoryBound(to: mpv_event_command.self).pointee.result, rotation: rotation)
    }

    private func finishFrameExport(id: UInt64, frame: MPVRawFrame?) {
        guard let url = frameExports.removeValue(forKey: id) else { return }
        if desiredClearView { applyClearView() }
        updateRendering()
        let onEvent = self.onEvent
        // Encoding a 4K frame as PNG takes a moment; keep it off the decoder's queue.
        DispatchQueue.global(qos: .userInitiated).async {
            if let frame, frame.writePNG(to: url),
               ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0 {
                onEvent(.frameExported(url))
            } else {
                try? FileManager.default.removeItem(at: url)
                onEvent(.frameExportFailed(tr("保存当前帧失败。请先暂停在有画面的位置后重试。")))
            }
        }
    }

    func selectAudioTrack(_ id: Int) {
        queue.async { [self] in setString("aid", String(id)) }
    }

    func selectSubtitleTrack(_ id: Int?) {
        queue.async { [self] in setString("sid", id.map(String.init) ?? "no") }
    }

    /// Without a title, mpv lists the track under the name of its file, and
    /// Prism's copy of a picked subtitle has a random one.
    func addSubtitle(_ url: URL, title: String) {
        queue.async { [self] in
            let result = command(["sub-add", url.path, "select", title])
            if result < 0 { onEvent(.error(tr("无法加载字幕：%@", errorDescription(result)))) }
        }
    }

    func suspendVideo(_ suspended: Bool) {
        queue.async { [self] in
            if suspended {
                suspendedVideoID = integer("vid").map(Int.init)
                setString("vid", "no")
            } else {
                setString("vid", suspendedVideoID.map(String.init) ?? "auto")
            }
        }
    }

    func stop(onStopped: (@MainActor @Sendable () -> Void)? = nil) {
        queue.async { [self] in
            stopping = true
            shutdown()
            if let onStopped { DispatchQueue.main.async { onStopped() } }
        }
    }

    /// Sending a seek while mpv still decodes an older one makes mpv abandon
    /// the older one; the coordinator only does that for a slow exact preview.
    private func send(_ seek: Seek) {
        guard handle != nil else {
            seeks.reset()
            return
        }
        seekSentAt = (seek.id, ProcessInfo.processInfo.systemUptime)
        let target = String(format: "%.9f", locale: Locale(identifier: "en_US_POSIX"), seek.target)
        let result = command(["seek", target, seek.exact ? "absolute+exact" : "absolute+keyframes"], userData: seek.id)
        if result < 0 {
            failSeek(tr("无法定位到所选画面：%@", errorDescription(result)))
            return
        }
        // A stalled decoder must not leave the UI permanently stuck in a dragging state.
        // This is a failure deadline, not an artificial preview throttle.
        queue.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.seeks.running?.id == seek.id else { return }
            self.failRunningSeek(tr("此位置解码耗时较长，请稍后重试或选择附近画面。"))
        }
    }

    private func finishSeek() {
        let now = ProcessInfo.processInfo.systemUptime
        let result = seeks.playbackRestarted(now: now)
        guard let finished = result.finished else { return }
        if let sent = seekSentAt, sent.id == finished.id {
            let elapsed = (now - sent.time) * 1_000
            metrics.debug("Seek frame ready in \(elapsed, format: .fixed(precision: 0)) ms. Exact: \(finished.exact)")
        }
        if let next = result.next {
            // A newer target was waiting; it supersedes the finished seek.
            perform(next)
            return
        }
        if finished.commit { finishCommit(finished) }
    }

    private func finishCommit(_ commit: Seek) {
        guard commit.session == scrubSession else { return }
        let position = double("time-pos") ?? commit.target
        let resume = commit.resume && commit.pauseRevision == pauseRevision
        scrubSession = nil
        if resume { restoreStepGain() }
        setFlag("pause", !resume)
        if resume { seeks.pictureMoved() }
        onEvent(.seekCommitted(commit.session, position, resume))
    }

    private func failRunningSeek(_ message: String) {
        guard let running = seeks.running else { return }
        if running.session != scrubSession || (!running.commit && seeks.waiting != nil) {
            perform(seeks.abandonRunning(now: ProcessInfo.processInfo.systemUptime))
        } else {
            failSeek(message)
        }
    }

    private func failSeek(_ message: String) {
        cancelPreviewRefinement()
        seeks.reset()
        scrubSession = nil
        setFlag("pause", true)
        onEvent(.error(message))
    }

    private func scheduleEventDrain() {
        queue.async { [weak self] in self?.drainEvents() }
    }

    private func drainEvents() {
        guard let context = handle else { return }
        while let pointer = mpv_wait_event(context, 0) {
            let event = pointer.pointee
            if event.event_id == MPV_EVENT_NONE { break }
            // All event memory is copied or consumed before the next mpv_wait_event.
            switch event.event_id {
            case MPV_EVENT_FILE_LOADED:
                loaded = true
                publishMetadata()
                publishTracks()
                onEvent(.paused(flag("pause")))
            case MPV_EVENT_VIDEO_RECONFIG:
                // FILE_LOADED may precede initial decoder/output configuration.
                // Refresh real dimensions and frame-step availability once it is ready.
                if loaded { publishMetadata() }
            case MPV_EVENT_PROPERTY_CHANGE:
                guard let raw = event.data else { continue }
                let property = raw.assumingMemoryBound(to: mpv_event_property.self).pointee
                guard let namePointer = property.name else { continue }
                let name = String(cString: namePointer)
                switch name {
                case "time-pos":
                    if property.format == MPV_FORMAT_DOUBLE, let data = property.data {
                        let value = data.assumingMemoryBound(to: Double.self).pointee
                        if value.isFinite {
                            latestPosition = max(0, value)
                            onEvent(.time(latestPosition))
                            if !mpvSeeking, mpvPaused || stepping { onEvent(.frameShown(latestPosition)) }
                        }
                    }
                case "duration":
                    if property.format == MPV_FORMAT_DOUBLE, let data = property.data {
                        let value = data.assumingMemoryBound(to: Double.self).pointee
                        if value.isFinite { onEvent(.duration(max(0, value))) }
                    }
                case "pause":
                    if property.format == MPV_FORMAT_FLAG, let data = property.data {
                        let paused = data.assumingMemoryBound(to: CInt.self).pointee != 0
                        mpvPaused = paused
                        if paused { stepping = false } else { drops.restart(at: ProcessInfo.processInfo.systemUptime) }
                        // A forward frame step plays one frame: still a stepped frame.
                        onEvent(.paused(paused || stepping))
                        updateRendering()
                    }
                case "paused-for-cache":
                    if property.format == MPV_FORMAT_FLAG, let data = property.data {
                        onEvent(.buffering(data.assumingMemoryBound(to: CInt.self).pointee != 0))
                    }
                case "eof-reached":
                    if property.format == MPV_FORMAT_FLAG, let data = property.data,
                       data.assumingMemoryBound(to: CInt.self).pointee != 0 {
                        // Looping naturally crosses EOF; only a real final stop ends a hold.
                        if !desiredLooping { onEvent(.playbackEnded) }
                    }
                case "frame-drop-count":
                    if property.format == MPV_FORMAT_INT64, let data = property.data {
                        let now = ProcessInfo.processInfo.systemUptime
                        let counted = drops.dropped
                        drops.record(total: data.assumingMemoryBound(to: Int64.self).pointee,
                                     at: now, playing: !mpvPaused,
                                     rate: desiredRate, frameRate: nominalFrameRate, displayRate: displayRate)
                        if drops.dropped > counted, lightRendering.recordDrops(at: now) {
                            metrics.debug("Lighter rendering after \(self.drops.dropped) dropped frames")
                            updateRendering()
                        }
                    }
                case "track-list", "aid", "sid": publishTracks()
                case "dwidth", "dheight", "video-out-params/rotate", "video-params/rotate":
                    if loaded { publishMetadata() }
                default: break
                }
            case MPV_EVENT_SEEK:
                mpvSeeking = true
                // Counts only after mpv accepted the running seek's command.
                seeks.seekStarted()
            case MPV_EVENT_PLAYBACK_RESTART:
                if let startupTime {
                    let elapsed = (ProcessInfo.processInfo.systemUptime - startupTime) * 1_000
                    metrics.debug("Initial frame ready in \(elapsed, format: .fixed(precision: 0)) ms")
                    self.startupTime = nil
                    onEvent(.firstFrameReady)
                }
                mpvSeeking = false
                drops.restart(at: ProcessInfo.processInfo.systemUptime)
                // Read before finishSeek, which may start the next seek.
                if mpvPaused || stepping, let shown = double("time-pos"), shown.isFinite {
                    onEvent(.frameShown(max(0, shown)))
                }
                stepSeekID = nil
                finishSeek()
                if let position = double("time-pos"), position.isFinite {
                    latestPosition = max(0, position)
                    onEvent(.time(latestPosition))
                }
            case MPV_EVENT_COMMAND_REPLY:
                let id = event.reply_userdata
                if id != 0, id == stepSeekID {
                    // Success is the PLAYBACK_RESTART that follows.
                    if event.error < 0 {
                        stepSeekID = nil
                        stepping = false
                        onEvent(.error(tr("此文件暂时无法逐帧定位：%@", errorDescription(event.error))))
                    }
                } else if let token = inspectionCaptures.removeValue(forKey: id) {
                    onEvent(.inspectionFrame(token, rawFrame(from: event)))
                } else if frameExports[id] != nil {
                    finishFrameExport(id: id, frame: rawFrame(from: event))
                } else if event.error >= 0 {
                    // mpv has queued this seek; its own seek event follows.
                    _ = seeks.replied(id: id)
                } else if seeks.running?.id == id {
                    failRunningSeek(tr("定位失败：%@", errorDescription(event.error)))
                } else if !seeks.isReplaced(id: id) {
                    onEvent(.error(tr("播放操作失败：%@", errorDescription(event.error))))
                }
            case MPV_EVENT_END_FILE:
                if let raw = event.data {
                    let ended = raw.assumingMemoryBound(to: mpv_event_end_file.self).pointee
                    if ended.error < 0 {
                        loaded = false
                        onEvent(.failed(tr("无法播放此文件，文件可能损坏或编码暂不受支持：%@", errorDescription(ended.error))))
                    }
                }
            case MPV_EVENT_SHUTDOWN:
                loaded = false
                return
            default: break
            }
        }
    }

    private func publishMetadata() {
        // dwidth/dheight alias the post-filter dw/dh values. They include aspect
        // correction, but mpv still carries a separate remaining rotation.
        let geometry = VideoDisplayGeometry.resolve(
            outputWidth: integer("dwidth").map(Double.init) ?? integer("video-out-params/dw").map(Double.init),
            outputHeight: integer("dheight").map(Double.init) ?? integer("video-out-params/dh").map(Double.init),
            outputRotation: integer("video-out-params/rotate").map(Double.init),
            sourceWidth: integer("video-params/dw").map(Double.init) ?? integer("video-params/w").map(Double.init),
            sourceHeight: integer("video-params/dh").map(Double.init) ?? integer("video-params/h").map(Double.init),
            sourceRotation: integer("video-params/rotate").map(Double.init),
            sourceDisplayAspect: double("video-params/aspect")
        )
        let fps = double("container-fps") ?? 0
        nominalFrameRate = fps.isFinite ? fps : 0
        onEvent(.loaded(Metadata(duration: max(0, double("duration") ?? 0),
                                 fps: fps,
                                 width: Int(integer("video-params/w") ?? 0),
                                 height: Int(integer("video-params/h") ?? 0),
                                 displayGeometry: geometry,
                                 canStepFrames: flag("seekable") && (integer("vid") ?? 0) > 0)))
    }

    private func publishTracks() {
        let count = min(Int(integer("track-list/count") ?? 0), 256)
        var audio: [PlaybackTrack] = []
        var subtitles: [PlaybackTrack] = []
        if count > 0 {
            for index in 0..<count {
                let prefix = "track-list/\(index)/"
                guard let id = integer(prefix + "id"), let type = string(prefix + "type") else { continue }
                guard type == "audio" || type == "sub" else { continue }
                let name = string(prefix + "title") ?? (type == "audio" ? tr("音轨 %lld", audio.count + 1) : tr("字幕 %lld", subtitles.count + 1))
                let track = PlaybackTrack(id: Int(id), name: name, language: string(prefix + "lang"), codec: string(prefix + "codec"))
                if type == "audio" { audio.append(track) } else { subtitles.append(track) }
            }
        }
        onEvent(.tracks(audio, subtitles, integer("aid").map(Int.init), integer("sid").map(Int.init)))
    }

    @discardableResult
    private func command(_ arguments: [String], userData: UInt64 = 0) -> Int32 {
        guard let handle else { return -1 }
        return sendMPVCommand(handle, arguments, id: userData)
    }

    private func setFlag(_ name: String, _ value: Bool) {
        guard let handle else { return }
        var raw: CInt = value ? 1 : 0
        mpv_set_property(handle, name, MPV_FORMAT_FLAG, &raw)
    }

    private func setDouble(_ name: String, _ value: Double) {
        guard let handle else { return }
        var raw = value
        mpv_set_property(handle, name, MPV_FORMAT_DOUBLE, &raw)
    }

    private func setString(_ name: String, _ value: String) {
        guard let handle else { return }
        mpv_set_property_string(handle, name, value)
    }

    /// mpv copies the value before returning; the reply event is not needed.
    private func setStringAsync(_ name: String, _ value: String) {
        guard let handle else { return }
        value.withCString { pointer in
            var data: UnsafePointer<CChar>? = pointer
            _ = mpv_set_property_async(handle, 0, name, MPV_FORMAT_STRING, &data)
        }
    }

    private func double(_ name: String) -> Double? {
        guard let handle else { return nil }
        var raw: Double = 0
        return mpv_get_property(handle, name, MPV_FORMAT_DOUBLE, &raw) >= 0 ? raw : nil
    }

    private func integer(_ name: String) -> Int64? {
        guard let handle else { return nil }
        var raw: Int64 = 0
        return mpv_get_property(handle, name, MPV_FORMAT_INT64, &raw) >= 0 ? raw : nil
    }

    private func flag(_ name: String) -> Bool {
        guard let handle else { return false }
        var raw: CInt = 0
        return mpv_get_property(handle, name, MPV_FORMAT_FLAG, &raw) >= 0 && raw != 0
    }

    private func string(_ name: String) -> String? {
        guard let handle, let pointer = mpv_get_property_string(handle, name) else { return nil }
        defer { mpv_free(pointer) }
        return String(cString: pointer)
    }

    private func check(_ code: Int32) throws {
        if code < 0 { throw MPVFailure(code: code) }
    }

    private func errorDescription(_ code: Int32) -> String {
        String(cString: mpv_error_string(code))
    }

    private func shutdown() {
        cancelPreviewRefinement()
        pendingLightRendering?.cancel()
        pendingLightRendering = nil
        loaded = false
        seeks.reset()
        scrubSession = nil
        if let handle {
            mpv_set_wakeup_callback(handle, nil, nil)
            mpv_terminate_destroy(handle)
            self.handle = nil
        }
        if let pointer = retainedWakeupContext {
            Unmanaged<WakeupContext>.fromOpaque(pointer).release()
            retainedWakeupContext = nil
        }
        retainedLayer = nil
        fileAccess = nil
        for url in frameExports.values { try? FileManager.default.removeItem(at: url) }
        frameExports.removeAll()
    }
}

@discardableResult
func sendMPVCommand(_ player: OpaquePointer, _ arguments: [String], id: UInt64) -> Int32 {
    let owned = arguments.map { strdup($0) }
    defer { owned.forEach { free($0) } }
    guard owned.allSatisfy({ $0 != nil }) else { return -2 } // MPV_ERROR_NOMEM
    var pointers = owned.map { $0.map { UnsafePointer<CChar>($0) } }
    pointers.append(nil)
    return pointers.withUnsafeMutableBufferPointer { mpv_command_async(player, id, $0.baseAddress) }
}

private struct MPVFailure: LocalizedError {
    let code: Int32
    var errorDescription: String? { String(cString: mpv_error_string(code)) }
}
