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

    init() {
        // Picks the language bundle before any store looks text up.
        _ = LanguageSettings.shared
        let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let store = LibraryStore(rootURL: root)
        _library = StateObject(wrappedValue: store)
        _transfer = StateObject(wrappedValue: TransferStore(rootURL: root) {
            Task { await store.refresh() }
        })
        AppAppearance.install()
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-prism-sample-media") || arguments.contains("-playit-sample-media") {
            // UI tests start every launch from the default end action: 单条循环
            // chosen in one test would otherwise loop the next test's video.
            UserDefaults.standard.removeObject(forKey: "player.endAction")
        }
        #if DEBUG
        if arguments.contains("-prism-diagnose-mpv") { SignalBacktrace.install() }
        #endif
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
            }
            .onOpenURL(perform: openFromFiles)
            .overlay {
                if openingFile {
                    VStack(spacing: 12) {
                        ProgressView("正在打开视频…")
                        Button("取消", action: cancelOpen)
                    }
                    .padding(20)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                    .tint(Theme.accent)
                }
            }
            .alert("无法打开文件", isPresented: Binding(
                get: { openError != nil }, set: { if !$0 { openError = nil } }
            )) {
                Button("知道了", role: .cancel) { openError = nil }
            } message: {
                Text(openError ?? "")
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { transfer.stop() }
                if phase == .active && initialLoadFinished { Task { await library.refresh() } }
                updateIdleTimer()
            }
            .onChange(of: transfer.isRunning) { _, _ in updateIdleTimer() }
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language.layoutDirection)
            .typesettingLanguage(language.typesettingLanguage)
        }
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
        .font(AppTypography.body)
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
                PhotoViewer(store: library, items: [item], initialID: item.id)
            }
        }
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = scenePhase == .active && (transfer.isRunning || playerKeepsScreenOn)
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
        guard url.isFileURL, let kind = MediaKind.classify(fileExtension: url.pathExtension) else {
            openError = userMessage(for: MediaLibraryError.unsupportedFile)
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
                if !Task.isCancelled { openError = userMessage(for: error) }
            }
        }
    }

    private func cancelOpen() {
        openTask?.cancel()
        openTask = nil
        openingFile = false
    }

    private enum AppTab: Hashable { case library, transfer }
}

enum SampleMedia {
    static var urls: [URL] {
        [("sample-motion", "mp4"), ("sample-variable", "mkv"), ("sample-legacy", "avi"), ("sample-still", "png"),
         ("sample-portrait", "mov"), ("sample-rotated", "mov")]
            .compactMap { Bundle.main.url(forResource: $0.0, withExtension: $0.1, subdirectory: "Fixtures") }
    }
}

/// Temporary diagnostics for UI tests: timestamped lines on standard error.
enum PrismDiagnostics {
    static let enabled = ProcessInfo.processInfo.arguments.contains("-prism-diagnose")

    static func log(_ message: @autoclosure () -> String) {
        guard enabled else { return }
        let now = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 86_400)
        let stamp = String(format: "%02d:%02d:%06.3f", Int(now / 3_600), Int(now.truncatingRemainder(dividingBy: 3_600) / 60),
                           now.truncatingRemainder(dividingBy: 60))
        FileHandle.standardError.write(Data("PRISM-DIAG \(stamp) \(message())\n".utf8))
    }
}

#if DEBUG
/// Temporary diagnostics for a UI test: prints the stack of a thread that traps.
enum SignalBacktrace {
    nonisolated(unsafe) static let frames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 256)

    static func install() {
        for number in [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL] {
            signal(number) { received in
                let count = backtrace(SignalBacktrace.frames, 256)
                var header: (CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar, CChar) =
                    (80, 82, 73, 83, 77, 45, 83, 73, 71, 78, 65, 76, 32, 10)  // "PRISM-SIGNAL \n"
                _ = withUnsafePointer(to: &header) { write(STDERR_FILENO, $0, 14) }
                backtrace_symbols_fd(SignalBacktrace.frames, count, STDERR_FILENO)
                signal(received, SIG_DFL)
                raise(received)
            }
        }
    }
}
#endif
