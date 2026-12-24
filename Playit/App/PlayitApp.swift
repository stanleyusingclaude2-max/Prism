import SwiftUI
import UIKit
import PlayitCore

@main
@MainActor
struct PlayitApp: App {
    @UIApplicationDelegateAdaptor(PlayitOrientationAppDelegate.self) private var orientationDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var library: LibraryStore
    @StateObject private var transfer: TransferStore
    @StateObject private var language = LanguageSettings.shared
    @State private var selectedTab: AppTab = .library
    private enum OpenedMedia: Identifiable {
        case video(PlaybackSession)
        case image(UUID, MediaItem)

        var id: UUID {
            switch self {
            case .video(let session): return session.id
            case .image(let id, _): return id
            }
        }
    }

    @State private var activeSession: OpenedMedia?
    @State private var pendingSession: OpenedMedia?
    @State private var playerKeepsScreenOn = false
    @State private var initialLoadStarted = false
    @State private var initialLoadFinished = false
    @State private var openingFile = false
    @State private var openError: String?
    @State private var openTask: Task<Void, Never>?
    @State private var openedFiles = 0

    init() {
        // Picks the language bundle before any store looks text up.
        _ = LanguageSettings.shared
        let arguments = ProcessInfo.processInfo.arguments
        // UI tests see the first screen of a new installation with an empty
        // folder in place of the library.
        let root = arguments.contains("-prism-empty-library")
            ? FileManager.default.temporaryDirectory.appendingPathComponent("EmptyLibrary-" + UUID().uuidString, isDirectory: true)
            : FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let store = LibraryStore(rootURL: root)
        _library = StateObject(wrappedValue: store)
        // The files of a folder come in quickly, and each scan reads the whole
        // library. With one for every file, the next file made a scan out of
        // date before the list had shown it, until the last one had come.
        let arrivals = PacedWork { await store.refresh() }
        _transfer = StateObject(wrappedValue: TransferStore(rootURL: root) { arrivals.request() })
        AppAppearance.install()
        if arguments.contains("-prism-sample-media") || arguments.contains("-playit-sample-media") {
            // UI tests start every launch from the default end action, long-press
            // speed and order: 单条循环 chosen in one test would otherwise loop the
            // next test's video.
            for key in ["player.endAction", HoldPlaybackSpeed.defaultsKey, "library.sort", "library.direction"] {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            presentedTabs
            // A new language rebuilds the interface once the language picker
            // closes, so text computed in code is looked up again; the stores
            // and the selected tab stay.
            .id(language.interfaceLanguage)
            .task {
                guard !initialLoadStarted else { return }
                initialLoadStarted = true
                await library.cleanupEmptyFoldersOnLaunch()
                let arguments = ProcessInfo.processInfo.arguments
                if arguments.contains("-prism-sample-media") || arguments.contains("-playit-sample-media") {
                    let missing = SampleMedia.urls.filter { !FileManager.default.fileExists(atPath: library.rootURL.appendingPathComponent($0.lastPathComponent).path) }
                    if !missing.isEmpty { await library.importFiles(missing) }
                }
                if library.revision == 0 { await library.refresh() }
                initialLoadFinished = true
                #if DEBUG
                await renewListsWhileTested()
                await failWhenTestAsks()
                #endif
            }
            .onOpenURL(perform: openFromFiles)
            .overlay {
                if openingFile {
                    // A file on this device is there at once.
                    AfterAWait {
                        VStack(spacing: 12) {
                            ProgressView("正在打开视频…")
                            Button("取消", action: cancelOpen)
                        }
                        .padding(20)
                        .surfaceCard()
                        .tint(Theme.accent)
                    }
                }
            }
            .messageAlert(messages, waits: activeSession != nil || pendingSession != nil || openingFile)
            .tint(Theme.accent)
            .onChange(of: scenePhase) { before, phase in
                if phase == .active && initialLoadFinished { Task { await library.refresh() } }
                updateIdleTimer()
                #if DEBUG
                if before == .background { openFileNamedByTest() }
                #endif
            }
            .onChange(of: transfer.isRunning) { _, _ in updateIdleTimer() }
            .onChange(of: library.isImporting) { _, _ in updateIdleTimer() }
            .environment(\.openedFiles, openedFiles)
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.layoutDirection)
            .typesettingLanguage(language.typesettingLanguage)
        }
    }

    private var messages: [AppMessage] {
        [AppMessage(title: "无法打开文件", text: $openError),
         AppMessage(title: "操作未完成", text: $library.errorMessage),
         AppMessage(title: "无法完成传输", text: $transfer.errorMessage)]
    }

    private var presentedTabs: some View {
        TabView(selection: $selectedTab) {
            LibraryView(store: library, onPlay: playFromLibrary, onTransfer: { selectedTab = .transfer })
                .tabItem { Label { Text("媒体库") } icon: { DesignIcon(name: "IconGrid", size: 23) } }
                .tag(AppTab.library)
            TransferView(store: transfer, library: library)
                .tabItem { Label { Text("传文件") } icon: { DesignIcon(name: "IconTransfer", size: 23) } }
                .tag(AppTab.transfer)
        }
        .tint(Theme.accent)
        .appTextStyle()
        .preferredColorScheme(.dark)
        .background(Theme.bg)
        .background(AppWindowTint().allowsHitTesting(false))
        .fullScreenCover(item: $activeSession, onDismiss: playbackDismissed) { media in
            switch media {
            case .video(let session):
                PlaybackSessionView(session: session, library: library, onAutoLockChange: { keepAwake in
                    playerKeepsScreenOn = keepAwake
                    updateIdleTimer()
                })
            case .image(_, let item):
                PhotoViewer(store: library, items: [item], place: PhotoPlace(item.id))
            }
        }
        .findsWindowButtonRoom()
    }

