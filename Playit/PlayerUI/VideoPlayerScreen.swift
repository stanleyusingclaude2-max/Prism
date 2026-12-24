import SwiftUI
import UIKit
import UniformTypeIdentifiers
import PlayitCore

/// What happens when a video reaches its end. Kept as a preference across videos.
enum PlaybackEndAction: String, CaseIterable, Identifiable {
    case stop, loop, next

    var id: String { rawValue }
    var title: String {
        switch self {
        case .stop: return tr("停在末尾")
        case .loop: return tr("单条循环")
        case .next: return tr("播放下一个")
        }
    }
}

/// Subtitle size choices; the value multiplies mpv's default text size.
enum SubtitleSize: CaseIterable, Identifiable {
    case small, standard, large, extraLarge

    var id: Double { scale }
    var scale: Double {
        switch self {
        case .small: return 0.8
        case .standard: return 1
        case .large: return 1.3
        case .extraLarge: return 1.6
        }
    }
    var title: String {
        switch self {
        case .small: return tr("小")
        case .standard: return tr("标准")
        case .large: return tr("大")
        case .extraLarge: return tr("特大")
        }
    }
}

@MainActor
struct VideoPlayerScreen: View {
    let entry: PlaybackEntry
    let entries: [PlaybackEntry]
    let index: Int
    let onFullscreenChange: (Bool) -> Void
    let onAutoLockChange: (Bool) -> Void
    let onSelect: (Int) -> Void
    let onSaveExternal: () async throws -> Void
    let onDelete: () async throws -> Void
    /// The deleted video was not the only one, and another one takes its place.
    let onDeleted: () -> Void
    let onMetadata: (Double, Int, Int) -> Void
    let onPlaybackPosition: (Double, Double) -> Void
    private var item: MediaItem { entry.item }
    @StateObject private var controller: PlaybackController
    @Binding private var orientationSession: UUID?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.windowButtonRoom) private var windowButtonRoom
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("player.endAction") private var endAction: PlaybackEndAction = .stop
    @AppStorage("player.subtitleScale") private var subtitleScale: Double = 1
    @State private var chrome = PlaybackChromeState(autoHideDelay: 3)
    @State private var autoHideTask: Task<Void, Never>?
    @State private var timerGeneration: UInt64 = 0
    @State private var showsOptions = false
    @State private var showsSubtitleImporter = false
    @State private var pendingSubtitleImport = false
    @State private var showsGestureGuide = false
    @State private var pendingGestureGuide = false
    @State private var pendingABEditor = false
    @State private var pendingDeletion = false
    @State private var pendingVideoSelection: Int?
    @State private var isSwitchingVideo = false
    @State private var waitsForOptionsDismissal = false
    @State private var framePresentation: FramePresentation?
    @State private var externalSaveState: ExternalSaveState = .available
    @State private var isFullscreen = false
    @State private var interfaceIsLandscape = false
    /// How much of the top belongs to the time and the battery while they show,
    /// and the size of the screen this was seen on.
    @State private var timeRow = (screen: CGSize.zero, height: CGFloat.zero)
    @State private var showsABEditor = false
    @State private var showsRatePicker = false
    /// Below 1 while the finger is held above the progress bar: ½, ¼ or ⅛.
    @State private var scrubSpeed: Double = 1
    @State private var showsLoadingIndicator = false
    @State private var showsResumeNotice = false
    @State private var resumeNoticeTask: Task<Void, Never>?
    @State private var notice: String?
    @State private var noticeTask: Task<Void, Never>?
    @State private var showsUnlockButton = true
    @State private var unlockButtonTask: Task<Void, Never>?

    private static let rates: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]

    init(entry: PlaybackEntry, entries: [PlaybackEntry], index: Int, startsFullscreen: Bool,
         resumePosition: Double?, orientationSession: Binding<UUID?>,
         onFullscreenChange: @escaping (Bool) -> Void, onAutoLockChange: @escaping (Bool) -> Void,
         onSelect: @escaping (Int) -> Void, onSaveExternal: @escaping () async throws -> Void,
         onDelete: @escaping () async throws -> Void, onDeleted: @escaping () -> Void,
         onMetadata: @escaping (Double, Int, Int) -> Void,
         onPlaybackPosition: @escaping (Double, Double) -> Void) {
        self.entry = entry
        self.entries = entries
        self.index = index
        self.onFullscreenChange = onFullscreenChange
        self.onAutoLockChange = onAutoLockChange
        self.onSelect = onSelect
        self.onSaveExternal = onSaveExternal
        self.onDelete = onDelete
        self.onDeleted = onDeleted
        self.onMetadata = onMetadata
        self.onPlaybackPosition = onPlaybackPosition
        _orientationSession = orientationSession
        _isFullscreen = State(initialValue: startsFullscreen)
        let pixels = [entry.item.pixelWidth ?? 0, entry.item.pixelHeight ?? 0].max() ?? 0
        _controller = StateObject(wrappedValue: PlaybackController(
            url: entry.url, fileAccess: entry.fileAccess, resumePosition: resumePosition,
            sourceLongSide: pixels > 0 ? Double(pixels) : nil))
    }

    private var playerLayout: some View {
        NavigationStack {
            GeometryReader { geometry in
                let screen = geometry.size
                let safeArea = effectiveSafeArea(geometry.safeAreaInsets, screen: screen)
                let landscape = screen.width > screen.height
                videoViewport(safeArea: safeArea, topRowArea: besideWindowButtons(safeArea, in: geometry),
                              isLandscapeInterface: landscape, picture: pictureFrame(in: screen))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.black)
                    .onChange(of: landscape, initial: true) { _, value in
                        interfaceIsLandscape = value
                        applySubtitleScale()
                    }
                    .onChange(of: systemTopInset(geometry.safeAreaInsets), initial: true) { _, top in
                        if top > 0 && !hidesStatusBar { timeRow = (screen, top) }
                    }
            }
            .background(.black)
            // The video always uses the whole screen; only the controls respect
            // the safe area, so showing or hiding them never moves the picture.
            .ignoresSafeArea(.container, edges: .all)
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(Theme.accent)
        .appTextStyle()
        .preferredColorScheme(.dark)
        .statusBarHidden(hidesStatusBar)
        .persistentSystemOverlays(controlsAreVisible ? .automatic : .hidden)
    }

    /// The time and the battery come and go with the controls. An iPhone held
    /// sideways has no height for them. An iPad has, and an open iPhone Duo shows
    /// them at the side, in a column that stayed empty without them.
    private var hidesStatusBar: Bool {
        (interfaceIsLandscape && verticalSizeClass == .compact) || controller.isLocked || !controlsAreVisible
    }

    // Split into short modifier chains: each opaque property is a separate
    // type-checking boundary for the compiler.
    private var playerWithTasks: some View {
        playerLayout
        .task { await controller.load() }
        .task { controller.showPosterIfSlow(await openingPoster()) }
        .task(id: needsLoadingIndicator) {
            guard needsLoadingIndicator else {
                showsLoadingIndicator = false
                return
            }
            // Local files usually open within a few hundred milliseconds; an
            // immediate spinner would only flash.
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            showsLoadingIndicator = true
        }
        .onAppear {
            controller.recordUserInteraction()
            if entries.count > 1 {
                controller.onRemoteTrackChange = { direction in selectVideo(index + direction) }
            }
            refreshChrome(reveal: true)
        }
        .onChange(of: chromeContext, initial: true) { _, _ in refreshChrome() }
        .onChange(of: controlsAreVisible, initial: true) { _, visible in controller.clockIsLive = visible }
        .onChange(of: controller.preventsAutoLock, initial: true) { _, active in onAutoLockChange(active) }
    }

    private var playerWithLifecycle: some View {
        playerWithTasks
        .onChange(of: controller.isReady) { _, ready in
            guard ready else { return }
            reportMetadata()
            applyEndAction()
            applySubtitleScale()
            presentResumeNoticeIfNeeded()
        }
        .onChange(of: controller.displayGeometry) { _, geometry in
            reportMetadata()
            applySubtitleScale()
            if isFullscreen, geometry?.fullscreenOrientation == .portrait {
                // Landscape mode carries over only between landscape videos.
                exitFullscreen()
            } else {
                synchronizeFullscreenOrientation()
            }
        }
        .onChange(of: controller.duration) { _, duration in
            if controller.isReady && duration > 0 { reportMetadata() }
        }
        .onChange(of: controller.isScrubbing) { _, scrubbing in
            // However a drag ends, the next one starts at full speed.
            if !scrubbing { scrubSpeed = 1 }
        }
        .onChange(of: controller.isLocked) { _, locked in
            if locked {
                showsABEditor = false
                showsRatePicker = false
                revealUnlockButton()
            } else {
                refreshChrome(reveal: true)
            }
        }
        .onChange(of: controller.playbackEndCount) { _, _ in handlePlaybackEnded() }
        .onChange(of: controller.loopEnd) { _, end in
            // Clearing an A–B interval returns to the chosen end-of-video behavior.
            if end == nil { applyEndAction() }
        }
        .onChange(of: endAction) { _, _ in applyEndAction() }
        .onChange(of: subtitleScale) { _, _ in applySubtitleScale() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { savePlaybackPosition() }
            if phase == .active { refreshChrome(reveal: true) }
        }
        .onChange(of: controller.failureMessage) { _, failure in
            // VoiceOver would not notice the card that now says so.
            if let failure { announce(tr("无法打开视频") + "\n" + failure) }
        }
        .onDisappear {
            cancelAutoHide()
            if isSwitchingVideo {
                // The next video takes over; a landscape session stays with it.
                isSwitchingVideo = false
                return
            }
            // A document picker may cover the player temporarily.
            guard !isPresentingOptions else { return }
            savePlaybackPosition()
            restoreOrientation()
            controller.stop()
            onAutoLockChange(false)
        }
    }

    var body: some View {
        playerWithLifecycle
        .sheet(isPresented: $showsOptions, onDismiss: optionsDidDismiss) {
            PlaybackOptionsSheet(controller: controller, entry: entry, entries: entries, index: index,
                                 endAction: $endAction, subtitleScale: $subtitleScale,
                                 externalSaveState: externalSaveState,
                                 onSaveExternal: saveExternalVideo,
                                 onSelect: { next in
                                     pendingVideoSelection = next
                                     showsOptions = false
                                 },
                                 onCapture: {
                                     waitsForOptionsDismissal = true
                                     controller.captureCurrentFrame()
                                     showsOptions = false
                                 },
                                 onEditABLoop: {
                                     pendingABEditor = true
                                     showsOptions = false
                                 },
                                 onImportSubtitle: {
                                     pendingSubtitleImport = true
                                     showsOptions = false
                                 },
                                 onLock: {
                                     controller.isLocked = true
                                     showNotice(tr("已锁定触控 · 轻点屏幕显示解锁"))
                                     showsOptions = false
                                 },
                                 onShowGestureGuide: {
                                     pendingGestureGuide = true
                                     showsOptions = false
                                 },
                                 onDelete: {
                                     pendingDeletion = true
                                     showsOptions = false
                                 })
        }
        .sheet(isPresented: $showsGestureGuide, onDismiss: { refreshChrome(reveal: true) }) {
            PlaybackGestureGuide(hasLandscapeButton: offersLandscape)
        }
        .sheet(item: $framePresentation, onDismiss: {
            controller.exportedFrameURL = nil
            controller.recordUserInteraction()
            refreshChrome(reveal: true)
        }) { frame in
            FrameExportSheet(url: frame.url)
        }
        .onChange(of: controller.exportedFrameURL) { _, _ in showExportedFrame() }
        .fileImporter(isPresented: $showsSubtitleImporter,
                      allowedContentTypes: subtitleTypes,
                      allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls): if let url = urls.first { controller.loadExternalSubtitle(url) }
            case .failure(let error): controller.errorMessage = userMessage(for: error)
            }
            refreshChrome(reveal: true)
        }
        .alert("无法完成播放操作", isPresented: Binding(get: { controller.errorMessage != nil }, set: { if !$0 { controller.errorMessage = nil } })) {
            Button("关闭播放器", action: closePlayer)
            Button("好", role: .cancel) { controller.errorMessage = nil }
        } message: { Text(controller.errorMessage ?? "") }
        .accessibilityAction(named: Text("显示播放控件")) { refreshChrome(reveal: true) }
        .accessibilityAction(.escape) {
            if isFullscreen { exitFullscreen() } else { closePlayer() }
        }
    }

    private var controlsAreVisible: Bool { chrome.isVisible && !controller.isLocked }
    private var isPresentingOptions: Bool {
        showsOptions || showsSubtitleImporter || pendingSubtitleImport || showsGestureGuide || pendingGestureGuide ||
            pendingABEditor || pendingDeletion || waitsForOptionsDismissal || framePresentation != nil || pendingVideoSelection != nil ||
            isSwitchingVideo
    }
    private var needsLoadingIndicator: Bool {
        controller.failureMessage == nil && (!controller.isReady || controller.isExportingFrame)
    }
    private var chromeContext: PlaybackChromeState.Context {
        // The controls stay up until there is a picture: the 3 seconds before
        // they hide start with the first frame, not when the file has opened.
        .init(isReady: controller.isReady && controller.didPresentFrame,
              isPlaying: controller.isPlaying,
              isScrubbing: controller.isScrubbing,
              isLocked: controller.isLocked,
              isTemporaryFastPlayback: controller.isTemporaryFastPlayback,
              isSceneActive: scenePhase == .active,
              isVoiceOverRunning: voiceOverEnabled,
              // Inline editors keep the controls up until they are closed.
              isPresentingOptions: isPresentingOptions || showsABEditor || showsRatePicker,
              hasError: controller.errorMessage != nil || controller.failureMessage != nil)
    }

    // MARK: Layout

    /// Where the picture lies on the screen. Nil while it is magnified and can
    /// be anywhere, and while its size is not known yet.
    private func pictureFrame(in viewport: CGSize) -> CGRect? {
        guard !controller.isVideoZoomed,
              let geometry = controller.displayGeometry
                ?? VideoDisplayGeometry(width: Double(item.pixelWidth ?? 0), height: Double(item.pixelHeight ?? 0),
                                        rotationDegrees: 0),
              let frame = VideoSurfaceLayout(viewportWidth: Double(viewport.width), viewportHeight: Double(viewport.height),
                                             geometry: geometry)?.videoFrame
        else { return nil }
        return CGRect(x: frame.x, y: frame.y, width: frame.width, height: frame.height)
    }

    private func videoViewport(safeArea: EdgeInsets, topRowArea: EdgeInsets, isLandscapeInterface: Bool,
                               picture: CGRect?) -> some View {
        ZStack {
            // The decoder surface stays mounted and keeps the same layout while controls fade.
            PlaybackSurface(controller: controller, onTap: toggleControls, onSwipe: handleSwipe,
                            allowsVideoSwitching: entries.count > 1)
                .accessibilityIdentifier("player.video")
                .accessibilityValue(tr("%@，%@", isFullscreen ? tr("横屏") : tr("常规"),
                                       controller.isVideoZoomed ? tr("已放大") : tr("完整画面")))
            playbackChrome(safeArea: safeArea, topRowArea: topRowArea, isLandscapeInterface: isLandscapeInterface,
                           picture: picture)
                .opacity(controlsAreVisible ? 1 : 0)
                .allowsHitTesting(controlsAreVisible)
                // Hidden controls are disabled too: keyboard focus cannot land on
                // them, and UI automation, which still lists views hidden from
                // VoiceOver (and reports them as hittable), can tell they are hidden.
                .disabled(!controlsAreVisible)
                .accessibilityHidden(!controlsAreVisible)
            statusPills(safeArea: safeArea)
            if controller.isScreenSeeking {
                ScreenSeekPreview(clock: controller.clock)
            }
            if controller.isLocked { lockOverlay(safeArea: topRowArea) }
            if let failure = controller.failureMessage {
                FailureCard(title: tr("无法打开视频"), reason: failure, buttonTitle: tr("返回媒体库"),
                            buttonIdentifier: "player.failure.close", action: closePlayer)
            } else if showsLoadingIndicator {
                ProgressView(isSwitchingVideo ? "正在切换视频…" : controller.isExportingFrame ? "正在保存当前帧…" : "正在打开视频…")
                    .tint(Theme.accent)
                    .padding(16).glass(RoundedRectangle(cornerRadius: 14, style: .continuous), darkness: 0.4)
                    .allowsHitTesting(false)
            }
        }
        .foregroundStyle(Theme.text)
        .coordinateSpace(.named(playerSpace))
        // The timeline, seek gestures and frame buttons follow the direction the
        // video plays, so they are not mirrored for right-to-left languages.
        .environment(\.layoutDirection, .leftToRight)
        // Larger controls would cover the picture and, on a phone held
        // sideways, each other. The sheets follow the full text size.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isFullscreen ? "player.fullscreen" : "player.viewport")
    }

    private func playbackChrome(safeArea: EdgeInsets, topRowArea: EdgeInsets, isLandscapeInterface: Bool,
                                picture: CGRect?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button(action: closePlayer) { DesignIcon(name: "IconBack") }
                    .buttonStyle(ChromeIconButtonStyle())
                    .accessibilityLabel("返回媒体库")
                    .accessibilityIdentifier("player.close")
                Text(item.displayTitle)
                    .font(AppTypography.subheadline).lineLimit(1).truncationMode(.middle)
                    // The buttons leave little room for a title in the largest
                    // sizes, where "sample-motion" lost its middle.
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.65 : 1)
                    .shadow(color: .black.opacity(0.7), radius: 3)
                    .allowsHitTesting(false)
                    .accessibilityRespondsToUserInteraction(false)
                    .accessibilityIdentifier("player.filename")
                Spacer(minLength: 8)
                clearViewButton
                Button {
                    refreshChrome(reveal: true)
                    showsRatePicker = false
                    showsOptions = true
                } label: { DesignIcon(name: "IconMore") }
                    .buttonStyle(ChromeIconButtonStyle())
                    .accessibilityLabel("更多")
                    .accessibilityIdentifier("player.options")
            }
            .padding(.top, max(8, topRowArea.top))
            // Each side by itself: an iPhone Duo has the time and the signal at
            // one side. The same room left free at the other one too shortened
            // the name to "sampl…rotated".
            .padding(.leading, max(12, topRowArea.leading))
            .padding(.trailing, max(12, topRowArea.trailing))
            .padding(.bottom, 18)
            .background {
                Theme.scrimTop
                    .allowsHitTesting(false)
            }
            Spacer(minLength: 16)
            VStack(spacing: 0) {
                if showsABEditor {
                    abEditor.padding(.bottom, 12)
                }
                if showsRatePicker {
                    ratePicker.padding(.bottom, 12)
                }
                // Grow upward when paused, keeping the play button and timeline
                // in place when an inspection starts or a drag ends.
                if showsQuickCapture || showsStepMenu {
                    HStack(spacing: 8) {
                        if showsStepMenu { frameStepSizeButton }
                        Spacer(minLength: 0)
                        if showsQuickCapture { captureButton }
                    }
                }
                PlaybackTimeRow(clock: controller.clock, duration: controller.duration,
                                // Milliseconds only for paused inspection; a drag reads to the second.
                                showsMilliseconds: !controller.isPlaying && !controller.isScrubbing,
                                frameNumbering: controller.isPlaying || controller.isScrubbing || controller.isScreenSeeking
                                    ? nil : controller.frameNumbering,
                                highlighted: controller.isScrubbing, picture: picture)
                timeline
                transportRow(isLandscapeInterface: isLandscapeInterface)
            }
            .padding(.leading, max(16, safeArea.leading))
            .padding(.trailing, max(16, safeArea.trailing, windowButtonRoom.right))
            .padding(.top, 22)
            .padding(.bottom, max(12, safeArea.bottom, windowButtonRoom.bottom))
            .background {
                Theme.scrimBottom
                    .allowsHitTesting(false)
            }
        }
    }

    private var showsQuickCapture: Bool {
        !controller.isPlaying && controller.canExportFrame && !controller.isScreenSeeking &&
            !showsABEditor && !showsRatePicker && !isPresentingOptions
    }

    private var timeline: some View {
        PlaybackTimelineBar(clock: controller.clock, duration: controller.duration,
                            loopStart: controller.loopStart, loopEnd: controller.loopEnd,
                            enabled: controller.isReady && !controller.isLocked && controlsAreVisible &&
                                !controller.isScreenSeeking && !controller.isExportingFrame,
                            followsPicture: controller.isScreenSeeking,
                            onBegin: {
                                controller.beginScrubbing()
                                refreshChrome(reveal: true)
                            }, onChange: controller.scrub(to:),
                            onCommit: { value in
                                controller.endScrubbing(at: value)
                                refreshChrome(reveal: true)
                            },
                            onSpeedChange: { scrubSpeed = $0 })
    }

    private func transportRow(isLandscapeInterface: Bool) -> some View {
        HStack(spacing: 0) {
            rateButton
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 14) {
                frameButton(-1)
                Button {
                    controller.togglePlayback()
                    refreshChrome(reveal: true)
                } label: {
                    DesignIcon(name: controller.isPlaying ? "IconPause" : "IconPlay", size: 26)
                }
                .buttonStyle(ChromeIconButtonStyle(prominent: true, diameter: 56))
                .disabled(!controller.isReady || controller.isScrubbing || controller.isExportingFrame)
                .accessibilityLabel(controller.isPlaying ? "暂停" : "播放")
                .accessibilityIdentifier("player.playPause")
                frameButton(1)
            }
            rotateButton(isLandscapeInterface: isLandscapeInterface)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.top, 2)
    }

    private var showsStepMenu: Bool {
        !controller.isPlaying && !controller.isScrubbing && !controller.isScreenSeeking &&
            controller.frameNumbering != nil && !showsABEditor && !showsRatePicker && !isPresentingOptions
    }

    private func stepTitle(_ count: Int) -> String {
        count == 1 ? tr("%lld 帧", count) : tr("约 %lld 帧", count)
    }

    private var frameStepSizeButton: some View {
        let size = controller.frameStepSize
        return Menu {
            Picker("逐帧步长", selection: Binding(get: { controller.frameStepSize }, set: { value in
                controller.setFrameStepSize(value)
                Haptics.selection()
                refreshChrome(reveal: true)
            })) {
                ForEach(PlaybackController.frameStepSizes, id: \.self) { step in
                    Text(stepTitle(step)).tag(step)
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(stepTitle(size)).lineLimit(1).minimumScaleFactor(0.8)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(AppTypography.numeric(.footnote, weight: .semibold))
            .padding(.horizontal, 12).padding(.vertical, 5)
            .frame(minWidth: 44, minHeight: 32)
            .foregroundStyle(size == 1 ? Theme.text : Theme.accent)
            .glass(Capsule(), darkness: 0.5)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .disabled(!controller.frameStepAvailable || controller.isExportingFrame)
        .accessibilityLabel("逐帧步长")
        .accessibilityValue(stepTitle(size))
        .accessibilityIdentifier("player.frameStepSize")
    }

    private var captureButton: some View {
        Button { controller.captureCurrentFrame() } label: {
            ViewThatFits(in: .horizontal) {
                Label("保存原帧", systemImage: "camera").fixedSize()
                Image(systemName: "camera")
            }
            .font(AppTypography.footnote)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .frame(minWidth: 44, minHeight: 32)
            .glass(Capsule(), darkness: 0.5)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .accessibilityLabel("保存原帧")
        .accessibilityIdentifier("player.quickCapture")
    }

    private var rateButton: some View {
        let rate = controller.playbackRate
        let normal = rate == 1
        return Button {
            showsABEditor = false
            withAnimation(.easeOut(duration: 0.15)) { showsRatePicker.toggle() }
            refreshChrome(reveal: true)
        } label: {
            Text(rateLabel(rate))
                .font(AppTypography.numeric(.footnote, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .frame(minWidth: 48, minHeight: 32)
                .foregroundStyle(normal ? Theme.text : Theme.onAccent)
                .background {
                    if normal { GlassBackground(shape: Capsule()) } else { AccentFillBackground(shape: Capsule()) }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!controller.isReady)
        .accessibilityLabel("播放速度")
        .accessibilityValue(rateLabel(rate))
        .accessibilityHint("轻点选择倍速")
        .accessibilityIdentifier("player.rate")
    }

    /// Every speed in one row, or in two when larger text needs wider buttons.
    private var ratePicker: some View {
        ViewThatFits(in: .horizontal) {
            rateRow(Self.rates[...], columns: Self.rates.count)
            VStack(spacing: 6) {
                rateRow(Self.rates.prefix(4), columns: 4)
                rateRow(Self.rates.dropFirst(4), columns: 4)
            }
        }
    }

    private func rateRow(_ rates: ArraySlice<Float>, columns: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(rates, id: \.self) { rate in
                let selected = rate == controller.playbackRate
                Button {
                    Haptics.selection()
                    controller.setRate(rate)
                    withAnimation(.easeOut(duration: 0.15)) { showsRatePicker = false }
                    refreshChrome(reveal: true)
                } label: {
                    ZStack {
                        // Each button asks for the widest label's room, so a
                        // row is only used when all of its labels fit.
                        Text(rateLabel(1.25)).font(AppTypography.numeric(.caption, weight: .semibold)).hidden()
                        Text(rateLabel(rate))
                            .font(AppTypography.numeric(.caption, weight: selected ? .semibold : .regular))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .foregroundStyle(selected ? Theme.onAccent : Theme.text)
                    .background {
                        if selected { AccentFillBackground(shape: Capsule()) } else { GlassBackground(shape: Capsule()) }
                    }
                    // Halfway into the gap to the other buttons.
                    .contentShape(Rectangle().inset(by: -3))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("player.rate." + String(format: "%g×", Double(rate)))
            }
            // Empty places keep a shorter row's buttons under those above.
            ForEach(rates.count..<columns, id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 1).accessibilityHidden(true)
            }
        }
    }

    private var abEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            // One row where it fits. On a small phone the times of a video over
            // an hour are too wide for that, as are shorter ones in larger text.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { abPoints; abActions }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) { abPoints }
                    HStack(spacing: 8) { abActions }
                }
                VStack(alignment: .leading, spacing: 8) {
                    abPoints
                    HStack(spacing: 8) { abActions }
                }
            }
            Text(controller.loopMessage ?? abHint)
                .font(AppTypography.caption)
                .foregroundStyle(controller.loopMessage == nil ? Theme.muted : Theme.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .glass(RoundedRectangle(cornerRadius: 14, style: .continuous), darkness: 0.35)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("player.abEditor")
    }

    @ViewBuilder private var abPoints: some View {
        abPointButton("A", time: controller.loopStart, enabled: controller.canMarkLoop,
                      identifier: "player.loopStart") {
            controller.markLoopStart()
            Haptics.light()
        }
        abPointButton("B", time: controller.loopEnd,
                      enabled: controller.canMarkLoop && controller.loopStart != nil,
                      identifier: "player.loopEnd") {
            controller.markLoopEnd()
            if controller.loopEnd != nil { Haptics.light() } else { Haptics.warning() }
        }
    }

    @ViewBuilder private var abActions: some View {
        // Hidden rather than absent until there is something to clear: the
        // layout, and so the place of A and B, stays the same throughout.
        let canClear = controller.loopStart != nil
        Button { controller.clearABLoop() } label: { abActionLabel("清除") }
            .buttonStyle(.plain)
            .font(AppTypography.footnote)
            .foregroundStyle(Theme.danger)
            .opacity(canClear ? 1 : 0)
            .disabled(!canClear)
            .accessibilityHidden(!canClear)
            .accessibilityIdentifier("player.clearABLoop")
        Spacer(minLength: 0)
        Button { closeABEditor() } label: { abActionLabel("完成") }
            .buttonStyle(.plain)
            .font(AppTypography.footnote.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .accessibilityIdentifier("player.abDone")
    }

    /// As high as A and B beside it. Like theirs, the touch area reaches
    /// halfway into the gaps around it, and so is 44 points high.
    private func abActionLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .frame(minWidth: 44, minHeight: 36)
            .contentShape(Rectangle().inset(by: -4))
    }

    private var abHint: String {
        if controller.loopEnd != nil { return tr("正在循环这一段。可以重新设 A、B 点。") }
        if controller.loopStart != nil { return tr("拖动或逐帧到终点，再点 B。") }
        return tr("拖动或逐帧到起点，点 A。")
    }

    private func abPointButton(_ title: String, time: Double?, enabled: Bool, identifier: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // As wide as this video's longest time from the start.
                abPointLabel(title, MediaFormatting.time(controller.duration, milliseconds: true)).hidden()
                abPointLabel(title, time.map { MediaFormatting.time($0, milliseconds: true) } ?? tr("设点"))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(time == nil ? Theme.text : Theme.onAccent)
            .background {
                if time == nil { GlassBackground(shape: Capsule()) } else { AccentFillBackground(shape: Capsule()) }
            }
            .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(tr("%@ 点", title))
        .accessibilityValue(time.map { MediaFormatting.spokenTime($0, milliseconds: true) } ?? tr("未设置"))
        .accessibilityIdentifier(identifier)
    }

    private func abPointLabel(_ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Text(title).font(AppTypography.footnote.weight(.bold))
            Text(value).font(AppTypography.numeric(.caption))
        }
    }

    /// An iPad and an unfolded iPhone Duo already give landscape video room, and
    /// the system may not honor a forced rotation there. Nor can a small window
    /// on an iPad be turned. That of an iPhone app on iPadOS 27 refuses it as
    /// well; the system has put its own button for turning into it.
    private var offersLandscape: Bool {
        let isWideScreen = horizontalSizeClass == .regular && verticalSizeClass == .regular
        return UIDevice.current.userInterfaceIdiom != .pad && !isWideScreen && !windowButtonRoom.isNeeded
    }

    @ViewBuilder
    private func rotateButton(isLandscapeInterface: Bool) -> some View {
        if isFullscreen {
            Button(action: exitFullscreen) { DesignIcon(name: "IconCollapse") }
                .buttonStyle(ChromeIconButtonStyle())
                .accessibilityLabel("退出横屏")
                .accessibilityIdentifier("player.fullscreenToggle")
        } else if controller.displayGeometry?.fullscreenOrientation == .landscape && !isLandscapeInterface && offersLandscape {
            // Portrait and square videos already fill a phone held upright.
            Button(action: enterFullscreen) { DesignIcon(name: "IconRotate") }
                .buttonStyle(ChromeIconButtonStyle())
                .accessibilityLabel("横屏播放")
                .accessibilityIdentifier("player.fullscreenToggle")
        } else {
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
        }
    }

    private func frameButton(_ direction: Int) -> some View {
        Button {
            Haptics.selection()
            controller.stepFrame(direction)
            refreshChrome(reveal: true)
        } label: {
            DesignIcon(name: direction < 0 ? "IconFrameprev" : "IconFramenext")
                .overlay(alignment: .bottomTrailing) {
                    if controller.frameStepCount > 1 && !showsStepMenu {
                        Text("≈\(controller.frameStepCount)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit().fixedSize()
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 4).padding(.vertical, 1)
                            .background(Theme.accent, in: Capsule())
                            .offset(x: 9, y: 9).accessibilityHidden(true)
                    }
                }
        }
            .buttonStyle(ChromeIconButtonStyle(quiet: controller.isPlaying))
            .buttonRepeatBehavior(.enabled)
            .disabled(!controller.frameStepAvailable || controller.isScrubbing || controller.isExportingFrame)
            .accessibilityLabel(controller.frameStepCount == 1
                                ? (direction < 0 ? tr("上一帧") : tr("下一帧"))
                                : (direction < 0 ? tr("快退") : tr("快进")))
            .accessibilityValue(controller.frameStepCount == 1 ? "" : stepTitle(controller.frameStepCount))
            .accessibilityHint(controller.frameStepCount == 1 ? tr("暂停并移动一帧，长按可连续逐帧。") : "")
            .accessibilityIdentifier(direction < 0 ? "player.previousFrame" : "player.nextFrame")
    }

    private func statusPills(safeArea: EdgeInsets) -> some View {
        VStack(spacing: 8) {
            if controller.isScrubbing && !controller.isScreenSeeking && scrubSpeed < 1 {
                // The finger may cover the time under the bar; it is repeated here.
                FineScrubPill(clock: controller.clock, speed: scrubSpeed)
            } else if controller.isTemporaryFastPlayback || (controller.isScrubbing && !controller.isScreenSeeking) {
                Text(controller.isTemporaryFastPlayback ? tr("%@ 倍速播放", rateLabel(controller.playbackRate)) : tr("拖动预览"))
                    .font(AppTypography.caption)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .glass(Capsule(), darkness: 0.4)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier(controller.isTemporaryFastPlayback ? "player.fastPlayback" : "player.scrubPreview")
            }
            if controller.isVideoZoomed && !controller.isLocked {
                Button {
                    controller.resetVideoZoom()
                    Haptics.light()
                } label: {
                    HStack(spacing: 6) {
                        DesignIcon(name: "IconCollapse", size: 15, growsWith: .caption)
                        Text("还原画面").font(AppTypography.caption)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .frame(minHeight: 32)
                    .glass(Capsule(), darkness: 0.4)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("还原完整画面")
                .accessibilityIdentifier("player.resetZoom")
            }
            if showsResumeNotice, let resumed = controller.resumedFrom, !controller.isLocked {
                HStack(spacing: 0) {
                    Text("从 \(MediaFormatting.time(resumed)) 继续")
                        .font(AppTypography.caption)
                        .padding(.leading, 14)
                        .accessibilityLabel(tr("上次看到 %@", MediaFormatting.spokenTime(resumed)))
                    Button {
                        controller.restartFromBeginning()
                        Haptics.light()
                        hideResumeNotice()
                    } label: {
                        // The whole end of the notice, which soon goes away.
                        Text("从头播放")
                            .padding(.leading, 12).padding(.trailing, 14)
                            .touchArea()
                    }
                    .font(AppTypography.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("player.restart")
                }
                .glass(Capsule(), darkness: 0.45)
                .transition(.opacity)
            }
            if let notice {
                Text(notice)
                    .font(AppTypography.caption)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .glass(Capsule(), darkness: 0.45)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                    .accessibilityIdentifier("player.notice")
            }
        }
        // Below the row of controls, or below the button to unlock: beside that
        // one a notice touched it, and in longer languages would have lain on it.
        .padding(.top, max(16, safeArea.top) + (controlsAreVisible || controller.isLocked ? 52 : 0))
        .padding(.leading, safeArea.leading)
        .padding(.trailing, safeArea.trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func lockOverlay(safeArea: EdgeInsets) -> some View {
        ZStack(alignment: .topLeading) {
            // While locked, a tap only reveals the unlock button.
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { revealUnlockButton() }
                .accessibilityHidden(true)
            if showsUnlockButton || voiceOverEnabled {
                Button {
                    controller.isLocked = false
                    Haptics.light()
                } label: {
                    Label { Text("解锁") } icon: { DesignIcon(name: "IconLock", size: 18) }
                }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, max(16, safeArea.top))
                .padding(.leading, max(16, safeArea.leading))
                .transition(.opacity)
                .accessibilityIdentifier("player.unlock")
            }
        }
    }

    // MARK: Chrome visibility

    private func refreshChrome(reveal: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        var next = chrome
        next.update(chromeContext, now: now)
        if reveal {
            controller.recordUserInteraction()
            next.interact(now: now)
        }
        applyChrome(next)
    }

    private func toggleControls() {
        if showsRatePicker {
            withAnimation(.easeOut(duration: 0.15)) { showsRatePicker = false }
            return
        }
        controller.recordUserInteraction()
        let now = ProcessInfo.processInfo.systemUptime
        var next = chrome
        next.update(chromeContext, now: now)
        next.tapVideo(now: now)
        applyChrome(next)
    }

    private func applyChrome(_ next: PlaybackChromeState) {
        if next.isVisible != chrome.isVisible && !reduceMotion {
            withAnimation(.easeInOut(duration: 0.2)) { chrome = next }
        } else {
            chrome = next
        }
        scheduleAutoHide()
    }

    private func scheduleAutoHide() {
        cancelAutoHide()
        guard let deadline = chrome.deadline else { return }
        let generation = timerGeneration
        let delay = max(0, deadline - ProcessInfo.processInfo.systemUptime)
        autoHideTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(delay)) }
            catch { return }
            guard !Task.isCancelled, generation == timerGeneration else { return }
            let now = ProcessInfo.processInfo.systemUptime
            var next = chrome
            next.update(chromeContext, now: now)
            next.advance(now: now)
            applyChrome(next)
        }
    }

    private func cancelAutoHide() {
        timerGeneration &+= 1
        autoHideTask?.cancel()
        autoHideTask = nil
    }

    // MARK: Notices

    /// 看清: one tap brightens shadows, adds contrast, reduces noise and
    /// sharpens. It stays on, across videos, until tapped again.
    private var clearViewButton: some View {
        Button {
            controller.toggleClearView()
            refreshChrome(reveal: true)
            showNotice(controller.isClearViewOn ? tr("看清已开启：提亮暗部、降噪和锐化") : tr("看清已关闭"))
        } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    Image(systemName: controller.isClearViewOn ? "eye.fill" : "eye")
                    Text("看清")
                }
                .fixedSize()
                // The word alone where larger text leaves no room for both
                // beside the video's name, which cut the word down to "…".
                Text("看清").minimumScaleFactor(0.6)
            }
            .font(AppTypography.footnote.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .foregroundStyle(controller.isClearViewOn ? Theme.onAccent : Theme.text)
            .background {
                if controller.isClearViewOn {
                    AccentFillBackground(shape: Capsule())
                } else {
                    GlassBackground(shape: Capsule(), darkness: 0.2)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(controller.isClearViewOn ? .isSelected : [])
        .accessibilityHint(tr("提亮暗部、增强对比、降噪和锐化，只用于观看，不改变原视频，也不影响保存的帧。"))
        .accessibilityIdentifier("player.clearView")
    }

    private func showNotice(_ text: String) {
        noticeTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { notice = text }
        announce(text)
        noticeTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(1.8)) }
            catch { return }
            withAnimation(.easeOut(duration: 0.2)) { notice = nil }
        }
    }

    /// Reads out what is gone before VoiceOver would come to it. The sheet
    /// closing behind some of these must not cut it short.
    private func announce(_ text: String) {
        var announcement = AttributedString(text)
        // By its type: for the attribute's name the compiler makes a key path,
        // and warns about it.
        announcement[AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.self] = .high
        AccessibilityNotification.Announcement(announcement).post()
    }

    private func presentResumeNoticeIfNeeded() {
        guard let resumed = controller.resumedFrom, resumeNoticeTask == nil else { return }
        withAnimation(.easeOut(duration: 0.15)) { showsResumeNotice = true }
        announce(tr("上次看到 %@", MediaFormatting.spokenTime(resumed)))
        // It takes VoiceOver a while to come to the button in it.
        let shown: Duration = .seconds(voiceOverEnabled ? 20 : 5)
        resumeNoticeTask = Task { @MainActor in
            do { try await Task.sleep(for: shown) }
            catch { return }
            withAnimation(.easeOut(duration: 0.2)) { showsResumeNotice = false }
        }
    }

    private func hideResumeNotice() {
        resumeNoticeTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { showsResumeNotice = false }
    }

    private func revealUnlockButton() {
        unlockButtonTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { showsUnlockButton = true }
        unlockButtonTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(3)) }
            catch { return }
            withAnimation(.easeOut(duration: 0.3)) { showsUnlockButton = false }
        }
    }

    private func closeABEditor() {
        withAnimation(.easeOut(duration: 0.15)) { showsABEditor = false }
        refreshChrome(reveal: true)
    }

    // MARK: Options and navigation

    private func optionsDidDismiss() {
        waitsForOptionsDismissal = false
        if let target = pendingVideoSelection {
            pendingVideoSelection = nil
            selectVideo(target)
            return
        } else if pendingDeletion {
            pendingDeletion = false
            deleteVideo()
            return
        } else if pendingSubtitleImport {
            pendingSubtitleImport = false
            showsSubtitleImporter = true
        } else if pendingGestureGuide {
            pendingGestureGuide = false
            showsGestureGuide = true
        } else if pendingABEditor {
            pendingABEditor = false
            withAnimation(.easeOut(duration: 0.15)) { showsABEditor = true }
        }
        showExportedFrame()
        refreshChrome(reveal: true)
    }

    private func showExportedFrame() {
        guard !waitsForOptionsDismissal, !showsOptions, let url = controller.exportedFrameURL else { return }
        framePresentation = FramePresentation(url: url)
    }

    private func handleSwipe(_ direction: Int) {
        let target = index + direction
        guard entries.indices.contains(target) else {
            Haptics.warning()
            showNotice(direction > 0 ? tr("已经是最后一个视频") : tr("已经是第一个视频"))
            return
        }
        Haptics.light()
        selectVideo(target)
    }

    private func handlePlaybackEnded() {
        // Watched to the end: the remembered position is cleared.
        savePlaybackPosition()
        guard endAction == .next, controller.loopEnd == nil else { return }
        if index + 1 < entries.count {
            selectVideo(index + 1)
        } else if entries.count > 1 {
            showNotice(tr("已播完当前列表"))
        }
    }

    private func selectVideo(_ target: Int) {
        guard entries.indices.contains(target), target != index, !isSwitchingVideo else { return }
        savePlaybackPosition()
        leaveVideo { onSelect(target) }
    }

    /// Stops this video, and then the session shows another one.
    private func leaveVideo(then showOther: @escaping @MainActor @Sendable () -> Void) {
        isSwitchingVideo = true
        cancelAutoHide()
        // A landscape session carries over, so the screen does not rotate back and forth.
        if !isFullscreen { restoreOrientation() }
        controller.stop {
            guard isSwitchingVideo else { return }
            showOther()
        }
    }

    /// The video stays open until its file is gone, so it is still there if the
    /// file cannot be deleted.
    private func deleteVideo() {
        guard !isSwitchingVideo else { return }
        isSwitchingVideo = true
        controller.pause()
        Task {
            do {
                try await onDelete()
            } catch {
                isSwitchingVideo = false
                controller.errorMessage = userMessage(for: error)
                return
            }
            // It may have been closed meanwhile.
            guard isSwitchingVideo else { return }
            if entries.count > 1 { leaveVideo { onDeleted() } } else { closePlayer() }
        }
    }

    /// The library's thumbnail of this video, if one was made: the grid's
    /// picture, else the list's. Never decodes a new one, which would compete
    /// with the player for the decoder while the video opens.
    private func openingPoster() async -> CGImage? {
        let store = ThumbnailStore.shared
        let tiers = [MediaThumbnailLoader.gridDimension, MediaThumbnailLoader.thumbnailDimension].map {
            (key: ThumbnailStore.key(for: item, url: entry.url, maxDimension: $0), dimension: $0)
        }
        for tier in tiers {
            if let image = store.memoryImage(forKey: tier.key, maxDimension: tier.dimension)?.cgImage { return image }
        }
        let saved = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            for tier in tiers {
                if let image = store.diskImage(forKey: tier.key) { return image }
            }
            return nil
        }.value
        return saved?.cgImage
    }

    private func saveExternalVideo() {
        guard entry.isExternal, externalSaveState.canSave else { return }
        controller.recordUserInteraction()
        externalSaveState = .saving
        Task {
            do {
                try await onSaveExternal()
                externalSaveState = .saved
            } catch {
                externalSaveState = .failed(userMessage(for: error))
            }
        }
    }

    private func closePlayer() {
        savePlaybackPosition()
        isSwitchingVideo = false
        cancelAutoHide()
        restoreOrientation()
        controller.stop()
        onAutoLockChange(false)
        dismiss()
    }

    private func savePlaybackPosition() {
        guard controller.isReady, controller.duration > 0 else { return }
        onPlaybackPosition(controller.currentTime, controller.duration)
    }

    private func applyEndAction() {
        guard controller.isReady else { return }
        let looping = endAction == .loop
        // An active A–B interval takes precedence over whole-file looping.
        if looping && controller.loopEnd != nil { return }
        if controller.isLooping != looping { controller.setLooping(looping) }
    }

    private func applySubtitleScale() {
        // A landscape video on an upright phone is small, and so are its subtitles.
        let boost = controller.displayGeometry?.fullscreenOrientation == .landscape && !interfaceIsLandscape ? 1.5 : 1
        controller.setSubtitleScale(subtitleScale * boost)
    }

    private var subtitleTypes: [UTType] {
        ["srt", "ass", "ssa", "vtt"].compactMap { UTType(filenameExtension: $0) } + [.plainText, .data]
    }

    private func rateLabel(_ rate: Float) -> String { MediaFormatting.speed(Double(rate)) }

    // MARK: Orientation

    private func systemTopInset(_ geometryInsets: EdgeInsets) -> CGFloat {
        max(geometryInsets.top, controller.renderView.window?.safeAreaInsets.top ?? 0)
    }

    /// The viewport runs from left to right in every language, so its leading
    /// side is the left one.
    ///
    /// The time goes with the controls, and on an iPhone SE its room at the top
    /// goes with it: the top row leapt up by 12 points while it faded. The room
    /// is kept here, until the phone is turned or unfolded.
    private func effectiveSafeArea(_ geometryInsets: EdgeInsets, screen: CGSize) -> EdgeInsets {
        let isMirrored = layoutDirection == .rightToLeft
        let windowInsets = controller.renderView.window?.safeAreaInsets ?? .zero
        return EdgeInsets(top: max(systemTopInset(geometryInsets), timeRow.screen == screen ? timeRow.height : 0),
                          leading: max(isMirrored ? geometryInsets.trailing : geometryInsets.leading, windowInsets.left),
                          bottom: max(geometryInsets.bottom, windowInsets.bottom),
                          trailing: max(isMirrored ? geometryInsets.leading : geometryInsets.trailing, windowInsets.right))
    }

    /// For what stands in the top corners. From iPadOS 26 on a window that does
    /// not fill the screen has the system's buttons in one of them, also that of
    /// an iPhone app. The system's own bars make room for these; without it they
    /// lay over the back button.
    private func besideWindowButtons(_ safeArea: EdgeInsets, in geometry: GeometryProxy) -> EdgeInsets {
        var area = safeArea
        #if compiler(>=6.2)
        if #available(iOS 26.0, *), WindowButtonRoom.isOnIPad {
            let corners = geometry.containerCornerInsets
            let isMirrored = layoutDirection == .rightToLeft
            let left = isMirrored ? corners.topTrailing : corners.topLeading
            let right = isMirrored ? corners.topLeading : corners.topTrailing
            // The insets end 4 points after the buttons. The first item of a bar
            // stands there in an iPhone app, 12 points later in an iPad app.
            let gap: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 12 : 0
            // In an iPhone app on iPadOS 26 the buttons stand higher than the row,
            // beside the time. The rounding of the corners, the same on both
            // sides, needs no room either.
            let top = area.top + 4
            if left.width > right.width, left.height > top { area.leading = max(area.leading, left.width + gap) }
            if right.width > left.width, right.height > top { area.trailing = max(area.trailing, right.width + gap) }
        }
        #endif
        return area
    }

    private func enterFullscreen() {
        guard !isFullscreen else { return }
        isFullscreen = true
        onFullscreenChange(true)
        synchronizeFullscreenOrientation()
        refreshChrome(reveal: true)
    }

    private func exitFullscreen() {
        guard isFullscreen else { return }
        isFullscreen = false
        onFullscreenChange(false)
        restoreOrientation()
        refreshChrome(reveal: true)
    }

    private func synchronizeFullscreenOrientation() {
        guard isFullscreen, let scene = controller.renderView.window?.windowScene else { return }
        let manager = PlaybackOrientationManager.shared
        let orientation = controller.displayGeometry?.fullscreenOrientation
        // The system can decline a forced rotation (an unfolded iPhone Duo, iPad
        // multitasking). Return to the normal layout instead of reporting an error.
        let onFailure: (Error) -> Void = { _ in exitFullscreen() }
        if let id = orientationSession, manager.isActive(id) {
            manager.updateFullscreen(id, orientation: orientation, onFailure: onFailure)
        } else {
            orientationSession = manager.beginFullscreen(in: scene, orientation: orientation, onFailure: onFailure)
        }
    }

    private func restoreOrientation() {
        if let id = orientationSession { PlaybackOrientationManager.shared.endFullscreen(id) }
        orientationSession = nil
    }

    private func reportMetadata() {
        guard controller.isReady else { return }
        let geometry = controller.displayGeometry
        onMetadata(controller.duration, Int(geometry?.width.rounded() ?? 0), Int(geometry?.height.rounded() ?? 0))
    }
}

