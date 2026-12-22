import AVFoundation
import Combine
import Foundation
import PlayitCore
import UIKit

/// High-frequency playback time, kept apart from the controller's other state.
/// mpv reports a position for nearly every frame; publishing it on the controller
/// would re-render the whole player 24–60 times a second. Only the time label,
/// timeline and drag preview observe this object.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published fileprivate(set) var time: Double = 0
    /// How far a drag across the picture has moved from where it began. It
    /// changes with every finger movement, so it lives here too: on the
    /// controller it would re-render the whole player for each touch sample.
    @Published fileprivate(set) var screenSeekDelta: Double = 0
}

/// UI-facing playback state. All libmpv access is isolated on MPVEngine's serial queue.
@MainActor
final class PlaybackController: ObservableObject {
    let url: URL
    private let fileAccess: PlaybackFileAccess?
    let renderView = MPVRenderView(frame: .zero)
    let clock = PlaybackClock()
    /// The remembered position this session started from, if any.
    let resumedFrom: Double?

    @Published private(set) var duration: Double = 0
    /// The logical position. Views read it through `clock`, never by observing the controller.
    private(set) var currentTime: Double = 0 {
        didSet { publishClock() }
    }
    private(set) var renderedTime: Double = 0
    @Published private(set) var isPlaying = false {
        didSet {
            if oldValue != isPlaying {
                updateAutoLock()
                updateNowPlaying()
                scheduleInspection()
            }
        }
    }
    @Published private(set) var isReady = false
    @Published private(set) var isScrubbing = false {
        didSet {
            if oldValue != isScrubbing {
                updateAutoLock()
                scheduleInspection()
            }
        }
    }
    /// 看清: stays on across videos and launches until it is turned off.
    @Published private(set) var isClearViewOn = UserDefaults.standard.bool(forKey: PlaybackController.clearViewKey)
    static let clearViewKey = "player.clearView"
    @Published private(set) var isScreenSeeking = false
    @Published private(set) var isScreenSeekTouchActive = false
    @Published private(set) var isBuffering = false
    @Published private(set) var isLooping = false
    @Published private(set) var loopStart: Double?
    @Published private(set) var loopEnd: Double?
    @Published private(set) var loopMessage: String?
    @Published private(set) var isExportingFrame = false
    @Published private(set) var didPresentFrame = false
    @Published var exportedFrameURL: URL?
    @Published private(set) var preventsAutoLock = false
    /// Increments each time a non-looping file reaches its end.
    @Published private(set) var playbackEndCount = 0
    @Published var isLocked = false {
        didSet {
            if isLocked {
                cancelTemporaryFastPlayback()
                if isScrubbing { pause() }
            }
        }
    }
    @Published private(set) var playbackRate: Float = 1
    @Published private(set) var isTemporaryFastPlayback = false
    @Published private(set) var isVideoZoomed = false
    @Published var errorMessage: String?
    @Published private(set) var frameStepAvailable = false
    @Published private(set) var nominalFPS: Double = 0
    /// Numbers the paused frame (“第 N 帧”); nil when the frame rate is unknown.
    @Published private(set) var frameNumbering: FrameNumbering?
    /// Frames one press of a frame-step button moves: 1, 5, 10 or 30. Kept
    /// across videos and launches, like 看清.
    @Published private(set) var frameStepSize = PlaybackController.storedFrameStepSize()
    static let frameStepSizes = [1, 5, 10, 30]
    static let frameStepSizeKey = "player.frameStepSize"
    /// Frames a press moves in this video: jumps need the frame rate.
    var frameStepCount: Int { frameNumbering == nil ? 1 : frameStepSize }
    @Published private(set) var videoWidth = 0
    @Published private(set) var videoHeight = 0
    @Published private(set) var displayGeometry: VideoDisplayGeometry?
    @Published private(set) var audioTracks: [PlaybackTrack] = []
    @Published private(set) var subtitleTracks: [PlaybackTrack] = []
    @Published private(set) var selectedAudioTrackID: Int?
    @Published private(set) var selectedSubtitleTrackID: Int?

    /// Views showing the time set this while they are on screen. Hidden controls
    /// do not need a position update for every decoded frame.
    var clockIsLive = true {
        didSet { if clockIsLive && !oldValue { clock.time = currentTime } }
    }
    /// Set by the player view when a list is available: +1 next, -1 previous.
    var onRemoteTrackChange: (@MainActor (Int) -> Void)?