    /// Locking the screen pauses whatever the app is doing: a transfer, a film,
    /// or the import of a large file, which can take minutes from a drive.
    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = scenePhase == .active
            && (transfer.isRunning || library.isImporting || playerKeepsScreenOn)
    }

    private func playFromLibrary(_ selected: MediaItem, _ orderedVideos: [MediaItem]) {
        let entries = orderedVideos.map { PlaybackEntry(item: $0, url: library.url(for: $0)) }
        guard let index = entries.firstIndex(where: { $0.id == selected.id }) else { return }
        cancelOpen()
        present(.video(PlaybackSession(entries: entries, initialIndex: index)))
    }

    private func present(_ session: OpenedMedia) {
        if activeSession != nil || pendingSession != nil {
            pendingSession = session
            activeSession = nil
        } else {
            activeSession = session
        }
    }

    private func playbackDismissed() {
        PlaybackOrientationManager.shared.finishPlayerPresentation()
        playerKeepsScreenOn = false
        updateIdleTimer()
        if let pendingSession {
            self.pendingSession = nil
            activeSession = pendingSession
        }
    }

    private func openFromFiles(_ url: URL) {
        cancelOpen()
        openError = nil
        openedFiles += 1
        guard url.isFileURL, let kind = MediaKind.classify(fileExtension: url.pathExtension) else {
            openTask = Task { await refuse(MediaLibraryError.unsupportedFile) }
            return
        }
        let access = PlaybackFileAccess(source: url)
        selectedTab = .library
        openingFile = kind == .video
        openTask = Task {
            defer {
                withExtendedLifetime(access) {}
                if !Task.isCancelled { openingFile = false }
            }
            do {
                let prepared: PlaybackEntry?
                if kind == .video {
                    prepared = try await Task.detached(priority: .userInitiated) { try access.prepare() }.value
                } else {
                    prepared = nil
                }
                try Task.checkCancellation()
                let existing = try await library.openedLibraryItem(at: prepared?.url ?? url)
                // `present` itself closes the film that is on.
                if activeSession == nil { await pagesToClose() }
                try Task.checkCancellation()
                if let existing {
                    switch existing.kind {
                    case .image:
                        present(.image(UUID(), existing))
                    case .video:
                        let entry = PlaybackEntry(item: existing, url: library.url(for: existing))
                        present(.video(PlaybackSession(entries: [entry], initialIndex: 0)))
                    }
                } else if let prepared {
                    present(.video(PlaybackSession(entries: [prepared], initialIndex: 0)))
                } else {
                    await library.importFiles([url])
                }
            } catch {
                if !Task.isCancelled { await refuse(error) }
            }
        }
    }

    private func refuse(_ error: Error) async {
        activeSession = nil
        await pagesToClose()
        if !Task.isCancelled { openError = userMessage(for: error) }
    }

    /// A film, a picture or an alert of the tabs comes up only once nothing else
    /// is shown over them. The pages close theirs when `openedFiles` changes;
    /// this waits for it, three seconds at most.
    private func pagesToClose() async {
        for attempt in 0..<60 {
            let covered = UIApplication.shared.coveredPages
            guard !covered.isEmpty, !Task.isCancelled else { return }
            // Share sheets and menus are the system's, and no page can close them.
            if attempt == 20 { covered.forEach { $0.dismiss(animated: true) } }
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    #if DEBUG
    /// A UI test cannot hand a file to the running app: `open(_:)` launches it
    /// again. The test writes the file's path into the note named with
    /// `-prism-open-on-return` instead, and the app takes the file as it comes
    /// back to the front, which is when the system hands one over.
    private func openFileNamedByTest() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-prism-open-on-return"), flag + 1 < arguments.count,
              let path = try? String(contentsOfFile: arguments[flag + 1], encoding: .utf8) else { return }
        try? FileManager.default.removeItem(atPath: arguments[flag + 1])
        openFromFiles(URL(fileURLWithPath: path))
    }

    /// For a UI test the library has something to say at a moment of the test's
    /// choice, as when an import fails that takes minutes: once there is a file
    /// at the path after `-prism-fail-on`.
    private func failWhenTestAsks() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-prism-fail-on"), flag + 1 < arguments.count else { return }
        while !Task.isCancelled {
            if (try? FileManager.default.removeItem(atPath: arguments[flag + 1])) != nil {
                library.report(userMessage(for: MediaLibraryError.fileNotFound))
            }
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    /// For a UI test the lists are read again all the time, not only while an
    /// import brings files.
    private func renewListsWhileTested() async {
        guard ProcessInfo.processInfo.arguments.contains("-prism-renew-lists") else { return }
        while !Task.isCancelled {
            library.renewLists()
            try? await Task.sleep(for: .milliseconds(250))
        }
    }
    #endif

    private func cancelOpen() {
        openTask?.cancel()
        openTask = nil
        openingFile = false
    }

    private enum AppTab: Hashable { case library, transfer }
}

private struct OpenedFilesKey: EnvironmentKey { static let defaultValue = 0 }

extension EnvironmentValues {
    /// How many files other apps have opened in Prism. When it changes, a page
    /// closes what it has open, as the file is shown over the tabs.
    var openedFiles: Int {
        get { self[OpenedFilesKey.self] }
        set { self[OpenedFilesKey.self] = newValue }
    }
}

enum SampleMedia {
    static var urls: [URL] {
        [("sample-motion", "mp4"), ("sample-variable", "mkv"), ("sample-legacy", "avi"), ("sample-still", "png"),
         ("sample-portrait", "mov"), ("sample-rotated", "mov")]
            .compactMap { Bundle.main.url(forResource: $0.0, withExtension: $0.1, subdirectory: "Fixtures") }
    }
}