/// The coordinate space of the whole player, from edge to edge of its window.
private let playerSpace = "player"

/// The time readout observes only the playback clock, so a frame tick does not
/// re-render the rest of the player.
private struct PlaybackTimeRow: View {
    @ObservedObject var clock: PlaybackClock
    let duration: Double
    let showsMilliseconds: Bool
    /// Set while paused: the frame on screen is numbered (“第 N 帧”).
    let frameNumbering: FrameNumbering?
    let highlighted: Bool
    /// Where the picture lies in the player's space, if that is known.
    let picture: CGRect?

    private var time: some View {
        Text(MediaFormatting.time(clock.time, milliseconds: showsMilliseconds))
            .foregroundStyle(highlighted ? Theme.accent : Theme.text)
            .accessibilityLabel(MediaFormatting.spokenTime(clock.time, milliseconds: showsMilliseconds))
            .accessibilityRespondsToUserInteraction(false)
            .accessibilityIdentifier("player.currentTime")
    }

    private var total: some View {
        Text(MediaFormatting.time(duration))
            .foregroundStyle(Theme.muted)
            .accessibilityLabel(MediaFormatting.spokenTime(duration))
            .accessibilityRespondsToUserInteraction(false)
            .accessibilityIdentifier("player.duration")
    }

    @ViewBuilder private var estimate: some View {
        if let number = frameNumbering?.estimatedNumber(at: clock.time, duration: duration) {
            Text(tr("约第 %lld 帧", number))
                .foregroundStyle(Theme.muted)
                .accessibilityRespondsToUserInteraction(false)
                .accessibilityIdentifier("player.frameNumber")
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                backed(HStack(spacing: 10) { time; estimate }.fixedSize())
                Spacer(minLength: 0)
                backed(total.fixedSize())
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    backed(time)
                    Spacer(minLength: 0)
                    backed(total)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                backed(estimate)
            }
        }
        .font(AppTypography.numeric(.footnote))
        .allowsHitTesting(false)
    }

    private func backed(_ words: some View) -> some View { words.modifier(DarkOverPicture(picture: picture)) }
}

