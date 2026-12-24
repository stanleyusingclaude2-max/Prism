import Combine
import Foundation
import PlayitCore
import UIKit

struct TransferUpload: Identifiable, Sendable {
    enum State: String, Sendable {
        case receiving, completed, failed
    }

    let id: UUID
    var name: String
    var receivedBytes: Int64
    let totalBytes: Int64
    var state: State
    var errorMessage: String?

    var progress: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(receivedBytes) / Double(totalBytes)))
    }
}

/// What the Wi-Fi receiver is doing. It is put into words when shown, so the
/// line follows the app's language.
enum TransferStatus: Equatable, Sendable {
    case idle
    case stoppedInBackground
    case noWiFi
    case starting
    case stopped
    case waitingForUpload
    /// The receiver's own explanation, already in the app's language.
    case waitingForNetwork(String)
    case receiving(String)
    case saved(String)
    case interrupted
    case notRunning
    case draining
    case expired

    /// The list below has the whole name of the file this one is about.
    var namesFile: Bool {
        switch self {
        case .receiving, .saved: return true
        default: return false
        }
    }

    /// Something is in the way, on the computer's side or in the network.
    var needsAttention: Bool {
        switch self {
        case .interrupted, .noWiFi, .waitingForNetwork: return true
        default: return false
        }
    }

    var message: String {
        switch self {
        case .idle: return tr("开启后，电脑浏览器即可传入视频和图片")
        case .stoppedInBackground: return tr("锁屏或离开 Prism 后会停止接收，请重新开启传输。")
        case .noWiFi: return tr("尚未连接可用的 Wi-Fi 网络")
        case .starting: return tr("正在开启 Wi-Fi 传输…")
        case .stopped: return tr("Wi-Fi 传输已关闭")
        case .waitingForUpload: return tr("等待电脑上传")
        case .waitingForNetwork(let message): return message
        case .receiving(let name): return tr("正在接收 %@", name)
        case .saved(let name): return tr("%@ 已存入媒体库", name)
        case .interrupted: return tr("传输中断，可在电脑浏览器中重试")
        case .notRunning: return tr("Wi-Fi 传输未开启")
        case .draining: return tr("会话已到期，当前文件传完后将自动关闭接收。")
        case .expired: return tr("会话已过期，请在手机中重新开启 Wi-Fi 传输。")
        }
    }
}

/// Own this object for the lifetime of the app. Its receiver performs all socket
/// and file work on a private serial queue; only throttled progress reaches UI.
@MainActor
final class TransferStore: ObservableObject {
    @Published private(set) var isRunning = false
    /// From the switch until the receiver has an address or says what is in the
    /// way. That takes a tenth of a second: the page stays as it is and changes
    /// once. After a while the wait is put into words, and this is over.
    @Published private(set) var isOpening = false
    @Published private(set) var address: String?
    @Published private(set) var expiresAt: Date?
    /// `.idle` is the resting state; the page hides the status line for it.
    @Published private(set) var status = TransferStatus.idle
    @Published private(set) var uploads: [TransferUpload] = []
    @Published var errorMessage: String?
    /// `nil` until it has been read.
    @Published private(set) var freeBytes: Int64?

    private let rootURL: URL
    private let onImport: @MainActor () -> Void
    private var receiver: TransferReceiver?
    private var generation = UUID()
    private lazy var capacityReadings = PacedWork(shortestRest: .seconds(1)) { [weak self] in await self?.readCapacity() }
    private var openingTask: Task<Void, Never>?
    private var backgroundObserver: NSObjectProtocol?

    init(rootURL: URL, onImport: @escaping @MainActor () -> Void) {
        self.rootURL = rootURL
        self.onImport = onImport
        // Created once at launch, before any receiver can start.
        TransferReceiver.removeLeftoverUploads(in: rootURL)
        refreshCapacity()
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isRunning else { return }
                self.stop()
                self.status = .stoppedInBackground
            }
        }
    }

    deinit {
        receiver?.stop()
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
    }

    func start() {
        guard !isRunning else { return }
        guard let ip = TransferLocalAddress.wifiIPv4() else {
            errorMessage = tr("请先让 iPhone 和电脑连接同一个 Wi-Fi。")
            status = .noWiFi
            return
        }
        do { try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true) }
        catch {
            errorMessage = tr("无法访问媒体文件夹：%@", userMessage(for: error))
            return
        }
        generation = UUID()
        let currentGeneration = generation
        errorMessage = nil
        address = nil
        isRunning = true
        isOpening = true
        openingTask = Task { [weak self] in
            try? await Task.sleep(for: .noticeableWait)
            guard !Task.isCancelled, let self else { return }
            isOpening = false
            status = .starting
        }
        refreshCapacity()
        let receiver = TransferReceiver(rootURL: rootURL, address: ip) { [weak self] event in
            // Events originate from one serial receiver queue. Enqueue onto the
            // main queue in that order, so waiting cannot overwrite a later ready.
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == currentGeneration else { return }
                self.receive(event)
            }
        }
        self.receiver = receiver
        receiver.start()
    }

    func stop() {
        endOpening()
        generation = UUID()
        receiver?.stop()
        receiver = nil
        isRunning = false
        expiresAt = nil
        address = nil
        status = .stopped
        for index in uploads.indices where uploads[index].state == .receiving {
            uploads[index].state = .failed
            uploads[index].errorMessage = tr("传输已停止，请在电脑浏览器中重试。")
        }
        refreshCapacity()
    }

    private func endOpening() {
        openingTask?.cancel()
        openingTask = nil
        isOpening = false
    }

    /// Not for every file of a folder that comes in, only once in a while.
    func refreshCapacity() { capacityReadings.request() }

    /// Off the main thread, because the system may first have to add up what it
    /// could clear.
    private func readCapacity() async {
        freeBytes = await Task.detached(priority: .userInitiated) { [rootURL] in
            StorageCapacity.available(at: rootURL)
        }.value
    }

    private func receive(_ event: TransferReceiver.Event) {
        endOpening()
        switch event {
        case .ready(let address, let expiresAt):
            self.expiresAt = expiresAt
            self.address = address
            status = .waitingForUpload
        case .waiting(let message):
            address = nil
            status = .waitingForNetwork(message)
        case .draining:
            address = nil
            status = .draining
        case .expired:
            stop()
            status = .expired
        case .upload(let upload):
            let draining = status == .draining
            if let index = uploads.firstIndex(where: { $0.id == upload.id }) {
                uploads[index] = upload
            } else {
                uploads.insert(upload, at: 0)
                if uploads.count > 50 {
                    // A session receives at most two files at once; retain recent
                    // completed entries without removing a live transfer.
                    while uploads.count > 50,
                          let last = uploads.lastIndex(where: { $0.state != .receiving }) {
                        uploads.remove(at: last)
                    }
                }
            }
            if upload.state == .receiving { status = .receiving(upload.name) }
            if upload.state == .completed {
                status = .saved(upload.name)
                refreshCapacity()
                onImport()
            }
            if upload.state == .failed {
                status = .interrupted
                refreshCapacity()
            }
            if draining { status = .draining }
        case .failed(let message):
            stop()
            errorMessage = message
            status = .notRunning
        }
    }
}