    private lazy var engine = MPVEngine { [weak self] event in
        // Preserve the decoder's event order (in particular final seek -> pause -> time).
        DispatchQueue.main.async { [weak self] in self?.receive(event) }
    }
    private let nowPlaying = NowPlayingSession()
    private var loadRequested = false
    private var audioIsPrepared = false
    private var engineStarted = false
    private var stopped = false
    private var wasPlayingBeforeScrub = false
    private var scrubSession: UUID?
    private var scrubAtEdge = false
    private var screenSeek: ScreenSeekState?
    private var screenSeekSession = ScreenSeekSessionState()
    private var notificationTokens: [NSObjectProtocol] = []
    private var resumeAfterInterruption = false
    private var temporaryPlayback = TemporaryPlaybackState()
    private var reachedEnd = false
    private var isAudioInterrupted = false
    private var idleGrace: Task<Void, Never>?
    private var isInBackground = false
    private var zoom = VideoZoomState()
    /// The paused frame shown from a still picture.
    private var inspection: Inspection?
    private var inspectionToken: UInt64 = 0
    /// The frame on screen when the latest still was requested.
    private var inspectionRequestTime: Double = 0
    private var cropToken: UInt64 = 0
    /// The still the sharp crop on screen was drawn from.
    private var cropInspectionID: UInt64?
    private var inspectionRefresh: Task<Void, Never>?
    private static let inspectionQueue = DispatchQueue(label: "app.playit.inspection", qos: .userInitiated)
    /// When the latest frame step was asked for, and whether it followed another closely.
    private var lastFrameStep: Double = -.infinity
    private var isQuickStepping = false
    /// With 看清 on, a frame save waits until the still covers the video: the
    /// engine switches 看清's playback adjustments off while it reads the frame.
    private var pendingFrameExport: URL?
    private var pendingFrameExportTimeout: Task<Void, Never>?
    /// When the player opened. The engine starts later, once the view is on screen.
    private let openedAt = ProcessInfo.processInfo.systemUptime
    /// Seconds from opening the player to the first frame on screen.
    private(set) var firstFrameDelay: Double?
    private var posterTask: Task<Void, Never>?
    /// The thumbnail appears only once opening takes this long, like the
    /// loading indicator: a quicker first frame would replace it before it
    /// could be seen, as a flash.
    static let posterDelay: Double = 0.3

    init(url: URL, fileAccess: PlaybackFileAccess? = nil, resumePosition: Double? = nil, sourceLongSide: Double? = nil) {
        self.url = url
        self.fileAccess = fileAccess
        self.resumedFrom = resumePosition.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        renderView.videoLayer.sourceLongSide = sourceLongSide
        renderView.onDrawableReady = { [weak self] in self?.attachIfReady() }
        renderView.onViewportSizeChange = { [weak self] in
            self?.cancelScreenSeeking()
            self?.scheduleInspection()
        }
        observeApplication()
        engine.setClearView(isClearViewOn)
    }

    deinit {
        idleGrace?.cancel()
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
    }

    func load() async {
        guard !loadRequested, !stopped else { return }
        guard url.isFileURL else {
            errorMessage = tr("请选择手机中的本地视频文件。")
            return
        }
        loadRequested = true
        do {
            try await PlaybackAudioSession.activate()
        } catch {
            guard !stopped else { return }
            errorMessage = tr("无法启用音频播放：%@", userMessage(for: error))
        }
        audioIsPrepared = true
        attachIfReady()
    }

    /// Starts the engine once there is a place to draw and the audio session
    /// has answered: mpv opens its audio output with the session as it is.
    private func attachIfReady() {
        guard audioIsPrepared, !engineStarted, !stopped,
              renderView.window != nil, renderView.bounds.width > 1, renderView.bounds.height > 1 else { return }
        engineStarted = true
        let displayRate = Double(renderView.window?.screen.maximumFramesPerSecond ?? 60)
        engine.start(url: url, layer: renderView.videoLayer, fileAccess: fileAccess, startPosition: resumedFrom,
                     displayRate: displayRate)
    }

    /// The decoder in use, the frames dropped so far and how long the first
    /// frame took, read when asked: playing publishes nothing for them.
    func readDiagnostics() async -> MPVEngine.Diagnostics? {
        guard engineStarted, !stopped else { return nil }
        var diagnostics: MPVEngine.Diagnostics? = await withCheckedContinuation { continuation in
            engine.readDiagnostics { continuation.resume(returning: $0) }
        }
        diagnostics?.firstFrameDelay = firstFrameDelay
        return diagnostics
    }

    /// While the video opens: the library's thumbnail of it, dimmed, where the
    /// picture will appear, once opening takes long enough to notice. It fades
    /// out over the first frame.
    func showPosterIfSlow(_ poster: CGImage?) {
        guard let poster, !didPresentFrame, !stopped, posterTask == nil else { return }
        let wait = Self.posterDelay - (ProcessInfo.processInfo.systemUptime - openedAt)
        posterTask = Task { @MainActor [weak self] in
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard let self, !Task.isCancelled, !self.didPresentFrame, !self.stopped, self.errorMessage == nil else { return }
            self.renderView.posterPicture = poster
        }
    }

    private func removePoster() {
        posterTask?.cancel()
        if renderView.posterPicture != nil { renderView.posterPicture = nil }
    }