/// Dark behind words that stand on the picture, and only behind them: one strip
/// from side to side also covered a band of the picture, and a pause is there to
/// look at it.
///
/// Beside the picture the words are on black already. Nobody saw the dark shape
/// there, only that they began 10 points after the progress bar below them.
private struct DarkOverPicture: ViewModifier {
    let picture: CGRect?
    @State private var place: CGRect?

    private var isOnPicture: Bool {
        guard let picture, let place else { return true }
        return picture.intersects(place)
    }

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, isOnPicture ? 10 : 0).padding(.vertical, 5)
            .background {
                if isOnPicture {
                    RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.black.opacity(0.72))
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(playerSpace)) } action: { place = $0 }
    }
}

private struct PlaybackTimelineBar: View {
    @ObservedObject var clock: PlaybackClock
    let duration: Double
    let loopStart: Double?
    let loopEnd: Double?
    let enabled: Bool
    let followsPicture: Bool
    let onBegin: () -> Void
    let onChange: (Double) -> Void
    let onCommit: (Double) -> Void
    let onSpeedChange: (Double) -> Void

    var body: some View {
        PrecisionTimeline(time: clock.time, duration: duration, loopStart: loopStart, loopEnd: loopEnd,
                          enabled: enabled, followsPicture: followsPicture,
                          onBegin: onBegin, onChange: onChange, onCommit: onCommit,
                          onSpeedChange: onSpeedChange)
    }
}

