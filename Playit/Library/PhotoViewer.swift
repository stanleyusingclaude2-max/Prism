import SwiftUI
import UIKit
import PlayitCore

/// Which picture the viewer shows. The page that opened the viewer keeps it: on
/// iOS 26 everything a page of the library shows over itself is built anew when
/// the text size changes, and the viewer was back at the picture it opened with.
@MainActor
final class PhotoPlace: ObservableObject, Identifiable {
    @Published fileprivate(set) var selectedID: String
    /// Its number in the list. Once it is deleted, the photo with this number
    /// is the next one.
    fileprivate(set) var index = 0

    init(_ id: String) { selectedID = id }
}

struct PhotoViewer: View {
    /// Used for file locations only, so it is deliberately not observed: an
    /// observed store re-rendered every page whenever background metadata arrived.
    let store: LibraryStore
    let items: [MediaItem]
    // Reuse the inverse index for toolbar updates and each swipe.
    private let positions: [String: Int]
    private let snapshotID = UUID()
    @ObservedObject private var place: PhotoPlace
    @Environment(\.dismiss) private var dismiss
    @State private var chromeHidden = false
    @State private var asksToDelete = false
    /// The photo whose file goes just now, or has gone.
    @State private var deleted: MediaItem?
    @State private var failure: String?