    func recordUserInteraction() {
        guard !stopped, !isInBackground else { return }
        idleGrace?.cancel()
        idleGrace = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(60)) }
            catch { return }
            guard let self, !Task.isCancelled else { return }
            self.idleGrace = nil
            self.updateAutoLock()
        }
        updateAutoLock()
    }

    private func updateAutoLock() {
        let keepAwake = !stopped && !isInBackground && (isPlaying || isScrubbing || idleGrace != nil)
        if keepAwake != preventsAutoLock { preventsAutoLock = keepAwake }
    }

    private func publishClock() {
        // A drag preview stays live even when the controls are hidden.
        guard clockIsLive || isScrubbing else { return }
        if clock.time != currentTime { clock.time = currentTime }
    }

    func togglePlayback() {
        guard isReady, !isScrubbing, !isExportingFrame, !stopped else { return }
        // The button's visible intent wins over the state that existed before the hold.
        let shouldPause = isPlaying
        guard shouldPause || reclaimAudioAfterInterruption() else { return }
        recordUserInteraction()
        cancelTemporaryFastPlayback()
        if !shouldPause { reachedEnd = false }
        engine.setPaused(shouldPause)
        isPlaying = !shouldPause
    }

    func pause() {
        // Nothing plays once stopped, and publishing would only redraw views on their way out.
        guard !stopped else { return }
        cancelTemporaryFastPlayback()
        clearScreenSeeking()
        wasPlayingBeforeScrub = false
        resumeAfterInterruption = false
        if isScrubbing {
            timelineCommitPending = false
            isScrubbing = false
            scrubSession = nil
            currentTime = renderedTime
            engine.cancelScrubbing()
        }
        engine.setPaused(true)
        isPlaying = false
    }

    /// Lets playing again end an audio interruption whose end never arrived.
    /// Since the session no longer mixes (see MPVEngine), another app that starts
    /// audio interrupts the player, and iOS may never report the end: the other
    /// app can keep its session active, and the end is not always sent. Pressing
    /// play takes the audio back, as in other video apps; during a call iOS
    /// refuses, and the player stays paused.
    private func reclaimAudioAfterInterruption() -> Bool {
        guard isAudioInterrupted else { return true }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            return false
        }
        isAudioInterrupted = false
        resumeAfterInterruption = false
        return true
    }

    func beginTemporaryFastPlayback() {
        // Chosen in 更多 (长按倍速); read when the hold starts, so a change applies to the next hold.
        let holdRate = HoldPlaybackSpeed.resolve(UserDefaults.standard.double(forKey: HoldPlaybackSpeed.defaultsKey))
        guard isReady, !isLocked, !isScrubbing, !isExportingFrame, !stopped, reclaimAudioAfterInterruption(),
              let target = temporaryPlayback.begin(originalRate: playbackRate, wasPlaying: isPlaying,
                                                   rate: Float(holdRate)) else { return }
        recordUserInteraction()
        reachedEnd = false
        isTemporaryFastPlayback = true
        playbackRate = target.rate
        engine.setRate(Double(target.rate))
        engine.setPaused(!target.isPlaying)
        isPlaying = target.isPlaying
        updateNowPlaying()
    }

    func endTemporaryFastPlayback() {
        guard let restored = temporaryPlayback.end(reachedEnd: reachedEnd) else { return }
        recordUserInteraction()
        isTemporaryFastPlayback = false
        playbackRate = restored.rate
        engine.setRate(Double(restored.rate))
        let shouldPlay = restored.isPlaying && isReady && !isLocked && !isScrubbing && !stopped && !isAudioInterrupted
        engine.setPaused(!shouldPlay)
        isPlaying = shouldPlay
        updateNowPlaying()
    }

    /// Explicit actions and lifecycle changes restore the original rate without
    /// resuming playback; a later finger-up event consequently becomes a no-op.
    private func cancelTemporaryFastPlayback() {
        guard let restored = temporaryPlayback.cancel() else { return }
        isTemporaryFastPlayback = false
        playbackRate = restored.rate
        engine.setRate(Double(restored.rate))
        engine.setPaused(true)
        isPlaying = false
    }

    private var timelineCommitPending = false

    func beginScrubbing() {
        guard isReady, !stopped, !isScreenSeeking, (!isScrubbing || timelineCommitPending), !isLocked, !isExportingFrame else { return }
        recordUserInteraction()
        cancelTemporaryFastPlayback()
        // Moving the picture needs no audio. During an interruption it is
        // allowed, and the interruption's end then no longer resumes playback.
        resumeAfterInterruption = false
        reachedEnd = false
        let session = UUID()
        scrubSession = session
        scrubAtEdge = false
        // A second drag can start before the previous exact seek finishes.
        // Supersede its session and preserve the original playback intent.
        if !isScrubbing { wasPlayingBeforeScrub = isPlaying }
        timelineCommitPending = false
        isScrubbing = true
        isPlaying = false
        engine.beginScrubbing(session: session)
    }

    func scrub(to seconds: Double) {
        guard isScrubbing, let session = scrubSession, seconds.isFinite else { return }
        let target = clamped(seconds)
        let atEdge = duration > 0 && (target <= 0 || target >= duration)
        if atEdge && !scrubAtEdge { Haptics.edge() }
        scrubAtEdge = atEdge
        currentTime = target
        engine.seek(to: target, session: session, commit: false, resume: false,
                    precisePreview: !wasPlayingBeforeScrub)
    }

    func endScrubbing(at seconds: Double) {
        guard isScrubbing, let session = scrubSession, seconds.isFinite else { return }
        recordUserInteraction()
        let target = clamped(seconds)
        currentTime = target
        timelineCommitPending = true
        // isScrubbing stays true until PLAYBACK_RESTART confirms the selected frame is ready.
        engine.seek(to: target, session: session, commit: true, resume: wasPlayingBeforeScrub)
    }

    /// One exact seek that keeps the current playing/paused state.
    func seek(to seconds: Double) {
        guard seconds.isFinite, isReady, !isScrubbing else { return }
        beginScrubbing()
        endScrubbing(at: seconds)
    }

    /// Starts a resumed video over from its first frame.
    func restartFromBeginning() {
        seek(to: 0)
    }

    var canBeginScreenSeeking: Bool {
        let canEnterScrub = !isScrubbing || (screenSeekSession.isActive && !screenSeekSession.isTouchActive)
        return isReady && !isLocked && !isVideoZoomed && canEnterScrub && !isScreenSeekTouchActive &&
            !isTemporaryFastPlayback && !isExportingFrame && !stopped &&
            duration.isFinite && duration > 0
    }

    @discardableResult
    func beginScreenSeeking(viewportWidth: Double) -> Bool {
        guard canBeginScreenSeeking,
              let state = ScreenSeekState(startTime: currentTime, duration: duration,
                                          viewportWidth: viewportWidth),
              let session = screenSeekSession.begin(wasPlaying: isPlaying) else { return false }
        recordUserInteraction()
        // As for a drag on the timeline (see beginScrubbing).
        resumeAfterInterruption = false
        screenSeek = state
        setScreenSeekDelta(0)
        isScreenSeeking = true
        isScreenSeekTouchActive = true
        reachedEnd = false
        scrubSession = session
        scrubAtEdge = false
        // During a pending commit isPlaying is temporarily false. Preserve the
        // intent saved before the first drag instead of capturing that false.
        wasPlayingBeforeScrub = screenSeekSession.resumePlayback
        isScrubbing = true
        isPlaying = false
        // Replace the session/pending target, but leave an in-flight seek alive.
        // Its completion can then be drained without confusing the next seek.
        engine.beginScrubbing(session: session)
        return true
    }

    func updateScreenSeeking(horizontalTranslation: Double) {
        guard isScreenSeekTouchActive, let state = screenSeek,
              let target = state.target(horizontalTranslation: horizontalTranslation) else { return }
        setScreenSeekDelta(target - state.startTime)
        scrub(to: target)
    }

    func endScreenSeeking(horizontalTranslation: Double, cancelled: Bool = false) {
        guard isScreenSeekTouchActive else { return }
        guard !cancelled, let state = screenSeek,
              let target = state.target(horizontalTranslation: horizontalTranslation) else {
            cancelScreenSeeking()
            return
        }
        setScreenSeekDelta(target - state.startTime)
        screenSeekSession.endTouch()
        // A second drag may start while the final exact frame is still decoding.
        // The preview remains visible, but it no longer owns the user's finger.
        isScreenSeekTouchActive = false
        // Keep the preview state until the decoder confirms this final frame.
        endScrubbing(at: target)
    }

    func cancelScreenSeeking() {
        guard isScreenSeeking else { return }
        // Explicit cancellation invalidates the decoder session and its saved
        // resume intent. Finger-up after rotation/backgrounding cannot revive it.
        pause()
    }

    private func clearScreenSeeking() {
        screenSeek = nil
        screenSeekSession.cancel()
        isScreenSeekTouchActive = false
        isScreenSeeking = false
        setScreenSeekDelta(0)
    }

    private func setScreenSeekDelta(_ delta: Double) {
        if clock.screenSeekDelta != delta { clock.screenSeekDelta = delta }
    }

    func stepFrame(_ direction: Int) {
        guard isReady, frameStepAvailable, !isScrubbing, !isExportingFrame, !stopped else { return }
        recordUserInteraction()
        cancelTemporaryFastPlayback()
        // Inspecting frames during an interruption: its end does not start playback.
        resumeAfterInterruption = false
        // The engine acknowledges pause even when the target is clamped to this frame.
        reachedEnd = false
        noteFrameStep()
        let count = direction < 0 ? -frameStepCount : frameStepCount
        if abs(count) > 1, let frameNumbering {
            engine.stepFrames(by: count, numbering: frameNumbering)
        } else {
            // Single steps use mpv's frame-step commands, exact on any video.
            engine.stepFrame(count < 0 ? -1 : 1)
        }
    }

    /// Teaches the frame numbering where frames sit. Only paused frames count:
    /// past the end of the video track, mpv reports the audio's time instead,
    /// so the last moments of a file are left out too.
    private func observeFrame(at seconds: Double) {
        guard !isPlaying, !reachedEnd, var numbering = frameNumbering,
              duration <= 0 || seconds < duration - 1.5 / numbering.fps,
              numbering.observe(frameAt: seconds) else { return }
        frameNumbering = numbering
    }

    func setFrameStepSize(_ value: Int) {
        guard Self.frameStepSizes.contains(value) else { return }
        frameStepSize = value
        UserDefaults.standard.set(frameStepSize, forKey: Self.frameStepSizeKey)
        recordUserInteraction()
    }

    private static func storedFrameStepSize() -> Int {
        let stored = UserDefaults.standard.integer(forKey: frameStepSizeKey)
        return frameStepSizes.contains(stored) ? stored : 1
    }

    /// A held button or quick taps step faster than a still can be prepared:
    /// the frames then show as decoded, and the still returns once steps stop.
    private func noteFrameStep() {
        let now = ProcessInfo.processInfo.systemUptime
        isQuickStepping = now - lastFrameStep < Self.quickStepInterval
        lastFrameStep = now
        if isQuickStepping { clearInspection() }
    }

    func setRate(_ rate: Float) {
        guard rate.isFinite else { return }
        recordUserInteraction()
        cancelTemporaryFastPlayback()
        playbackRate = min(max(rate, 0.1), 4)
        engine.setRate(Double(playbackRate))
        updateNowPlaying()
    }

    func setLooping(_ looping: Bool) {
        if looping { clearABLoop() }
        isLooping = looping
        engine.setLooping(looping)
    }

    /// Subtitle size relative to mpv's default; 1 is the normal size.
    func setSubtitleScale(_ scale: Double) {
        guard scale.isFinite, scale > 0 else { return }
        engine.setSubtitleScale(scale)
        invalidateSubtitlePicture()
    }

    /// Inspection screenshots include subtitles. A track or scale change
    /// changes their pixels even if the presentation timestamp is unchanged.
    private func invalidateSubtitlePicture() {
        guard wantsInspection else { return }
        clearInspection()
        scheduleInspection(delay: 0.1)
    }

    // MARK: Zoom

    var canZoomVideo: Bool {
        isReady && displayGeometry != nil && !isLocked && !stopped
    }

    /// Applies one pinch increment around an anchor measured from the viewport centre.
    func zoomVideo(by factor: Double, anchorX: Double, anchorY: Double, panX: Double, panY: Double) {
        guard canZoomVideo else { return }
        let viewport = zoomViewport
        zoom.clamp(viewportWidth: viewport.width, viewportHeight: viewport.height, geometry: displayGeometry)
        zoom.pinch(by: factor, anchorX: anchorX, anchorY: anchorY, panX: panX, panY: panY,
                   viewportWidth: viewport.width, viewportHeight: viewport.height, geometry: displayGeometry)
        applyZoom()
    }

    func panVideo(byX dx: Double, y dy: Double) {
        guard zoom.isZoomed, !isLocked, !stopped else { return }
        let viewport = zoomViewport
        zoom.clamp(viewportWidth: viewport.width, viewportHeight: viewport.height, geometry: displayGeometry)
        zoom.pan(byX: dx, y: dy, viewportWidth: viewport.width, viewportHeight: viewport.height,
                 geometry: displayGeometry)
        applyZoom()
    }

    func settleVideoZoom() {
        let viewport = zoomViewport
        zoom.settle(viewportWidth: viewport.width, viewportHeight: viewport.height, geometry: displayGeometry)
        applyZoom()
        recordUserInteraction()
    }

    func resetVideoZoom() {
        guard zoom.isZoomed else { return }
        zoom.reset()
        applyZoom()
        recordUserInteraction()
    }

    /// VoiceOver alternative to pinching: a centred 2× view, or the complete image.
    func toggleAccessibilityZoom() {
        guard canZoomVideo else { return }
        if zoom.isZoomed { zoom.reset() } else { zoom.setCentered(scale: 2) }
        applyZoom()
        recordUserInteraction()
    }

    private var zoomViewport: (width: Double, height: Double) {
        (Double(renderView.bounds.width), Double(renderView.bounds.height))
    }

    private func applyZoom() {
        renderView.zoom = zoom
        renderView.layoutIfNeeded()
        if isVideoZoomed != zoom.isZoomed { isVideoZoomed = zoom.isZoomed }
        // While the fingers move the still picture follows the zoom; the sharp
        // crop is redrawn once they rest.
        scheduleInspection(delay: 0.12)
    }

    // MARK: Inspection picture and 看清

    private struct Inspection {
        let id: UInt64
        let picture: CGImage
        let clearView: Bool
        let time: Double
    }

    /// Hands an immutable image between the processing queue and the main actor.
    private struct ImageBox: @unchecked Sendable {
        let image: CGImage?
    }

    /// Frame steps closer together than this come from a held button or quick taps.
    private static let quickStepInterval: Double = 0.35

    /// A paused, settled frame is shown from a full-resolution still when it is
    /// magnified or 看清 is on; otherwise, and whenever the picture moves, the
    /// video itself is shown.
    private var wantsInspection: Bool {
        isReady && didPresentFrame && !isPlaying && !isScrubbing && !isScreenSeeking && !stopped
            && !isTemporaryFastPlayback && (isClearViewOn || zoom.isZoomed)
    }

    func toggleClearView() {
        isClearViewOn.toggle()
        UserDefaults.standard.set(isClearViewOn, forKey: Self.clearViewKey)
        engine.setClearView(isClearViewOn)
        recordUserInteraction()
        scheduleInspection(delay: 0)
    }

    /// Debounced: frame steps, pauses and zoom changes arrive in bursts.
    private func scheduleInspection(delay: Double = 0.06) {
        inspectionRefresh?.cancel()
        guard wantsInspection else {
            clearInspection()
            return
        }
        inspectionRefresh = Task { [weak self] in
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            self?.refreshInspection()
        }
    }

    private func refreshInspection() {
        guard wantsInspection else {
            clearInspection()
            return
        }
        if isQuickStepping {
            // Wait until the steps stop rather than prepare stills nobody sees.
            let elapsed = ProcessInfo.processInfo.systemUptime - lastFrameStep
            if elapsed < Self.quickStepInterval {
                scheduleInspection(delay: Self.quickStepInterval - elapsed)
                return
            }
            isQuickStepping = false
        }
        if let inspection, inspection.clearView == isClearViewOn, abs(inspection.time - renderedTime) < 0.000_5 {
            renderCrop()
            return
        }
        inspectionToken &+= 1
        // Labelled with the frame on screen now: if a step lands meanwhile, its
        // new time no longer matches and the still is requested again.
        inspectionRequestTime = renderedTime
        engine.captureInspectionFrame(token: inspectionToken)
    }

    private func receiveInspectionFrame(token: UInt64, frame: MPVRawFrame?) {
        guard token == inspectionToken, wantsInspection else { return }
        guard let frame else {
            clearInspection()
            return
        }
        process(frame, time: inspectionRequestTime)
    }

    /// Applies 看清 off the main thread. The picture on screen stays until the
    /// new one is ready, so single frame steps do not flicker.
    private func process(_ frame: MPVRawFrame, time: Double) {
        let clearView = isClearViewOn
        let token = inspectionToken
        Self.inspectionQueue.async { [weak self] in
            let decoded = frame.image(fitting: InspectionRenderer.maxFramePixels)
            let picture = ImageBox(image: InspectionRenderer.shared.picture(from: decoded, clearView: clearView))
            DispatchQueue.main.async { [weak self] in
                self?.showInspection(picture, clearView: clearView, time: time, token: token)
            }
        }
    }

    private func showInspection(_ picture: ImageBox, clearView: Bool, time: Double, token: UInt64) {
        guard token == inspectionToken, wantsInspection, clearView == isClearViewOn else { return }
        guard let picture = picture.image else {
            clearInspection()
            return
        }
        inspection = Inspection(id: token, picture: picture, clearView: clearView, time: time)
        renderView.inspectionPicture = picture
        renderCrop()
        startPendingFrameExport()
    }

    /// Redraws the visible part of a magnified picture at the screen's resolution.
    private func renderCrop() {
        let bounds = renderView.bounds.size
        if let inspection, let crop = renderView.inspectionCrop, cropInspectionID == inspection.id,
           crop.zoom == zoom, crop.viewport == bounds {
            return
        }
        cropToken &+= 1
        let token = cropToken
        guard zoom.isZoomed, let inspection,
              let layout = VideoSurfaceLayout(viewportWidth: Double(bounds.width), viewportHeight: Double(bounds.height),
                                              geometry: displayGeometry, zoomScale: zoom.scale,
                                              offsetX: zoom.offsetX, offsetY: zoom.offsetY),
              let image = layout.videoFrame,
              let region = InspectionCrop(viewportWidth: Double(bounds.width), viewportHeight: Double(bounds.height),
                                          videoFrame: image, frameWidth: inspection.picture.width,
                                          frameHeight: inspection.picture.height,
                                          displayScale: Double(renderView.traitCollection.displayScale)) else {
            renderView.inspectionCrop = nil
            cropInspectionID = nil
            return
        }
        let zoomState = zoom
        let inspectionID = inspection.id
        let source = ImageBox(image: inspection.picture)
        let rect = CGRect(x: region.viewRect.x, y: region.viewRect.y,
                          width: region.viewRect.width, height: region.viewRect.height)
        Self.inspectionQueue.async { [weak self] in
            let crop = ImageBox(image: source.image.flatMap { InspectionRenderer.shared.crop($0, region: region) })
            DispatchQueue.main.async { [weak self] in
                guard let self, token == self.cropToken, let image = crop.image,
                      self.zoom == zoomState, self.renderView.bounds.size == bounds else { return }
                self.cropInspectionID = inspectionID
                self.renderView.inspectionCrop = MPVRenderView.InspectionCropPicture(image: image, zoom: zoomState,
                                                                                    viewport: bounds, rect: rect)
            }
        }
    }

    private func clearInspection() {
        inspectionRefresh?.cancel()
        inspectionRefresh = nil
        // Results still being processed are dropped when they arrive.
        inspectionToken &+= 1
        cropToken &+= 1
        inspection = nil
        cropInspectionID = nil
        if renderView.inspectionPicture != nil { renderView.inspectionPicture = nil }
        if renderView.inspectionCrop != nil { renderView.inspectionCrop = nil }
    }

    private func startPendingFrameExport() {
        pendingFrameExportTimeout?.cancel()
        pendingFrameExportTimeout = nil
        guard let url = pendingFrameExport else { return }
        pendingFrameExport = nil
        engine.exportCurrentFrame(to: url)
    }

    // MARK: A–B loop

    var canMarkLoop: Bool {
        isReady && frameStepAvailable && duration > 0 && !isLocked && !isScrubbing && !isExportingFrame
    }

    func markLoopStart() {
        guard canMarkLoop else { return }
        recordUserInteraction()
        loopStart = clamped(renderedTime)
        loopEnd = nil
        loopMessage = nil
        engine.setABLoop(start: nil, end: nil)
    }

    func markLoopEnd() {
        guard canMarkLoop, let start = loopStart else { return }
        let end = clamped(renderedTime)
        guard end - start >= 0.01 else {
            loopMessage = tr("先定位到 A 点之后的画面，再设 B 点。")
            return
        }
        recordUserInteraction()
        loopEnd = end
        loopMessage = nil
        isLooping = false
        engine.setABLoop(start: start, end: end)
        // Start at A so playback and paused inspection both enter the interval.
        beginScrubbing()
        endScrubbing(at: start)
    }

    func clearABLoop() {
        recordUserInteraction()
        loopStart = nil
        loopEnd = nil
        loopMessage = nil
        engine.setABLoop(start: nil, end: nil)
    }

    // MARK: Frames, tracks, subtitles

    var canExportFrame: Bool {
        isReady && didPresentFrame && displayGeometry != nil && !isLocked && !isScrubbing && !isExportingFrame && !stopped
    }

    func captureCurrentFrame() {
        guard canExportFrame else { return }
        recordUserInteraction()
        pause()
        do {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PrismFrames", isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            removeDayOldFiles(in: directory)
            let name = "Prism-" + UUID().uuidString.prefix(8) + ".png"
            let url = directory.appendingPathComponent(name)
            isExportingFrame = true
            if isClearViewOn && renderView.inspectionPicture == nil {
                // Saved after the still appears (see pendingFrameExport); a
                // still that cannot be made does not hold the save back.
                pendingFrameExport = url
                scheduleInspection(delay: 0)
                pendingFrameExportTimeout?.cancel()
                pendingFrameExportTimeout = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    self?.startPendingFrameExport()
                }
            } else {
                engine.exportCurrentFrame(to: url)
            }
        } catch {
            errorMessage = tr("无法创建图片文件：%@", userMessage(for: error))
        }
    }

    func selectAudioTrack(_ id: Int) {
        guard audioTracks.contains(where: { $0.id == id }) else { return }
        engine.selectAudioTrack(id)
    }

    func selectSubtitleTrack(_ id: Int?) {
        guard id == nil || subtitleTracks.contains(where: { $0.id == id }) else { return }
        engine.selectSubtitleTrack(id)
    }

    func loadExternalSubtitle(_ url: URL) {
        guard ["srt", "ass", "ssa", "vtt"].contains(url.pathExtension.lowercased()) else {
            errorMessage = tr("请选择 SRT、ASS、SSA 或 VTT 字幕文件。")
            return
        }
        Task { [weak self] in
            do {
                // The file may still have to come from iCloud or a server.
                let copy = try await Task.detached(priority: .userInitiated) { try copySubtitle(from: url) }.value
                guard let self, !self.stopped else { return }
                self.engine.addSubtitle(copy, title: url.deletingPathExtension().lastPathComponent)
            } catch {
                self?.errorMessage = tr("无法导入字幕：%@", userMessage(for: error))
            }
        }
    }

    func stop(onStopped: (@MainActor @Sendable () -> Void)? = nil) {
        guard !stopped else { return }
        cancelTemporaryFastPlayback()
        stopped = true
        idleGrace?.cancel()
        idleGrace = nil
        updateAutoLock()
        nowPlaying.deactivate()
        onRemoteTrackChange = nil
        isPlaying = false
        isReady = false
        isScrubbing = false
        clearScreenSeeking()
        clearInspection()
        pendingFrameExport = nil
        pendingFrameExportTimeout?.cancel()
        pendingFrameExportTimeout = nil
        // A thumbnail already shown stays while the player closes or switches.
        posterTask?.cancel()
        scrubSession = nil
        renderView.onDrawableReady = nil
        renderView.onViewportSizeChange = nil
        engine.stop(onStopped: onStopped)
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        notificationTokens.removeAll()
        PlaybackAudioSession.deactivate()
    }

    private func clamped(_ seconds: Double) -> Double {
        min(max(0, seconds), max(0, duration))
    }

    // MARK: System playback controls

    private func activateNowPlayingIfNeeded() {
        guard !stopped, !nowPlaying.isActive else { return }
        let title = (url.lastPathComponent as NSString).deletingPathExtension
        var track: (@MainActor (Int) -> Void)?
        if onRemoteTrackChange != nil {
            track = { [weak self] direction in self?.onRemoteTrackChange?(direction) }
        }
        nowPlaying.activate(title: title, handlers: NowPlayingSession.Handlers(
            play: { [weak self] in self?.remotePlay() },
            pause: { [weak self] in self?.remotePause() },
            toggle: { [weak self] in self?.remoteToggle() },
            seek: { [weak self] position in self?.seek(to: position) },
            track: track
        ))
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        guard !stopped, isReady else { return }
        nowPlaying.update(elapsed: currentTime, duration: duration, rate: Double(playbackRate), isPlaying: isPlaying)
    }

    private func remotePlay() {
        guard !isPlaying, !isInBackground else { return }
        togglePlayback()
    }

    private func remotePause() {
        guard isPlaying else { return }
        togglePlayback()
    }

    private func remoteToggle() {
        if isPlaying { remotePause() } else { remotePlay() }
    }

    // MARK: Decoder events

    private func receive(_ event: MPVEngine.Event) {
        guard !stopped else { return }
        switch event {
        case .loaded(let metadata):
            if !isReady { reachedEnd = false }
            update(\.duration, to: metadata.duration)
            update(\.nominalFPS, to: metadata.fps)
            let numbering = FrameNumbering(fps: metadata.fps)
            if frameNumbering?.fps != numbering?.fps { frameNumbering = numbering }
            update(\.videoWidth, to: metadata.width)
            update(\.videoHeight, to: metadata.height)
            if let geometry = metadata.displayGeometry {
                update(\.displayGeometry, to: Optional(geometry))
                renderView.displayGeometry = geometry
                // Metadata and bounds may change while the decoder is paused.
                // Relayout the existing drawable without waiting for another video frame.
                renderView.setNeedsLayout()
                renderView.layoutIfNeeded()
            }
            update(\.frameStepAvailable, to: metadata.canStepFrames)
            update(\.isReady, to: true)
            activateNowPlayingIfNeeded()
        case .time(let seconds):
            guard seconds.isFinite else { return }
            renderedTime = seconds
            if !isScrubbing { currentTime = seconds }
            // A frame step or a finished seek while paused: show that frame.
            if !isPlaying { scheduleInspection() }
        case .frameShown(let seconds):
            observeFrame(at: seconds)
        case .firstFrameReady:
            didPresentFrame = true
            if firstFrameDelay == nil {
                firstFrameDelay = max(0, ProcessInfo.processInfo.systemUptime - openedAt)
            }
            removePoster()
            scheduleInspection()
        case .duration(let seconds):
            if seconds.isFinite { update(\.duration, to: max(0, seconds)) }
        case .paused(let paused):
            // Every frame step confirms the pause; most confirm what is known.
            update(\.isPlaying, to: !paused && !isScrubbing)
            if paused { scheduleInspection() }
        case .playbackEnded:
            reachedEnd = true
            isPlaying = false
            recordUserInteraction()
            endTemporaryFastPlayback()
            playbackEndCount &+= 1
        case .buffering(let buffering):
            update(\.isBuffering, to: buffering)
        case .tracks(let audio, let subtitles, let audioID, let subtitleID):
            audioTracks = audio
            subtitleTracks = subtitles
            selectedAudioTrackID = audioID
            if selectedSubtitleTrackID != subtitleID {
                selectedSubtitleTrackID = subtitleID
                invalidateSubtitlePicture()
            }
        case .seekCommitted(let session, let position, let resumed):
            guard session == scrubSession else { return }
            if isScreenSeeking, !screenSeekSession.complete(session: session) { return }
            timelineCommitPending = false
            isScrubbing = false
            clearScreenSeeking()
            scrubSession = nil
            currentTime = position
            renderedTime = position
            isPlaying = resumed
            updateNowPlaying()
        case .frameExported(let url):
            isExportingFrame = false
            exportedFrameURL = url
        case .frameExportFailed(let message):
            isExportingFrame = false
            errorMessage = message
        case .inspectionFrame(let token, let frame):
            receiveInspectionFrame(token: token, frame: frame)
        case .error(let message):
            // Invalidate any in-flight commit's saved resume intent too.
            pause()
            errorMessage = message
        case .failed(let message):
            pause()
            errorMessage = message
            isReady = false
            frameStepAvailable = false
            // The error shows over black, not over a picture of the video.
            removePoster()
        }
    }

    /// Assigns only real changes. Any assignment to a published property, even
    /// of the value it already holds, re-renders the whole player.
    private func update<Value: Equatable>(_ property: ReferenceWritableKeyPath<PlaybackController, Value>,
                                          to value: Value) {
        if self[keyPath: property] != value { self[keyPath: property] = value }
    }

    private func observeApplication() {
        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.stopped else { return }
                self.isInBackground = true
                self.idleGrace?.cancel()
                self.idleGrace = nil
                self.pause()
                self.updateAutoLock()
                self.engine.suspendVideo(true)
            }
        })
        notificationTokens.append(center.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.stopped else { return }
                self.isInBackground = false
                self.engine.suspendVideo(false)
            }
        })
        notificationTokens.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            Task { @MainActor [weak self] in
                guard let self, !self.stopped else { return }
                if type == AVAudioSession.InterruptionType.began.rawValue {
                    let wasTemporarilyPlaying = self.isTemporaryFastPlayback
                    let shouldResume = !wasTemporarilyPlaying && self.isPlaying && !self.isScrubbing
                    self.isAudioInterrupted = true
                    self.pause()
                    self.resumeAfterInterruption = shouldResume
                } else if type == AVAudioSession.InterruptionType.ended.rawValue {
                    self.isAudioInterrupted = false
                    if self.resumeAfterInterruption,
                       AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume) {
                        try? AVAudioSession.sharedInstance().setActive(true)
                        self.engine.setPaused(false)
                    }
                    self.resumeAfterInterruption = false
                }
            }
        })
        notificationTokens.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor [weak self] in
                guard let self, !self.stopped else { return }
                self.pause()
            }
        })
    }
}