/// Shown while the finger is held above the progress bar: the slower speed,
/// and the time, which the finger may be covering below.
private struct FineScrubPill: View {
    @ObservedObject var clock: PlaybackClock
    let speed: Double

    var body: some View {
        HStack(spacing: 10) {
            Text(tr("精细拖动 · %@", Self.fraction(speed)))
                .font(AppTypography.caption)
                .foregroundStyle(Theme.accent)
            Text(MediaFormatting.time(clock.time, milliseconds: true))
                .font(AppTypography.numeric(.caption))
                .foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .glass(Capsule(), darkness: 0.4)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("player.fineScrub")
    }

    static func fraction(_ speed: Double) -> String {
        switch speed {
        case 0.5: "½"
        case 0.25: "¼"
        default: "⅛"
        }
    }
}

/// Follows the finger through the clock alone, like the time readout: the
/// rest of the player does not re-render for each touch sample.
private struct ScreenSeekPreview: View {
    @ObservedObject var clock: PlaybackClock
    private var isBackward: Bool { clock.time < clock.screenSeekStart }

    var body: some View {
        // The difference between the times shown. Rounded by itself, the way
        // was "+1" while the time below still read 0:00.
        let seconds = ScreenSeekState.wholeSeconds(from: clock.screenSeekStart, to: clock.time)
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: isBackward ? "arrow.left" : "arrow.right")
                Text(isBackward ? "快退" : "快进")
                Text(seconds == 0 ? tr("%lld 秒", 0) : tr("%+lld 秒", seconds))
            }
            .font(AppTypography.numeric(.subheadline))
            .foregroundStyle(Theme.accent)
            .accessibilityIdentifier("player.screenSeekDelta")
            Text(MediaFormatting.time(clock.time))
                .font(AppTypography.numeric(.title2))
                .foregroundStyle(Theme.text)
                .accessibilityIdentifier("player.screenSeekTime")
            Text("松手定位").font(AppTypography.caption).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 24).padding(.vertical, 18)
        .glass(RoundedRectangle(cornerRadius: 18, style: .continuous), darkness: 0.5)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("player.screenSeekPreview")
    }
}