    init(store: LibraryStore, items: [MediaItem], place: PhotoPlace) {
        self.store = store
        self.items = items
        self.place = place
        positions = Dictionary(items.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    private var index: Int? {
        positions[place.selectedID] ?? (items.isEmpty ? nil : min(place.index, items.count - 1))
    }
    private var current: MediaItem? { index.map { items[$0] } }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                // Pages always fill the screen, so hiding the bars never resizes
                // (and so never resets the zoom of) the current photo.
                PhotoPager(store: store, items: items, positions: positions, snapshotID: snapshotID, place: place, onSingleTap: toggleChrome)
                    .ignoresSafeArea()
                if !chromeHidden, let index {
                    // Delete is where Photos has it, in reach of the thumb.
                    ViewThatFits(in: .horizontal) {
                        details(of: items[index], at: index)
                            // As much room on both sides, so they stay in the middle.
                            .padding(.horizontal, 44 + 12)
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .trailing) { deleteButton }
                        // The largest text needs the room on the other side too.
                        HStack(spacing: 12) {
                            details(of: items[index], at: index).frame(maxWidth: .infinity)
                            deleteButton
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .clearOfWindowButtons(margin: 16)
                    .transition(.opacity)
                }
            }
            .background(Color.black.ignoresSafeArea())
            .appBar(current?.displayTitle ?? tr("图片"), in: .cover, background: Color.black.opacity(0.6))
            .toolbar(chromeHidden ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                // White like the video player's controls; the tint would have
                // made both the accent colour over every photo.
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        DesignIcon(name: "IconClose", size: 20).foregroundStyle(Theme.text)
                    }
                    .accessibilityLabel("关闭图片")
                    .accessibilityIdentifier("photo.close")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let current {
                        ShareLink(item: store.url(for: current)) {
                            Image(systemName: "square.and.arrow.up").foregroundStyle(Theme.text)
                        }
                        // The symbol's own name follows the phone, not the
                        // language chosen in the app.
                        .accessibilityLabel("分享")
                    }
                }
            }
        }
        .tint(Theme.accent)
        .appTextStyle()
        .preferredColorScheme(.dark)
        .statusBarHidden(chromeHidden)
        .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        .onChange(of: items.isEmpty) { _, isEmpty in
            // Every photo was removed while the viewer was open.
            if isEmpty { dismiss() }
        }
        .fileDeletionAlert(count: 1, isPresented: $asksToDelete, onDelete: deleteCurrent)
        .alert("操作未完成", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    private func details(of item: MediaItem, at index: Int) -> some View {
        VStack(spacing: 4) {
            Text("\(index + 1) / \(items.count)")
                .font(AppTypography.numeric(.subheadline))
                .foregroundStyle(Theme.text)
            Text(item.displayMetadata).font(AppTypography.caption).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        // A capsule around the usual two lines, but no circle around four.
        .glass(RoundedRectangle(cornerRadius: 32, style: .continuous), darkness: 0.4)
        .allowsHitTesting(false)
    }

    private var deleteButton: some View {
        Button { asksToDelete = true } label: { Image(systemName: "trash").font(.system(size: 18)) }
            .buttonStyle(ChromeIconButtonStyle())
            .disabled(deleted != nil && deleted == current)
            .accessibilityLabel("删除")
            .accessibilityIdentifier("photo.delete")
    }

    private func deleteCurrent() {
        guard let item = current else { return }
        deleted = item
        Task {
            do {
                try await store.deleteOpened(item)
                // A photo opened from another app is in no list that tells.
                if items.count == 1 { dismiss() }
            } catch {
                deleted = nil
                failure = userMessage(for: error)
            }
        }
    }

    private func toggleChrome() {
        withAnimation(.easeInOut(duration: 0.2)) { chromeHidden.toggle() }
    }
}

/// A UIKit pager. Only the visible page and its neighbours exist, so swiping
/// costs the same with ten photos or ten thousand. SwiftUI's paging TabView
/// rebuilt the whole list of pages whenever the selection changed, which made
/// large libraries stall in the middle of a swipe.
private struct PhotoPager: UIViewControllerRepresentable {
    let store: LibraryStore
    let items: [MediaItem]
    let positions: [String: Int]
    let snapshotID: UUID
    let place: PhotoPlace
    let onSingleTap: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal,
                                         options: [.interPageSpacing: 16])
        pager.view.backgroundColor = .black
        pager.dataSource = context.coordinator
        pager.delegate = context.coordinator
        context.coordinator.attach(to: pager)
        return pager
    }

    func updateUIViewController(_ pager: UIPageViewController, context: Context) {
        context.coordinator.update(parent: self)
    }

    @MainActor
    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        private var parent: PhotoPager
        private weak var pager: UIPageViewController?
        private var items: [MediaItem] = []
        private var positions: [String: Int] = [:]
        private var currentIndex = 0
        private var isTransitioning = false
        /// The list as it was before a library change that arrived mid-swipe.
        private var itemsBeforeDeferredReload: [MediaItem]?

        init(parent: PhotoPager) {
            self.parent = parent
            super.init()
        }

        func attach(to pager: UIPageViewController) {
            self.pager = pager
            setItems(parent.items)
            guard !items.isEmpty else { return }
            currentIndex = min(positions[parent.place.selectedID] ?? 0, items.count - 1)
            parent.place.index = currentIndex
            pager.setViewControllers([makePage(at: currentIndex)], direction: .forward, animated: false)
        }

        func update(parent: PhotoPager) {
            let changed = self.parent.snapshotID != parent.snapshotID
            self.parent = parent
            guard changed else { return }
            let previous = items
            setItems(parent.items)
            reloadPages(previous: previous)
        }

        private func setItems(_ newItems: [MediaItem]) {
            items = newItems
            positions = parent.positions
        }

        /// The library changed while the viewer is open, for example when a Wi-Fi
        /// transfer finished. Keep the photo on screen when it still exists;
        /// otherwise show the photo that took its place.
        private func reloadPages(previous: [MediaItem]) {
            guard let pager, !items.isEmpty else { return }
            if isTransitioning {
                if itemsBeforeDeferredReload == nil { itemsBeforeDeferredReload = previous }
                return
            }
            if let page = pager.viewControllers?.first as? PhotoPageController,
               let index = positions[page.itemID] {
                currentIndex = index
                parent.place.index = index
                let oldIndex = previous.firstIndex { $0.id == page.itemID }
                guard versions(around: oldIndex, in: previous) != versions(around: index, in: items) else { return }
                // A new page instance drops the pager's cached neighbours.
                pager.setViewControllers([makePage(at: index)], direction: .forward, animated: false)
                return
            }
            let wasLast = currentIndex >= items.count
            currentIndex = min(currentIndex, items.count - 1)
            slide(to: currentIndex, direction: wasLast ? .reverse : .forward)
            select(items[currentIndex].id)
        }

        /// The next photo comes in as after a swipe.
        private func slide(to index: Int, direction: UIPageViewController.NavigationDirection) {
            guard let pager else { return }
            let page = makePage(at: index)
            guard !UIAccessibility.isReduceMotionEnabled else {
                pager.setViewControllers([page], direction: direction, animated: false)
                announce(index)
                return
            }
            isTransitioning = true
            pager.view.isUserInteractionEnabled = false
            pager.setViewControllers([page], direction: direction, animated: true) { [weak self] _ in
                // Not inside the pager's own animation.
                Task { @MainActor [weak self] in self?.finishSlide(to: page) }
            }
        }

        private func finishSlide(to page: PhotoPageController) {
            guard let pager else { return }
            // The pager keeps the page it slid away as the new one's neighbour,
            // and a swipe back showed the deleted photo. This drops it.
            pager.setViewControllers([page], direction: .forward, animated: false)
            pager.view.isUserInteractionEnabled = true
            isTransitioning = false
            announce(currentIndex)
            reloadIfDeferred()
        }

        private func reloadIfDeferred() {
            guard let previous = itemsBeforeDeferredReload else { return }
            itemsBeforeDeferredReload = nil
            reloadPages(previous: previous)
        }

        private struct FileVersion: Equatable {
            let path: String
            let modified: Date
            let size: Int64
            let fileNumber: UInt64?
        }

        private func versions(around index: Int?, in list: [MediaItem]) -> [FileVersion?] {
            guard let index else { return [] }
            return [index - 1, index, index + 1].map { offset in
                guard list.indices.contains(offset) else { return nil }
                let item = list[offset]
                return FileVersion(path: item.id, modified: item.modifiedAt, size: item.byteCount, fileNumber: item.fileNumber)
            }
        }

        /// Writes the selection back to SwiftUI after the current view update.
        private func select(_ id: String) {
            let place = parent.place
            place.index = currentIndex
            guard place.selectedID != id else { return }
            Task { @MainActor in place.selectedID = id }
        }

        private func makePage(at index: Int) -> PhotoPageController {
            let item = items[index]
            let page = PhotoPageController(item: item, url: parent.store.url(for: item))
            page.onSingleTap = { [weak self] in self?.parent.onSingleTap() }
            page.onAccessibilityScroll = { [weak self] direction in self?.step(direction) ?? false }
            return page
        }

        /// VoiceOver's three-finger swipe moves one photo and announces the position.
        private func step(_ direction: UIAccessibilityScrollDirection) -> Bool {
            let offset: Int
            switch direction {
            case .left, .next: offset = 1
            case .right, .previous: offset = -1
            default: return false
            }
            let target = currentIndex + offset
            guard let pager, !isTransitioning, items.indices.contains(target) else { return false }
            pager.setViewControllers([makePage(at: target)], direction: offset > 0 ? .forward : .reverse, animated: false)
            currentIndex = target
            select(items[target].id)
            announce(target)
            return true
        }

        private func announce(_ index: Int) {
            UIAccessibility.post(notification: .pageScrolled, argument: tr("第 %lld 张，共 %lld 张", index + 1, items.count))
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? PhotoPageController,
                  let index = positions[page.itemID], index > 0 else { return nil }
            return makePage(at: index - 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let page = viewController as? PhotoPageController,
                  let index = positions[page.itemID], index + 1 < items.count else { return nil }
            return makePage(at: index + 1)
        }

        func pageViewController(_ pageViewController: UIPageViewController,
                                willTransitionTo pendingViewControllers: [UIViewController]) {
            isTransitioning = true
        }

        func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            isTransitioning = false
            if completed, let page = pageViewController.viewControllers?.first as? PhotoPageController,
               let index = positions[page.itemID] {
                currentIndex = index
                select(page.itemID)
            }
            reloadIfDeferred()
        }
    }
}