/// Switches the audio session on when a video opens and off when it closes.
///
/// Both calls return only when the system is done, which wireless headphones
/// can hold up, and they came while the player slides in or out; iOS 27 warns
/// about them on the main thread. One queue for every player keeps their order:
/// a video that follows another ends up with the session on.
private enum PlaybackAudioSession {
    private static let queue = DispatchQueue(label: "com.playit.app.audio-session", qos: .userInitiated)

    static func activate() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async {
                continuation.resume(with: Result {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playback, mode: .moviePlayback)
                    try session.setActive(true)
                })
            }
        }
    }

    static func deactivate() {
        queue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}

/// Copies a subtitle to where the player can read it without the permission
/// that came with the picked file. The copy is written anew instead of cloned:
/// a clone keeps the date of the original, and the clean-up goes by that date.
private func copySubtitle(from url: URL) throws -> URL {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
    let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("SubtitleImports", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let copy = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
    try coordinatedRead(of: url) { try Data(contentsOf: $0) }.write(to: copy)
    removeDayOldFiles(in: directory)
    return copy
}

/// Clears out what earlier sessions left in a folder of temporary files.
private func removeDayOldFiles(in directory: URL) {
    DispatchQueue.global(qos: .utility).async {
        let cutoff = Date().addingTimeInterval(-24 * 60 * 60)
        let urls = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.creationDateKey])
        for url in urls ?? [] {
            if let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate, created < cutoff {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
}