/// Cancels a page's loading when the pager lets go of the page.
private final class PageLoadingTasks {
    var tasks: [Task<Void, Never>] = []

    func cancel() {
        for task in tasks { task.cancel() }
        tasks.removeAll()
    }

    deinit { cancel() }
}

/// What a page says where its picture cannot be shown, or over a picture whose
/// sharper version for a closer look did not load. SwiftUI draws it: UIKit sets
/// lines of Chinese in D-DIN as close as D-DIN's own, each touching the next.
/// The page is UIKit's, so the language chosen in the app does not reach its
/// texts by themselves; `tr` looks them up in it.
private struct PhotoFailure: View {
    let showsPicture: Bool
    let retry: () -> Void

    var body: some View {
        Group {
            if showsPicture {
                Button(action: retry) {
                    Label { Text(tr("高清加载失败，点此重试")) } icon: { Image(systemName: "arrow.clockwise") }
                        .font(AppTypography.subheadline)
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .frame(minHeight: 44)
                        .glass(RoundedRectangle(cornerRadius: 12, style: .continuous), darkness: 0.55)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("photo.retry")
                .padding(24)
            } else {
                FailureCard(title: tr("无法预览此图片"), reason: tr("文件可能损坏，或图片编码暂不受系统支持。"),
                            buttonTitle: tr("重试"), buttonIdentifier: "photo.retry", action: retry)
            }
        }
        // As over a video: a card in larger text would not fit a phone on its side.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// One photo page. The grid's thumbnail, when it is still in memory, appears
/// at once. A larger decode is requested only after zooming in.
private final class PhotoPageController: UIViewController {
    let itemID: String
    var onSingleTap: () -> Void = {}
    var onAccessibilityScroll: (UIAccessibilityScrollDirection) -> Bool = { _ in false }

    private let item: MediaItem
    private let url: URL
    private let photo = ZoomablePhotoContainer()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var failure: UIHostingController<PhotoFailure>?
    private let loading = PageLoadingTasks()
    private var requestedDimension = MediaThumbnailLoader.photoDimension
    private var canLoadDetail = false

    init(item: MediaItem, url: URL) {
        self.item = item
        self.url = url
        itemID = item.id
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadView() {
        let page = PhotoPageView()
        page.onAccessibilityScroll = { [weak self] direction in self?.onAccessibilityScroll(direction) ?? false }
        view = page
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.isAccessibilityElement = true
        view.accessibilityLabel = item.filename
        view.accessibilityTraits = .image

        photo.frame = view.bounds
        photo.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        photo.onSingleTap = { [weak self] in self?.onSingleTap() }
        photo.onZoom = { [weak self] in self?.loadDetailIfNeeded() }
        view.addSubview(photo)

        spinner.color = Theme.uiAccent
        spinner.hidesWhenStopped = true
        spinner.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(spinner)

        NSLayoutConstraint.activate([
            spinner.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            spinner.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        // The grid's picture, else the list row's, shows until the page decodes.
        for size in [MediaThumbnailLoader.gridDimension, MediaThumbnailLoader.thumbnailDimension] {
            let previewKey = ThumbnailStore.key(for: item, url: url, maxDimension: size)
            if let preview = ThumbnailStore.shared.memoryImage(forKey: previewKey, maxDimension: size) {
                photo.setImage(preview)
                break
            }
        }
        load(dimension: MediaThumbnailLoader.photoDimension)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        placeFailure()
    }

    private func showFailure() {
        removeFailure()
        let notice = UIHostingController(rootView: PhotoFailure(showsPicture: photo.hasImage) { [weak self] in
            guard let self else { return }
            load(dimension: requestedDimension)
        })
        notice.safeAreaRegions = []
        notice.view.backgroundColor = .clear
        addChild(notice)
        view.addSubview(notice.view)
        notice.didMove(toParent: self)
        failure = notice
        placeFailure()
        if view.window != nil { UIAccessibility.post(notification: .layoutChanged, argument: notice.view) }
    }

    /// In the middle, and no larger than it is: beside it the page takes taps.
    private func placeFailure() {
        guard let failure else { return }
        let size = failure.sizeThatFits(in: view.bounds.size)
        failure.view.frame = CGRect(x: view.bounds.midX - size.width / 2, y: view.bounds.midY - size.height / 2,
                                    width: size.width, height: size.height).integral
    }

    private func removeFailure() {
        guard let failure else { return }
        failure.willMove(toParent: nil)
        failure.view.removeFromSuperview()
        failure.removeFromParent()
        self.failure = nil
    }

    private func loadDetailIfNeeded() {
        guard canLoadDetail, photo.isMagnified else { return }
        canLoadDetail = false
        load(dimension: MediaThumbnailLoader.detailDimension)
    }

    private func load(dimension: Int) {
        loading.cancel()
        requestedDimension = dimension
        removeFailure()
        view.isAccessibilityElement = true
        view.accessibilityLabel = item.filename
        let item = item
        let url = url
        loading.tasks.append(Task { [weak self] in
            let image = await MediaThumbnailLoader.image(for: item, at: url, maxDimension: dimension)
            guard !Task.isCancelled else { return }
            self?.show(image)
        })
        loading.tasks.append(Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.spinner.startAnimating()
        })
    }

    private func show(_ image: UIImage?) {
        loading.cancel()
        spinner.stopAnimating()
        guard let image else {
            view.isAccessibilityElement = false
            showFailure()
            return
        }
        photo.setImage(image, resetZoom: false)
        let sourceSize = max(item.pixelWidth ?? 0, item.pixelHeight ?? 0)
        let decodedSize = max(image.size.width, image.size.height) * image.scale
        canLoadDetail = requestedDimension == MediaThumbnailLoader.photoDimension &&
            decodedSize >= CGFloat(requestedDimension) && (sourceSize == 0 || sourceSize > requestedDimension)
        loadDetailIfNeeded()
    }
}

/// The page's root view; it also turns VoiceOver's three-finger swipes into page changes.
private final class PhotoPageView: UIView {
    var onAccessibilityScroll: (UIAccessibilityScrollDirection) -> Bool = { _ in false }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        onAccessibilityScroll(direction)
    }
}

private final class ZoomablePhotoContainer: UIView, UIScrollViewDelegate {
    private let scroll = UIScrollView()
    private let imageView = UIImageView()
    private var lastSize = CGSize.zero
    private var needsFit = true
    private var fitting = false
    var onZoom: () -> Void = {}
    var isMagnified: Bool { scroll.zoomScale >= 1.5 }
    var onSingleTap: () -> Void = {}
    var hasImage: Bool { imageView.image != nil }

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.delegate = self
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 5
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.bouncesZoom = true
        // The page already fills the screen; centerImage() owns the insets, so a
        // magnified photo does not jump when the system safe area would apply.
        scroll.contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        scroll.addSubview(imageView)
        addSubview(scroll)
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(doubleTap)
        // Photos keep double-tap zoom, so a single tap toggles the bars after it fails.
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(singleTapped(_:)))
        singleTap.require(toFail: doubleTap)
        scroll.addGestureRecognizer(singleTap)
    }

    @objc private func singleTapped(_ recognizer: UITapGestureRecognizer) {
        if recognizer.state == .ended { onSingleTap() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setImage(_ image: UIImage, resetZoom: Bool = true) {
        guard imageView.image !== image else { return }
        imageView.image = image
        needsFit = true
        if resetZoom { scroll.setZoomScale(1, animated: false) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !fitting, bounds.width > 0, bounds.height > 0,
              lastSize != bounds.size || needsFit else { return }
        // A sharper decode must not interrupt an active pinch.
        if scroll.isZooming && lastSize == bounds.size { return }
        fitting = true
        defer { fitting = false }
        let zoom = scroll.zoomScale
        let focus = PhotoLayout.focus(offset: scroll.contentOffset, content: scroll.contentSize, viewport: lastSize)
        scroll.zoomScale = 1
        scroll.frame = bounds
        let size = PhotoLayout.fittedSize(image: imageView.image?.size ?? .zero, viewport: bounds.size)
        imageView.frame = CGRect(origin: .zero, size: size)
        scroll.contentSize = size
        lastSize = bounds.size
        needsFit = false
        scroll.zoomScale = zoom
        centerImage()
        scroll.contentOffset = PhotoLayout.offset(focus: focus, content: scroll.contentSize, viewport: bounds.size)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { if !fitting { centerImage() } }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        if needsFit { setNeedsLayout() }
        if !fitting && isMagnified { onZoom() }
    }

    private func centerImage() {
        let x = max(0, (scroll.bounds.width - scroll.contentSize.width) / 2)
        let y = max(0, (scroll.bounds.height - scroll.contentSize.height) / 2)
        scroll.contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    @objc private func doubleTapped(_ recognizer: UITapGestureRecognizer) {
        if scroll.zoomScale > 1.01 {
            scroll.setZoomScale(1, animated: true)
        } else {
            guard hasImage else { return }
            let tap = recognizer.location(in: imageView)
            let point = CGPoint(x: min(max(0, tap.x), imageView.bounds.width),
                                y: min(max(0, tap.y), imageView.bounds.height))
            let scale: CGFloat = 2.5
            let size = CGSize(width: scroll.bounds.width / scale, height: scroll.bounds.height / scale)
            scroll.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height), animated: true)
        }
    }
}
