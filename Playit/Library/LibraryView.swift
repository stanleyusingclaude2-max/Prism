import SwiftUI
import UIKit
import UniformTypeIdentifiers
import PlayitCore

private enum LibraryCategory: String, CaseIterable, Identifiable, Sendable {
    case videos, images, folders
    var id: Self { self }
    var title: String {
        switch self { case .videos: return tr("所有视频"); case .images: return tr("所有图片"); case .folders: return tr("文件夹") }
    }
    var kind: MediaKind? {
        switch self { case .videos: return .video; case .images: return .image; case .folders: return nil }
    }
}

private struct FolderRoute: Hashable { let path: String }
/// Folders and files picked in selection mode, waiting for confirmation.
private struct SelectionDeletion {
    let folders: [MediaFolder]
    let files: [MediaItem]
}
private struct LibraryQueryRequest: Hashable, Sendable {
    let category: LibraryCategory
    let search: String
    let folder: String?
    let sort: MediaSort
    let direction: SortDirection
    /// 0 until the library has been read.
    let revision: Int
}

/// The files found for a request. A page keeps them until it has the next
/// answer: while it had none it said for a moment that there was nothing.
private struct LibraryAnswer {
    let request: LibraryQueryRequest
    let files: [MediaItem]
    let ids: Set<String>
    let libraryIsEmpty: Bool
}

struct LibraryView: View {
    @ObservedObject var store: LibraryStore
    let onPlay: (MediaItem, [MediaItem]) -> Void
    let onTransfer: () -> Void
    @State private var category: LibraryCategory = .videos
    @State private var routes: [FolderRoute] = []
    /// The page where files are being selected: its folder, or "" for the
    /// library's own.
    @State private var selectingPage: String?

    private var pageOnScreen: String { routes.last?.path ?? "" }

    var body: some View {
        NavigationStack(path: $routes) {
            browser(folder: nil)
                .navigationDestination(for: FolderRoute.self) { route in browser(folder: route.path) }
        }
        // Out here and not on each page: iOS 17 left the tab bar where it was
        // when a folder's page asked for its room after it had opened.
        .tabBarMakesRoom(selectingPage == pageOnScreen)
        .tint(Theme.accent)
        .appTextStyle()
        // A page that is left in the middle of a selection does not say so.
        .onChange(of: routes) { _, _ in selectingPage = nil }
        .onChange(of: store.folderRemoval) { _, removal in
            if let index = routes.firstIndex(where: { removal.paths.contains($0.path) }) {
                routes.removeSubrange(index...)
            }
        }
    }

    private func browser(folder: String?) -> some View {
        LibraryBrowser(
            store: store, folderPath: folder, category: $category,
            onNavigate: { routes.append(FolderRoute(path: $0)) },
            onFolderDeleted: { path in
                if let index = routes.firstIndex(where: { $0.path == path || $0.path.hasPrefix(path + "/") }) {
                    routes.removeSubrange(index...)
                }
            },
            onSelecting: { selects in
                let page = folder ?? ""
                if selects { selectingPage = page } else if selectingPage == page { selectingPage = nil }
            },
            onPlay: onPlay, onTransfer: onTransfer
        )
        .readingPageMargins()
    }
}

private struct LibraryBrowser: View {
    @ObservedObject var store: LibraryStore
    let folderPath: String?
    @Binding var category: LibraryCategory
    let onNavigate: (String) -> Void
    let onFolderDeleted: (String) -> Void
    let onSelecting: (Bool) -> Void
    let onPlay: (MediaItem, [MediaItem]) -> Void
    let onTransfer: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.pageMargins) private var margins
    @Environment(\.openedFiles) private var openedFiles
    @ScaledMetric(relativeTo: .caption) private var scaledHeaderSymbolSize: CGFloat = 16
    /// An iPad begins with the grid: a list leaves most of its width empty.
    @AppStorage("library.videoGrid") private var videoGrid = UIDevice.current.userInterfaceIdiom == .pad
    @AppStorage("library.sort") private var sortRaw = MediaSort.importedAt.rawValue
    @AppStorage("library.direction") private var directionRaw = SortDirection.descending.rawValue
    @State private var query = ""
    @State private var pinsSearchField = SearchFieldAboveList.isNeeded
    @State private var listing = FolderListing()
    @State private var showImporter = false
    @State private var showPhotoPicker = false
    @State private var showCreateFolder = false
    @State private var showsAbout = false
    @State private var aboutPath = NavigationPath()
    @State private var showsLanguage = false
    @State private var newFolderName = ""
    @State private var renameItem: MediaItem?
    @State private var renameValue = ""
    @State private var deleteItems: [MediaItem] = []
    @State private var folderToDelete: MediaFolder?
    @State private var isDeletingFolder = false
    @State private var moveItems: [MediaItem] = []
    @State private var isSelecting = false
    /// Selected files by id, and selected folders by path.
    @State private var selectedFiles = [String: MediaItem]()
    @State private var selectedFolders = Set<String>()
    @State private var selectionDeletion: SelectionDeletion?
    @State private var selectedPhoto: PhotoPlace?
    /// What is on the page. None before the library has been read.
    @State private var answer: LibraryAnswer?
    @State private var folderRevision = -1
    @State private var reviewingSelection = false
    @State private var choosingScope = false
    @State private var pendingMove = false

    private var selectionReady: Bool {
        answer?.request == request && (effectiveCategory != .folders || folderRevision == store.revision)
    }

    private var marked: MediaSelection { MediaSelection(files: Set(selectedFiles.keys), folders: selectedFolders) }
    private var visibleScope: MediaSelection {
        MediaSelection(files: answer?.ids ?? [], folders: Set(filteredFolders.map(\.path)))
    }
    private var hiddenCount: Int {
        guard selectionReady, selectionCount > 0 else { return 0 }
        return selectionCount - marked.restricted(to: visibleScope).count
    }

    private var sort: MediaSort {
        let saved = MediaSort(rawValue: sortRaw) ?? .importedAt
        return effectiveCategory == .images && [.duration, .lastPlayedAt].contains(saved) ? .importedAt : saved
    }
    private var availableSorts: [MediaSort] {
        MediaSort.allCases.filter { effectiveCategory != .images || ![.duration, .lastPlayedAt].contains($0) }
    }
    private var direction: SortDirection { SortDirection(rawValue: directionRaw) ?? .descending }
    /// Inside a folder the browser always shows that folder's own contents; the
    /// "all videos / all images" summaries belong to the library root.
    private var effectiveCategory: LibraryCategory { folderPath == nil ? category : .folders }
    /// The category on the page. The control above it is ahead of it while the
    /// files of another one are looked up.
    private var shownCategory: LibraryCategory { answer?.request.category ?? effectiveCategory }
    /// Keyboards add a space after a suggested word, and spaces alone are not a
    /// search.
    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var request: LibraryQueryRequest {
        LibraryQueryRequest(category: effectiveCategory, search: searchText, folder: folderPath, sort: sort,
                            direction: direction, revision: store.queryRevision)
    }
    /// The request, once it can be answered. The library has to be read first. On
    /// a page with folders these have to be there too, so that the files come
    /// with them and not one after the other.
    private var dueRequest: LibraryQueryRequest? {
        let request = request
        let waitsForFolders = request.category == .folders && folderRevision < 0 && store.revision > 0
        return request.revision == 0 || waitsForFolders ? nil : request
    }
    private var filteredItems: [MediaItem] { answer?.files ?? [] }
    /// The folders on screen. A search finds those in subfolders too, as it does
    /// with files. Only names can be compared, so any other order keeps them
    /// from A to Z.
    private var filteredFolders: [MediaFolder] {
        guard let request = answer?.request, request.category == .folders else { return [] }
        let shown = request.search.isEmpty
            ? listing.children : listing.descendants.filter { $0.name.localizedStandardContains(request.search) }
        return request.sort == .name && request.direction == .descending ? shown.reversed() : shown
    }
    private var selectedItems: [MediaItem] {
        selectedFiles.values.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
    private var selectedFolderList: [MediaFolder] { listing.descendants.filter { selectedFolders.contains($0.path) } }
    private var selectionCount: Int { selectedFiles.count + selectedFolders.count }
    private var canSelect: Bool { selectionReady && hasResults }
    private var allVisibleSelected: Bool { canSelect && marked.covers(visibleScope) }
    private var photoItems: [MediaItem] { filteredItems.filter { $0.kind == .image } }
    private var hasResults: Bool { !filteredItems.isEmpty || !filteredFolders.isEmpty }
    private var countText: String {
        switch shownCategory {
        case .videos: return tr("%lld 个视频", filteredItems.count)
        case .images: return tr("%lld 张图片", filteredItems.count)
        case .folders:
            let (folders, files) = (filteredFolders.count, filteredItems.count)
            return answer?.request.search.isEmpty ?? true
                ? Self.summary(folders: folders, files: files) : tr("找到 %lld 项", folders + files)
        }
    }

    // Each opaque property gives the compiler a separate type-checking boundary.
    var body: some View { browserWithSelectionDeleteAlert }

    private var browserContent: some View {
        resultsContent
            .modifier(SearchFieldAboveList(list: listKind, isPinned: $pinsSearchField))
            // Pinned below the navigation bar, while the list stays the primary
            // scroll view so the large title and the search field can collapse.
            .safeAreaInset(edge: .top, spacing: 0) {
                if folderPath == nil { categoryBar }
            }
    }

    private var listKind: ListKind {
        guard hasResults else { return .empty }
        return shownCategory == .images || (shownCategory == .videos && videoGrid)
            ? .grid(shownCategory) : .rows(shownCategory)
    }

    @ViewBuilder private var resultsContent: some View {
        switch listKind {
        case .grid: mediaGrid.id(listKind)
        case .rows: mediaList.id(listKind)
        case .empty:
            GeometryReader { geometry in
                ScrollView {
                    emptyState.frame(minHeight: max(200, geometry.size.height - 48))
                }
                .refreshable { await store.refresh() }
            }
        }
    }

    private var browserLayout: some View {
        browserContent
            .font(AppTypography.body)
            .background(Theme.bg)
            // Inline everywhere: on iOS 26 the large title was laid out but not drawn,
            // leaving an empty band above the search field.
            .appBar(folderPath.map { ($0 as NSString).lastPathComponent } ?? "Prism",
                    in: folderPath == nil ? .library : .tabPage)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: pinsSearchField ? .always : .automatic),
                        prompt: Text(searchPlaceholder))
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            // For the search field: the content above has its own font again.
            .font(AppTypography.searchField(at: dynamicTypeSize))
            .background { if LanguageSettings.shared.interfaceIsTurned { SearchFieldSymbol() } }
            .overlay(alignment: .topLeading) {
                FieldTrialProbe(list: listKind).frame(width: 4, height: 4).allowsHitTesting(false)
            }
            .onChange(of: effectiveCategory) { _, _ in if FieldTrial.variant == 6 { pinsSearchField = true } }
            .toolbar { navigationToolbar }
            .prismBrandToolbar(isVisible: folderPath == nil) { showsAbout = true }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomStatus }
    }

    private var browserWithTasks: some View {
        browserLayout
            .task(id: "\(folderPath ?? ""): \(store.revision): \(isDeletingFolder): \(effectiveCategory.rawValue)") { await reloadFolders() }
            .task(id: dueRequest) { await updateResults() }
            .onChange(of: store.items.isEmpty) { wasEmpty, isEmpty in
                guard wasEmpty, !isEmpty, folderPath == nil, searchText.isEmpty, category != .folders,
                      let kind = store.items.first?.kind,
                      store.items.allSatisfy({ $0.kind == kind }) else { return }
                category = kind == .image ? .images : .videos
            }
            // Files only disappear through a rescan or a folder deletion, and both
            // bump the revision. Comparing the whole item list on every update did not scale.
            .onChange(of: store.revision) { _, _ in
                // Once a deletion is done, the selection is over. Until then the
                // bar keeps its count, and does not drop to what is left.
                if !isDeletingFolder { dropVanishedFiles() }
            }
    }

    private func dropVanishedFiles() {
        guard !selectedFiles.isEmpty else { return }
        var surviving = [String: MediaItem]()
        var changed = false
        for item in store.items {
            guard let original = selectedFiles[item.id] else { continue }
            if original.matchesVersion(of: item) { surviving[item.id] = original }
            else { changed = true }
        }
        selectedFiles = surviving
        if changed { store.report(tr("文件已更改，请重新选择。")) }
    }

    private var browserWithImporter: some View {
        browserWithTasks
            .onChange(of: openedFiles) { _, _ in closeWhatIsOpen() }
            .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: true,
                          onCompletion: importSelectedFiles)
    }

    private func closeWhatIsOpen() {
        showImporter = false
        showPhotoPicker = false
        reviewingSelection = false
        choosingScope = false
        moveItems = []
        showsAbout = false
        showsLanguage = false
        selectedPhoto = nil
        showCreateFolder = false
        renameItem = nil
        deleteItems = []
        folderToDelete = nil
        selectionDeletion = nil
    }

    private var browserWithSheets: some View {
        browserWithImporter
            .sheet(isPresented: $showPhotoPicker) {
                PhotoImportPicker { providers in
                    showPhotoPicker = false
                    guard !providers.isEmpty else { return }
                    Task { await store.importPhotos(providers, into: folderPath) }
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $reviewingSelection) { selectionReview }
            .sheet(isPresented: movePresented) {
                MoveDestinationSheet(store: store, onMove: moveSelectedItems)
            }
            // Both sheets can hold the language picker; a new language is
            // applied to the rest of the interface once they close.
            .sheet(isPresented: $showsAbout, onDismiss: {
                aboutPath = NavigationPath()
                applyLanguage()
            }) { AboutView(path: $aboutPath) }
            .sheet(isPresented: $showsLanguage, onDismiss: applyLanguage) { LanguageSheet() }
            .fullScreenCover(item: $selectedPhoto) { PhotoViewer(store: store, items: photoItems, place: $0) }
    }

    private var browserWithCreateAlert: some View {
        browserWithSheets.alert("新建文件夹", isPresented: $showCreateFolder) {
            TextField("文件夹名称", text: $newFolderName)
                .autocorrectionDisabled()
                .accessibilityIdentifier("folder.nameInput")
            Button("取消", role: .cancel) { newFolderName = "" }
            Button("创建", action: createFolder)
                .disabled(waitsForFolderName)
                .accessibilityIdentifier("folder.create")
        }
    }

    /// On iOS 17 a button that is disabled when its alert comes up closes the alert
    /// and does nothing else, even once it can be tapped. There it always can be,
    /// and the library says that a folder needs a name.
    private var waitsForFolderName: Bool {
        guard #available(iOS 18.0, *) else { return false }
        return newFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var browserWithRenameAlert: some View {
        browserWithCreateAlert.alert("重命名", isPresented: renamePresented) {
            TextField("文件名称", text: $renameValue)
                .autocorrectionDisabled()
            Button("取消", role: .cancel) { renameItem = nil }
            Button("保存", action: saveRename)
                .disabled(renameValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: { Text("不填写扩展名时会保留原来的格式。") }
    }

    // Alerts, as nothing deleted comes back. A confirmation dialog is a bubble on
    // an iPad and, from iOS 26, on an iPhone: its arrow points at the view the
    // dialog belongs to, and in the middle of the page that was some other file.
    private var browserWithFileDeleteAlert: some View {
        browserWithRenameAlert.alert("删除 \(deleteItems.count) 个文件？", isPresented: fileDeletePresented) {
            Button("取消", role: .cancel) { deleteItems = [] }
            Button("删除", role: .destructive, action: deleteSelectedFiles)
        } message: { Text("文件将从 Prism 的本地媒体库中删除，变空的文件夹会自动清理。") }
    }

    private var browserWithFolderDeleteAlert: some View {
        browserWithFileDeleteAlert.alert("删除文件夹“\(folderToDelete?.name ?? "")”？", isPresented: folderDeletePresented) {
            Button("取消", role: .cancel) { folderToDelete = nil }
            Button("删除文件夹", role: .destructive, action: deleteSelectedFolder)
        } message: {
            Text("此文件夹及其中的所有文件、子文件夹都将从 Prism 删除，无法撤销。")
        }
    }

    private var browserWithSelectionDeleteAlert: some View {
        browserWithFolderDeleteAlert.alert(selectionDeletionTitle, isPresented: selectionDeletePresented,
                                           presenting: selectionDeletion) { pending in
            Button("取消", role: .cancel) { selectionDeletion = nil }
            Button("删除", role: .destructive) { deleteSelection(pending) }
        } message: { _ in
            Text("所选文件夹及其中的所有文件、子文件夹都将从 Prism 删除，无法撤销。")
        }
    }

    private var selectionDeletionTitle: String {
        guard let pending = selectionDeletion else { return "" }
        return pending.files.isEmpty
            ? tr("删除 %lld 个文件夹？", pending.folders.count)
            : tr("删除 %lld 个文件夹和 %lld 个文件？", pending.folders.count, pending.files.count)
    }

    private var movePresented: Binding<Bool> {
        Binding(get: { !moveItems.isEmpty }, set: { if !$0 { moveItems = [] } })
    }

    private var renamePresented: Binding<Bool> {
        Binding(get: { renameItem != nil }, set: { if !$0 { renameItem = nil } })
    }

    private var fileDeletePresented: Binding<Bool> {
        Binding(get: { !deleteItems.isEmpty }, set: { if !$0 { deleteItems = [] } })
    }

    private var folderDeletePresented: Binding<Bool> {
        Binding(get: { folderToDelete != nil }, set: { if !$0 { folderToDelete = nil } })
    }

    private var selectionDeletePresented: Binding<Bool> {
        Binding(get: { selectionDeletion != nil }, set: { if !$0 { selectionDeletion = nil } })
    }

    /// "2 个文件夹 · 6 个文件", leaving out a part that is zero.
    static func summary(folders: Int, files: Int) -> String {
        var parts: [String] = []
        if folders > 0 { parts.append(tr("%lld 个文件夹", folders)) }
        if files > 0 || folders == 0 { parts.append(tr("%lld 个文件", files)) }
        return MediaFormatting.details(parts)
    }

    /// A folder's contents, counted through its subfolders, without zero parts.
    static func summary(of folder: MediaFolder) -> String {
        var parts: [String] = []
        if folder.videoCount > 0 { parts.append(tr("%lld 个视频", folder.videoCount)) }
        if folder.imageCount > 0 { parts.append(tr("%lld 张图片", folder.imageCount)) }
        return parts.isEmpty ? tr("没有视频或图片") : MediaFormatting.details(parts)
    }

    private func applyLanguage() {
        LanguageSettings.shared.applyToInterface()
    }

    private func reloadFolders() async {
        // The folders may change while the page shows videos or images.
        guard effectiveCategory == .folders else { folderRevision = -1; return }
        guard store.revision > 0, !isDeletingFolder, !Task.isCancelled else { return }
        let revision = store.revision
        let snapshot = await store.folders(in: folderPath)
        guard !Task.isCancelled else { return }
        listing = snapshot
        folderRevision = revision
        selectedFolders.formIntersection(Set(snapshot.descendants.map(\.path)))
    }

    private func importSelectedFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls): Task { await store.importFiles(urls, into: folderPath) }
        case .failure(let error): store.report(userMessage(for: error))
        }
    }

    private func moveSelectedItems(to folder: String?) {
        let items = moveItems
        moveItems = []
        Task {
            if await store.move(items, to: folder) { endSelection() }
        }
    }

    private func createFolder() {
        let name = newFolderName
        newFolderName = ""
        Task {
            await store.createFolder(named: name, in: folderPath)
            category = .folders
        }
    }

    private func saveRename() {
        guard let item = renameItem else { return }
        let name = renameValue
        renameItem = nil
        Task { await store.rename(item, to: name) }
    }

    private func deleteSelectedFiles() {
        let items = deleteItems
        deleteItems = []
        Task {
            if await store.delete(items) { endSelection() }
        }
    }

    private var categoryPicker: some View {
        let categories = LibraryCategory.allCases
        return SegmentedPicker(
            label: tr("媒体类型"), identifier: "library.category", titles: categories.map(\.title),
            selection: Binding(
                get: { categories.firstIndex(of: category) ?? 0 },
                set: { index in
                    endSelection()
                    category = categories[index]
                }
            )
        )
        .frame(minHeight: 36)
    }

    /// The layout button and the sort menu stand beside the categories where the
    /// page is wide, or too low for a row of their own: on a phone held sideways
    /// the bars and four rows of controls left room for one video and a half.
    private var sortsBesideCategories: Bool {
        folderPath == nil && !dynamicTypeSize.isAccessibilitySize
            && (verticalSizeClass == .compact || horizontalSizeClass == .regular)
    }

    private var categoryBar: some View {
        HStack(spacing: 12) {
            categoryPicker
                // Three words need no more, however wide the page is.
                .frame(maxWidth: sortsBesideCategories ? 480 : .infinity)
                .frame(maxWidth: .infinity, alignment: .leading)
            if sortsBesideCategories {
                HStack {
                    // Its place stays free for the other categories. The control
                    // under the finger would change its width with it.
                    layoutToggle.leftOut(shownCategory != .videos)
                    sortMenu
                }
                .leftOut(!hasResults)
                // They take touches down to the end of the bar.
                .padding(.bottom, -Self.belowCategories)
            }
        }
        .padding(.leading, margins.leading)
        .padding(.trailing, sortsBesideCategories ? headerInsets.trailing : margins.trailing)
        .padding(.bottom, Self.belowCategories)
        .background(Theme.bg)
    }

    private static let belowCategories: CGFloat = 8

    /// Beside the categories, a control of 44 points stands in the 36 of the
    /// categories and the space below them. The space above belongs to the
    /// system's bar: a touch there opened the search.
    private var belowHeaderSymbols: CGFloat { sortsBesideCategories ? Self.belowCategories : 0 }

    /// Around the header, the same in the list and in the grid. The arrow at its
    /// end has a little space of its own beside it.
    private var headerInsets: EdgeInsets {
        EdgeInsets(top: 4, leading: margins.leading, bottom: 4, trailing: max(0, margins.trailing - 1.3))
    }

    /// The count and sort menu scroll away with the content instead of taking a fixed row.
    @ViewBuilder private var listHeader: some View {
        let count = Text(countText).font(AppTypography.caption).foregroundStyle(Theme.subtle)
        if dynamicTypeSize.isAccessibilitySize {
            // On one line the largest text broke "导入时间" in two.
            VStack(alignment: .leading, spacing: 4) {
                count
                HStack {
                    sortMenu
                    Spacer()
                    if shownCategory == .videos { layoutToggle }
                }
                .frame(minHeight: 44)
            }
        } else {
            HStack {
                count
                Spacer()
                if shownCategory == .videos { layoutToggle }
                sortMenu
            }
            // As high as the layout button, which only the videos have: the
            // count would otherwise jump when another category is chosen.
            .frame(minHeight: 44)
        }
    }

    /// The symbols of the header grow with its text, up to a size that still
    /// leaves the text most of the row.
    private var headerSymbolSize: CGFloat { min(scaledHeaderSymbolSize, 28) }

    private var layoutToggle: some View {
        Button { videoGrid.toggle() } label: {
            Image(systemName: videoGrid ? "list.bullet" : "square.grid.2x2")
                .font(.system(size: headerSymbolSize, weight: .medium))
                .foregroundStyle(Theme.subtle)
                .padding(.bottom, belowHeaderSymbols)
                .touchArea(minWidth: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(videoGrid ? "列表视图" : "网格视图")
        .accessibilityIdentifier("library.toggleLayout")
    }

    private var sortMenu: some View {
        Menu {
            Picker("排序方式", selection: Binding(get: { sort.rawValue }, set: { value in
                if value == MediaSort.lastPlayedAt.rawValue { directionRaw = SortDirection.descending.rawValue }
                sortRaw = value
            })) {
                ForEach(availableSorts, id: \.self) { value in
                    Text(value.title).tag(value.rawValue)
                }
            }
            .pickerStyle(.inline)
            Picker("顺序", selection: $directionRaw) {
                Text("升序").tag(SortDirection.ascending.rawValue)
                Text("降序").tag(SortDirection.descending.rawValue)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                DesignIcon(name: "IconSort", size: headerSymbolSize)
                HStack(spacing: 3) {
                    Text(verbatim: sort.title)
                        .font(AppTypography.caption)
                        // "Reproducidos recientemente" at a large text size.
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.7)
                        .multilineTextAlignment(.leading)
                    // D-DIN has no arrows. The one of the font that stood in
                    // for it had more or less space beside it, and in seven
                    // languages it ended 3 points past the page's margin.
                    Text(verbatim: direction == .ascending ? "↑" : "↓")
                        .font(.system(.caption))
                }
            }
            .foregroundStyle(Theme.muted)
            .padding(.bottom, belowHeaderSymbols)
            .touchArea()
        }
        .accessibilityLabel(tr("排序方式，%@，%@", sort.title, direction == .ascending ? tr("升序") : tr("降序")))
        .accessibilityIdentifier("library.sort")
    }

    private var searchPlaceholder: String {
        if folderPath != nil { return tr("搜索此文件夹及子文件夹") }
        switch category {
        case .videos: return tr("搜索视频名称")
        case .images: return tr("搜索图片名称")
        case .folders: return tr("搜索文件夹或文件")
        }
    }

    private var mediaList: some View {
        List {
            if !sortsBesideCategories {
                listHeader
                    .listRowBackground(Theme.bg)
                    .listRowSeparator(.hidden)
                    .listRowInsets(headerInsets)
            }
            ForEach(filteredFolders) { folder in folderRow(folder) }
            ForEach(filteredItems) { item in
                mediaRow(item)
                    .libraryListRow(isSelecting: isSelecting)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if !isSelecting {
                            Button(role: .destructive) { deleteItems = [item] } label: { Label("删除", systemImage: "trash") }
                            Button { moveItems = [item] } label: { Label("移动", systemImage: "folder") }.tint(Theme.raised)
                        }
                    }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        // The system's own minimum grows with the text, and the count stood
        // lower here than above the grid. Every other row is higher than this.
        .environment(\.defaultMinListRowHeight, 44)
        .refreshable { await store.refresh() }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("library.list")
    }

    private func folderRow(_ folder: MediaFolder) -> some View {
        let isSelected = selectedFolders.contains(folder.path)
        let parent = (folder.path as NSString).deletingLastPathComponent
        return HStack(spacing: 8) {
            // In selection mode a tap marks the folder instead of opening it.
            Button {
                if isSelecting {
                    guard selectionReady else { return }
                    toggleSelection(of: folder)
                } else { onNavigate(folder.path) }
            } label: {
                HStack(spacing: 12) {
                    if isSelecting {
                        SelectionMark(isSelected: isSelected)
                    }
                    DesignIcon(name: "IconFolder", size: 28)
                        .foregroundStyle(Theme.muted).frame(width: 56, height: 56)
                        // As round as the thumbnails in the same list.
                        .surfaceCard(cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 4) {
                        // The weight of the file names in the same list.
                        Text(folder.name)
                            .font(AppTypography.subheadline.weight(.medium)).foregroundStyle(Theme.text)
                            .nameLines(2)
                        Text(Self.summary(of: folder))
                            .font(AppTypography.caption).foregroundStyle(Theme.subtle)
                        // Only a search finds a folder that is not in this one.
                        if parent != (folderPath ?? "") {
                            Text(verbatim: locationText(parent))
                                .font(AppTypography.caption).foregroundStyle(Theme.subtle)
                                .nameLines(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if !isSelecting {
                        DesignIcon(name: "IconChevron", size: 14, growsWith: .subheadline).foregroundStyle(Theme.subtle)
                            .flipsForRightToLeftLayoutDirection(true)
                    }
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelecting && isSelected ? .isSelected : [])
            .accessibilityIdentifier("folder.\(folder.path)")
            if !isSelecting {
                Menu { folderMenuActions(folder) } label: {
                    DesignIcon(name: "IconMore", size: 22).foregroundStyle(Theme.subtle)
                        .frame(width: 44, height: 44)
                }
                .frame(width: 44, height: 44).fixedSize()
                .accessibilityLabel("\(folder.name) 的操作")
                .accessibilityIdentifier("folder.options.\(folder.path)")
            }
        }
        .modifier(LibraryRow(isSelecting: isSelecting, picture: 56))
        .disabled(isDeletingFolder)
        .contextMenu { if !isSelecting { folderMenuActions(folder) } }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) { if !isSelecting { folderActions(folder) } }
        .libraryListRow(isSelecting: isSelecting)
    }

    @ViewBuilder private func folderMenuActions(_ folder: MediaFolder) -> some View {
        Button { beginSelection(folderPaths: [folder.path]) } label: { Label("多选", systemImage: "checkmark.circle") }
        folderActions(folder)
    }

    private func folderActions(_ folder: MediaFolder) -> some View {
        Button(role: .destructive) { folderToDelete = folder } label: {
            Label("删除文件夹", systemImage: "trash")
        }
        .disabled(isDeletingFolder)
        .accessibilityIdentifier("folder.delete.\(folder.path)")
    }

    private func deleteSelectedFolder() {
        guard let folder = folderToDelete, !isDeletingFolder else { return }
        folderToDelete = nil
        isDeletingFolder = true
        Task {
            let deleted = await store.deleteFolder(folder)
            if deleted { listing.remove([folder.path]) }
            isDeletingFolder = false
            if deleted { onFolderDeleted(folder.path) }
        }
    }

    private func requestBulkAction(move: Bool) {
        guard selectionReady else { return }
        pendingMove = move
        if hiddenCount > 0 { choosingScope = true }
        else { performBulkAction(includeHidden: false) }
    }

    private func performBulkAction(includeHidden: Bool) {
        guard selectionReady else { return }
        let scope = includeHidden ? marked : marked.restricted(to: visibleScope)
        let markedFolders = listing.descendants.filter { scope.folders.contains($0.path) }
        // A folder inside another marked one goes with it and is not counted twice.
        let chosenFolders = markedFolders.filter { folder in
            !markedFolders.contains { folder.path.hasPrefix($0.path + "/") }
        }
        let chosenItems = selectedItems.filter { scope.files.contains($0.id) }
        guard !chosenFolders.isEmpty || !chosenItems.isEmpty else { return }
        if pendingMove {
            guard chosenFolders.isEmpty else { return }
            moveItems = chosenItems
            return
        }
        guard !chosenFolders.isEmpty else {
            deleteItems = chosenItems
            return
        }
        // Neither are the files in it.
        let files = chosenItems.filter { item in
            !chosenFolders.contains { item.folderPath == $0.path || item.folderPath.hasPrefix($0.path + "/") }
        }
        selectionDeletion = SelectionDeletion(folders: chosenFolders, files: files)
    }

    private func deleteSelection(_ pending: SelectionDeletion) {
        selectionDeletion = nil
        guard !isDeletingFolder else { return }
        isDeletingFolder = true
        Task {
            let paths = pending.folders.map(\.path)
            let deleted = await store.deleteSelection(folders: pending.folders, files: pending.files)
            if deleted {
                listing.remove(paths)
                endSelection()
            }
            isDeletingFolder = false
            if deleted { paths.forEach(onFolderDeleted) } else { dropVanishedFiles() }
        }
    }

    private func beginSelection(files: [MediaItem] = [], folderPaths: Set<String> = []) {
        selectedFiles = Dictionary(uniqueKeysWithValues: files.map { ($0.id, $0) })
        selectedFolders = folderPaths
        isSelecting = true
        onSelecting(true)
    }

    private func endSelection() {
        selectedFiles.removeAll()
        selectedFolders.removeAll()
        isSelecting = false
        onSelecting(false)
    }

    private func toggleSelection(of folder: MediaFolder) {
        if selectedFolders.contains(folder.path) { selectedFolders.remove(folder.path) } else { selectedFolders.insert(folder.path) }
    }

    /// Bulk selection affects this result only. Other searches keep their marks.
    private func toggleSelectAll() {
        guard canSelect else { return }
        let updated = marked.togglingAll(in: visibleScope)
        var next = selectedFiles.filter { updated.files.contains($0.key) }
        for item in filteredItems where updated.files.contains(item.id) && next[item.id] == nil {
            next[item.id] = item
        }
        selectedFiles = next
        selectedFolders = updated.folders
    }

    /// The marked folders and files, wherever they are. A tap unmarks one.
    /// Rows show the name first and the folder it is in below, like the library.
    private var selectionReview: some View {
        NavigationStack {
            List {
                if selectionCount > 0 {
                    ListValueRow("文件大小") {
                        Text(MediaFormatting.bytes(marked.mediaBytes(in: store.items)))
                            .foregroundStyle(Theme.muted)
                    }
                    .surfaceRow()
                }
                Section {
                    ForEach(selectedFolderList) { folder in
                        reviewRow(name: folder.name, location: (folder.path as NSString).deletingLastPathComponent,
                                  systemImage: "folder", label: folder.path) {
                            selectedFolders.remove(folder.path)
                        }
                    }
                    ForEach(selectedItems) { item in
                        reviewRow(name: item.filename, location: item.folderPath,
                                  systemImage: item.kind == .video ? "film" : "photo", label: item.relativePath) {
                            selectedFiles.removeValue(forKey: item.id)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .appBar(tr("已选 %lld 项", selectionCount))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { reviewingSelection = false }
                        .accessibilityIdentifier("selection.reviewDone")
                }
            }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func reviewRow(name: String, location: String, systemImage: String, label: String,
                           unmark: @escaping () -> Void) -> some View {
        Button(action: unmark) {
            HStack(spacing: 12) {
                ListNameIcon(systemImage: systemImage)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: dynamicTypeSize.isAccessibilitySize ? MediaFormatting.breakable(name) : name)
                        .font(AppTypography.subheadline)
                        .foregroundStyle(Theme.text)
                        .nameLines(2)
                    Text(verbatim: locationText(location))
                        .font(AppTypography.caption)
                        .foregroundStyle(Theme.subtle)
                        .nameLines(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isSelected)
        .surfaceRow()
    }

    private func mediaRow(_ item: MediaItem) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button { open(item) } label: {
                HStack(alignment: .center, spacing: 12) {
                    if isSelecting {
                        SelectionMark(isSelected: selectedFiles[item.id] != nil)
                    }
                    MediaThumbnail(item: item, url: store.url(for: item))
                        .frame(width: 96, height: 64)
                        .clipped()
                        .fixedSize()
                    MediaRowDetails(item: item, showsFolder: item.folderPath != (folderPath ?? ""))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : 64, alignment: .center)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : 64)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(rowAccessibilityLabel(for: item))
            .accessibilityAddTraits(isSelecting && selectedFiles[item.id] != nil ? .isSelected : [])
            .accessibilityIdentifier("media.\(item.filename)")
            if !isSelecting {
                Menu { fileActions(item) } label: {
                    DesignIcon(name: "IconMore", size: 22).foregroundStyle(Theme.subtle).frame(width: 44, height: 44)
                }
                .frame(width: 44, height: 44)
                .fixedSize()
                .accessibilityLabel("\(item.filename) 的操作")
                .accessibilityIdentifier("file.options.\(item.relativePath)")
            }
        }
        .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : 64)
        .modifier(LibraryRow(isSelecting: isSelecting, picture: 96))
        .contextMenu { if !isSelecting { fileActions(item) } }
    }

    private func rowAccessibilityLabel(for item: MediaItem) -> String {
        // VoiceOver would read an unknown length's "-:--" aloud; leave it out.
        var parts = [item.filename]
        if item.kind == .image {
            parts.append(tr("图片"))
        } else if let duration = item.duration {
            parts.append(MediaFormatting.spokenTime(duration))
        }
        parts.append(item.displaySize)
        if let position = item.playbackPosition, item.kind == .video {
            parts.append(tr("上次看到 %@", MediaFormatting.spokenTime(position)))
        }
        return parts.joined(separator: tr("，"))
    }

    @ViewBuilder private func fileActions(_ item: MediaItem) -> some View {
        Button { renameValue = item.filename; renameItem = item } label: { Label("重命名", systemImage: "pencil") }
        Button { moveItems = [item] } label: { Label("移动到文件夹", systemImage: "folder") }
            .accessibilityIdentifier("file.move.\(item.relativePath)")
        ShareLink(item: store.url(for: item)) { Label("分享文件", systemImage: "square.and.arrow.up") }
        Button { beginSelection(files: [item]) } label: { Label("多选", systemImage: "checkmark.circle") }
        Button(role: .destructive) { deleteItems = [item] } label: { Label("删除", systemImage: "trash") }
            .accessibilityIdentifier("file.delete.\(item.relativePath)")
    }

    private var mediaGrid: some View {
        let videos = shownCategory == .videos
        // Six and more in a row, each as small as on a phone, on an iPad.
        let isLarge = horizontalSizeClass == .regular && verticalSizeClass == .regular
        let least: CGFloat = videos ? (isLarge ? 200 : 150) : (isLarge ? 150 : 104)
        let columns = [GridItem(.adaptive(minimum: least), spacing: videos ? 12 : 2)]
        return ScrollView {
            if !sortsBesideCategories {
                listHeader
                    .padding(headerInsets)
            }
            LazyVGrid(columns: columns, spacing: videos ? 16 : 2) {
                ForEach(filteredItems) { item in
                    Button { open(item) } label: { gridTile(item) }
                        .buttonStyle(.plain)
                        .contextMenu { if !isSelecting { fileActions(item) } }
                        .accessibilityAddTraits(isSelecting && selectedFiles[item.id] != nil ? .isSelected : [])
                        .accessibilityLabel(rowAccessibilityLabel(for: item))
                        .accessibilityIdentifier("media.\(item.filename)")
                }
            }
            // In line with the count above, as the rows of the list are. Photos
            // go from edge to edge, but not on a phone held sideways: there the
            // edge is that of the safe area, which nobody sees.
            .padding(videos || verticalSizeClass == .compact ? margins : EdgeInsets())
            // As far from the categories as from each other.
            .padding(.top, videos && sortsBesideCategories ? 4 : 0)
            .padding(.bottom)
        }
        .accessibilityIdentifier(videos ? "library.videoGrid" : "library.photoGrid")
        .refreshable { await store.refresh() }
        .scrollDismissesKeyboard(.interactively)
    }

    private func gridTile(_ item: MediaItem) -> some View {
        let video = item.kind == .video
        let selected = selectedFiles[item.id] != nil
        return VStack(alignment: .leading, spacing: 6) {
            Color.clear
                .aspectRatio(video ? 1.6 : 1, contentMode: .fit)
                .overlay {
                    // Photos tile edge to edge like the Photos app; rounded
                    // corners against the screen edge looked unfinished.
                    MediaThumbnail(item: item, url: store.url(for: item), showsDuration: video,
                                   maxDimension: MediaThumbnailLoader.gridDimension, cornerRadius: video ? 10 : 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: video ? 10 : 0, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if isSelecting {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(selected ? Theme.onAccent : .white, Theme.accent)
                            .font(.system(size: 23, weight: .semibold))
                            .background(selected ? Theme.accent : .black.opacity(0.6), in: Circle())
                            .padding(6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if video {
                Text(item.displayTitle)
                    .font(AppTypography.caption.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .nameLines(1)
            }
        }
        .contentShape(Rectangle())
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            if let answer {
                nothingFound(answer)
            } else {
                AfterAWait {
                    ProgressView(folderPath == nil ? "正在读取媒体库…" : "正在读取文件夹…").tint(Theme.accent)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity).padding(24)
    }

    @ViewBuilder private func nothingFound(_ answer: LibraryAnswer) -> some View {
        if !answer.request.search.isEmpty {
            // The same icon size and colour as the empty pages below, and
            // centred lines when a long name or a translation wraps.
            Image(systemName: "magnifyingglass").font(.system(size: 40)).foregroundStyle(Theme.subtle)
                .accessibilityHidden(true)
            Text("没有找到“\(answer.request.search)”").font(AppTypography.headline).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center).lineLimit(3)
            // Only the library's first page has media types to switch between.
            Text(folderPath == nil ? "试试其他名称，或切换媒体类型。" : "试试其他名称。")
                .font(AppTypography.subheadline).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Button("清除搜索") { query = "" }.buttonStyle(SecondaryButtonStyle())
        } else if folderPath == nil && answer.libraryIsEmpty && listing.children.isEmpty {
            // The first screen a new user sees: the mark, then one way in.
            PrismBrandMark(height: 96)
                .padding(.bottom, 4)
            VStack(spacing: 6) {
                // Both wrap in the longer languages and in larger text.
                Text("导入视频或图片").font(AppTypography.headline).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text("文件只在本机播放，Prism 不会上传。")
                    .font(AppTypography.subheadline).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            Button { showPhotoPicker = true } label: {
                Label("从相册导入", systemImage: "photo.on.rectangle")
                    .padding(.horizontal, 12)
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("library.emptyPhotos")
            ButtonPair(spacing: 20) { singleLine in
                Button { showImporter = true } label: { Text("从文件导入").singleLineTitle(singleLine) }
                    .accessibilityIdentifier("library.emptyFiles")
                Button(action: onTransfer) { Text("从电脑传入").singleLineTitle(singleLine) }
                    .accessibilityIdentifier("library.emptyComputer")
            }
            .font(AppTypography.subheadline)
        } else {
            Image(systemName: shownCategory == .folders ? "folder" : shownCategory == .images ? "photo.on.rectangle" : "film.stack")
                .font(.system(size: 40)).foregroundStyle(Theme.subtle)
                .accessibilityHidden(true)
            Text(folderPath != nil ? "文件夹是空的" : shownCategory == .images ? "还没有图片" : shownCategory == .folders ? "整理你的本地媒体" : "把喜欢的片段带过来")
                .font(AppTypography.headline).foregroundStyle(Theme.text).multilineTextAlignment(.center)
            Text("使用右上角“+”导入文件，或前往“传文件”从电脑传入。")
                .font(AppTypography.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
    }

    @ToolbarContentBuilder private var navigationToolbar: some ToolbarContent {
        // Not one item for "选择" and "完成": before iOS 26 the item kept its
        // distance from the two that had left, 8 points short of the page's edge.
        if isSelecting {
            ToolbarItem(placement: .topBarTrailing) { selectButton }
        } else {
            ToolbarItem(placement: .topBarTrailing) { selectButton }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let folderPath {
                        Button(role: .destructive) { folderToDelete = MediaFolder(path: folderPath) } label: {
                            Label("删除当前文件夹", systemImage: "trash")
                        }
                        .disabled(isDeletingFolder)
                        .accessibilityIdentifier("folder.deleteCurrent")
                    } else {
                        Button { showsLanguage = true } label: { Label("语言", systemImage: "globe") }
                            .accessibilityIdentifier("library.language")
                        Button { showsAbout = true } label: { Label("关于与开源许可", systemImage: "info.circle") }
                            .accessibilityIdentifier("library.about")
                    }
                } label: { Image(systemName: folderPath == nil ? "gearshape" : "ellipsis.circle") }
                // White like "选择": the accent in the bar is kept for "+".
                .foregroundStyle(Theme.text)
                .accessibilityLabel(folderPath == nil ? "设置" : "更多")
                .accessibilityIdentifier("library.settings")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showPhotoPicker = true } label: { Label("从相册导入", systemImage: "photo.on.rectangle") }
                        .accessibilityIdentifier("library.importPhotos")
                    Button { showImporter = true } label: { Label("从文件导入", systemImage: "doc.badge.plus") }
                    Button { newFolderName = ""; showCreateFolder = true } label: { Label("新建文件夹", systemImage: "folder.badge.plus") }
                        .accessibilityIdentifier("folder.new")
                    Button(action: onTransfer) { Label("从电脑传入", systemImage: "desktopcomputer") }
                } label: { DesignIcon(name: "IconPlus", size: 22) }
                // The one accent in the bar. No circle is filled behind it: a
                // bar leaves out the fill of a prominent button, on iOS 26 as
                // on iPadOS 18, and a dark glyph meant for that fill could not
                // be made out on the dark bar.
                .foregroundStyle(Theme.accent)
                .accessibilityLabel("导入和新建").accessibilityIdentifier("library.import")
            }
        }
    }

    private var selectButton: some View {
        Button {
            if isSelecting { endSelection() } else { beginSelection() }
        } label: {
            Text(isSelecting ? "完成" : "选择").font(AppTypography.subheadline)
        }
        // A bar does not dim a title that has a colour of its own. Grey only on
        // an empty page: every refresh makes the button wait for a moment.
        .foregroundStyle(isSelecting ? Theme.accent : hasResults || answer == nil ? Theme.text : Theme.subtle)
        // A page holding only folders can be selected from as well.
        .disabled(!isSelecting && !canSelect)
        .accessibilityLabel(isSelecting ? "完成选择" : effectiveCategory == .folders ? "选择文件夹或文件" : "选择文件")
        .accessibilityIdentifier("library.select")
    }

    @ViewBuilder private var bottomStatus: some View {
        if isDeletingFolder {
            // Nearly every folder is gone in an instant, and the list shows that.
            AfterAWait { progressLine(tr("正在删除文件夹…")) } meanwhile: {
                if isSelecting { selectionBar.disabled(true) }
            }
        } else if isSelecting {
            // Shown before the import status: these buttons are what the
            // person is working with, and an import can take a while.
            selectionBar
        } else if store.isImporting {
            progressLine(store.importProgress)
        }
    }

    private func progressLine(_ text: String) -> some View {
        HStack(spacing: 10) { ProgressView().tint(Theme.accent); Text(text).font(AppTypography.caption); Spacer() }
            .padding(margins).padding(.vertical).libraryStatusBar()
    }

    private var selectionBar: some View {
        let outside = hiddenCount
        // One row for everything broke "5 éléments sélectionnés" and
        // "Tout sélectionner" into pieces on every phone, and the words of
        // other languages in larger text or on a narrow page.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                // Both with the room for what a few more taps make of them,
                // so that the buttons stay where they are meanwhile.
                ZStack(alignment: .leading) {
                    selectionCountLine(filteredItems.count + filteredFolders.count + outside).hidden()
                    selectionSummary(outside: outside)
                }
                Spacer()
                ZStack(alignment: .trailing) {
                    selectAllTitle(true).hidden()
                    selectAllTitle(false).hidden()
                    selectAllButton(.trailing)
                }
                selectionActions
            }
            VStack(alignment: .leading, spacing: 0) {
                selectionSummary(outside: outside)
                HStack(spacing: 8) {
                    selectAllButton(.leading)
                    Spacer()
                    selectionActions
                }
            }
            .padding(.vertical, 2)
        }
        .padding(margins)
        // The symbols of a toolbar in their 44-point places, like the player's.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .libraryStatusBar()
        .confirmationDialog(tr("%lld 项不在当前结果中", outside), isPresented: $choosingScope, titleVisibility: .visible) {
            if selectionCount > outside {
                Button("仅当前结果") { performBulkAction(includeHidden: false) }
                    .accessibilityIdentifier("selection.visibleOnly")
            }
            Button(tr("全部已选（%lld 项）", selectionCount)) { performBulkAction(includeHidden: true) }
                .accessibilityIdentifier("selection.includeHidden")
            Button("取消", role: .cancel) {}
        }
    }

    /// How much is selected. Opens the list of it.
    private func selectionSummary(outside: Int) -> some View {
        Button { reviewingSelection = true } label: {
            VStack(alignment: .leading, spacing: 2) {
                selectionCountLine(selectionCount)
                if outside > 0 {
                    Text(tr("%lld 项不在当前结果中", outside))
                        .font(AppTypography.caption).foregroundStyle(Theme.muted)
                } else if !selectedFiles.isEmpty && selectedFolders.isEmpty {
                    Text(MediaFormatting.bytes(selectedFiles.values.reduce(0) { $0 + $1.byteCount }))
                        .font(AppTypography.caption).foregroundStyle(Theme.muted)
                }
            }
            // Two lines of larger text fill the bar and stood against its edge.
            .padding(.vertical, 5)
            .touchArea()
        }
        .accessibilityLabel(tr("已选 %lld 项", selectionCount))
        .accessibilityValue(outside > 0 ? tr("%lld 项不在当前结果中", outside) : "")
        .accessibilityHint("查看已选")
        .accessibilityIdentifier("selection.review")
        .disabled(selectionCount == 0)
    }

    private func selectionCountLine(_ count: Int) -> some View {
        HStack(spacing: 4) {
            Text("已选 \(count) 项").font(AppTypography.subheadline)
            if count > 0 { Image(systemName: "chevron.up").font(.caption2) }
        }
    }

    /// "全选" is 30 points wide. The room beside it takes touches as well, on
    /// the side where the word may not move away from what it lines up with.
    private func selectAllButton(_ alignment: Alignment) -> some View {
        Button(action: toggleSelectAll) {
            selectAllTitle(allVisibleSelected).frame(minWidth: 44, alignment: alignment).touchArea()
        }
        .disabled(!canSelect)
        .accessibilityIdentifier("selection.all")
    }

    private func selectAllTitle(_ allSelected: Bool) -> some View {
        Text(allSelected ? "取消全选" : "全选").font(AppTypography.subheadline)
    }

    /// What can be done with the selection.
    @ViewBuilder private var selectionActions: some View {
        // Only files can be moved; the button waits until no folder is selected.
        Button { requestBulkAction(move: true) } label: {
            Image(systemName: "folder").frame(width: 44).touchArea()
        }
            .disabled(!selectionReady || selectedFiles.isEmpty || !selectedFolders.isEmpty)
            .accessibilityLabel(selectedFolders.isEmpty ? "移动所选文件" : "移动所选文件，文件夹不能移动")
            .accessibilityIdentifier("selection.move")
        let canDelete = selectionReady && selectionCount > 0
        Button(role: .destructive, action: { requestBulkAction(move: false) }) {
            // The palette's coral, as in the delete confirmations, not
            // the system's bright red.
            Image(systemName: "trash")
                .foregroundStyle(Theme.danger)
                .opacity(canDelete ? 1 : 0.35)
                .frame(width: 44).touchArea()
        }
        .disabled(!canDelete)
        .accessibilityLabel("删除所选项目")
        .accessibilityIdentifier("selection.delete")
    }

    private func open(_ item: MediaItem) {
        // Leave the search field so the keyboard does not return over the player.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        if isSelecting {
            guard selectionReady else { return }
            if selectedFiles.removeValue(forKey: item.id) == nil { selectedFiles[item.id] = item }
        } else if item.kind == .video {
            onPlay(item, filteredItems.filter { $0.kind == .video })
        }
        else { selectedPhoto = PhotoPlace(item.id) }
    }

    private func updateResults() async {
        guard let request = dueRequest else { return }
        if !request.search.isEmpty {
            do { try await Task.sleep(for: .milliseconds(120)) }
            catch { return }
        }
        let snapshot = store.items
        let (result, ids) = await Task.detached(priority: .userInitiated) {
            var filtered = MediaQuery(kind: request.category.kind, search: request.search, folderPath: request.folder, sort: request.sort, direction: request.direction).apply(to: snapshot)
            if request.category == .folders && request.search.isEmpty {
                filtered = filtered.filter { $0.folderPath == (request.folder ?? "") }
            }
            return (filtered, Set(filtered.map(\.id)))
        }.value
        guard !Task.isCancelled, self.request == request else { return }
        answer = LibraryAnswer(request: request, files: result, ids: ids, libraryIsEmpty: snapshot.isEmpty)
    }
}

/// Where a file or folder is, for the line under its name.
private func locationText(_ folderPath: String) -> String {
    folderPath.isEmpty ? tr("本地媒体库") : folderPath.replacingOccurrences(of: "/", with: " / ")
}

/// Each category has a list or grid of its own, which begins at its top.
private enum ListKind: Hashable { case rows(LibraryCategory), grid(LibraryCategory), empty }

/// Keeps the search field above a list that rests at its top.
///
/// On iOS 27 the system left it out there until the list was pulled down: on
/// 27.0 on an iPad after a change of tabs, on 27.3 after the launch as well.
/// While the list moves the field comes and goes with it, as it does on the
/// earlier systems.
///
/// There it was missing only above a grid that took the place of a list which
/// had been scrolled. It is brought back, and then left to the system again.
private struct SearchFieldAboveList: ViewModifier {
    nonisolated static var isNeeded: Bool {
        if #available(iOS 27.0, *) { return true }
        return false
    }

    let list: ListKind
    @Binding var isPinned: Bool
    @Environment(\.isSearching) private var isSearching
    /// How far down the bars reach with the field in them. Once it has made
    /// room, a list scrolled no further than that also stands right below them.
    @State private var barsWithField: CGFloat = 0

    func body(content: Content) -> some View {
        if #available(iOS 27.0, *) {
            content.onScrollPhaseChange { _, phase, context in
                guard !isSearching else { return }
                let geometry = context.geometry
                if phase == .interacting, isPinned {
                    barsWithField = geometry.contentInsets.top
                    isPinned = false
                } else if phase == .idle {
                    isPinned = geometry.contentOffset.y <= 1 - barsWithField
                }
            }
            .onChange(of: list) { _, _ in trial(staysPinned: true) }
        } else {
            content.onChange(of: list) { before, _ in
                // Nothing scrolled it away from an empty page. And a folder,
                // which opens as one, begins without the field.
                guard before != .empty, !isSearching else { return }
                trial(staysPinned: false)
            }
        }
    }

    /// EXPERIMENT, not for release.
    private func trial(staysPinned: Bool) {
        let variant = FieldTrial.variant
        guard variant != 5 else { return }
        if variant == 2 { isPinned = false } else { isPinned = true }
        Task {
            if variant == 2 {
                try? await Task.sleep(for: .milliseconds(60))
                isPinned = true
            }
            guard !staysPinned else { return }
            try? await Task.sleep(for: .milliseconds(100))
            isPinned = false
        }
    }
}

/// EXPERIMENT, not for release: ways to bring the search field back above a list
/// that has taken the place of another one, chosen by a launch argument.
private enum FieldTrial {
    static let variant = UserDefaults.standard.integer(forKey: "search.variant")
}

private struct FieldTrialProbe: UIViewControllerRepresentable {
    let list: ListKind
    func makeUIViewController(context: Context) -> Probe { Probe() }
    func updateUIViewController(_ probe: Probe, context: Context) {
        let before = probe.list
        probe.list = list
        guard let before, before != list, before != .empty else { return }
        DispatchQueue.main.async { probe.act() }
    }

    final class Probe: UIViewController {
        var list: ListKind?
        private lazy var state = StateView(probe: self)

        override func viewDidLoad() {
            super.viewDidLoad()
            state.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
            state.isAccessibilityElement = true
            state.accessibilityTraits = .staticText
            state.accessibilityIdentifier = "trial.state"
            view.addSubview(state)
        }

        private var page: UIViewController? {
            var page = parent
            while let candidate = page, candidate.navigationItem.searchController == nil { page = candidate.parent }
            return page
        }

        private var scroll: UIScrollView? {
            guard let page else { return nil }
            if let found = page.contentScrollView(for: .top) { return found }
            var waiting: [UIView] = [page.view]
            while !waiting.isEmpty {
                let next = waiting.removeFirst()
                if let found = next as? UIScrollView, found.frame.height > 200 { return found }
                waiting += next.subviews
            }
            return nil
        }

        var summary: String {
            guard let page, let bar = page.navigationController?.navigationBar else { return "no page" }
            let field = page.navigationItem.searchController?.searchBar.frame ?? .zero
            return "hides=\(page.navigationItem.hidesSearchBarWhenScrolling) bar=\(Int(bar.frame.height)) "
                + "field=\(Int(field.minY))+\(Int(field.height)) "
                + "offset=\(Int(scroll?.contentOffset.y ?? 9999)) inset=\(Int(scroll?.adjustedContentInset.top ?? 9999)) "
                + "own=\(page.contentScrollView(for: .top) != nil)"
        }

        func act() {
            guard let page, let navigation = page.navigationController else { return }
            let item = page.navigationItem
            switch FieldTrial.variant {
            case 1: navigation.navigationBar.sizeToFit()
            case 3:
                navigation.view.setNeedsLayout()
                navigation.view.layoutIfNeeded()
            case 4, 5:
                if let scroll { scroll.contentOffset.y = -(scroll.adjustedContentInset.top + 60) }
            case 7:
                let controller = item.searchController
                item.searchController = nil
                item.searchController = controller
            case 8:
                navigation.setNavigationBarHidden(true, animated: false)
                navigation.setNavigationBarHidden(false, animated: false)
            default: break
            }
        }

        final class StateView: UIView {
            private weak var probe: Probe?
            init(probe: Probe) {
                self.probe = probe
                super.init(frame: .zero)
            }
            required init?(coder: NSCoder) { nil }
            override var accessibilityLabel: String? {
                get { MainActor.assumeIsolated { probe?.summary } }
                set {}
            }
        }
    }
}

/// Puts the magnifier of the page's search field back.
///
/// In an interface that was turned by a change of language, UIKit makes it the
/// view at the end of the field. From iOS 26 it never shows the view there; before,
/// the magnifier stands at the wrong end. The next launch is in the new language,
/// and has it at the start.
private struct SearchFieldSymbol: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Finder { Finder() }
    func updateUIViewController(_ finder: Finder, context: Context) {}

    final class Finder: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !putBack() else { return }
            // Before iOS 26 UIKit moves it a moment after the page has appeared.
            Task {
                for _ in 0..<30 {
                    try? await Task.sleep(for: .milliseconds(100))
                    if putBack() { return }
                }
            }
        }

        private func putBack() -> Bool {
            var page = parent
            while let candidate = page, candidate.navigationItem.searchController == nil { page = candidate.parent }
            guard let field = page?.navigationItem.searchController?.searchBar.searchTextField,
                  field.leftView == nil, let symbol = field.rightView else { return false }
            field.rightView = nil
            field.leftView = symbol
            field.leftViewMode = .always
            return true
        }
    }
}

/// The circle before each row while selecting.
private struct SelectionMark: View {
    static let width: CGFloat = 20
    let isSelected: Bool

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(Theme.accent)
            // Any larger, it runs into the thumbnail beside it.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(width: Self.width, height: 44)
    }
}

/// The space above and below a folder or a file in the list, and the line under
/// it.
///
/// The line is drawn here. The list placed its own when it made a row, and they
/// stayed where the text starts without the check marks when a selection began.
private struct LibraryRow: ViewModifier {
    let isSelecting: Bool
    /// The width of the thumbnail or folder icon, which stands 12 points before
    /// the text.
    let picture: CGFloat
    @Environment(\.pageMargins) private var margins

    func body(content: Content) -> some View {
        content
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) {
                // From the start of the text to the page's margin, where the
                // category control and the line with the count end too.
                Rectangle().fill(Theme.hairline).frame(height: 1)
                    .padding(.leading, (isSelecting ? SelectionMark.width + 12 : 0) + picture + 12)
                    .padding(.trailing, margins.trailing - Self.trailingInset(isSelecting: isSelecting, margin: margins.trailing))
                    .allowsHitTesting(false)
            }
    }

    /// The "more" button brings space of its own beside its three dots. While
    /// selecting there is no button, and the row ends as far from the edge as
    /// it starts.
    static func trailingInset(isSelecting: Bool, margin: CGFloat) -> CGFloat { isSelecting ? margin : max(0, margin - 8) }
}

/// What the list should know about a row with a `LibraryRow` in it.
private struct LibraryListRow: ViewModifier {
    let isSelecting: Bool
    @Environment(\.pageMargins) private var margins

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(
                top: 0, leading: margins.leading, bottom: 0,
                trailing: LibraryRow.trailingInset(isSelecting: isSelecting, margin: margins.trailing)))
            .listRowSeparator(.hidden)
            .listRowBackground(Theme.bg)
    }
}

private extension View {
    func libraryListRow(isSelecting: Bool) -> some View { modifier(LibraryListRow(isSelecting: isSelecting)) }
}

private struct MediaRowDetails: View {
    let item: MediaItem
    /// The folder line appears only for a file outside the folder on screen,
    /// such as a file of a subfolder in "所有视频" or in search results. Every
    /// row used to repeat "本地媒体库".
    var showsFolder = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                // The row is as high as its text here. The list rounds that
                // height, and for a fraction of a point ViewThatFits left out
                // the details of a file whose name took two lines on iOS 18.
                if showsFolder { complete } else { compact }
            } else if showsFolder {
                ViewThatFits(in: .vertical) {
                    // Keep the folder context when the title fits in the available
                    // slot. A wrapping title or large text uses the compact variant.
                    complete
                    compact
                    titleOnly
                }
            } else {
                ViewThatFits(in: .vertical) {
                    compact
                    titleOnly
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The row's 64 points hold two lines of filename, the details and
        // the folder only at the font's own spacing.
        .lineSpacing(0)
    }

    private var complete: some View {
        VStack(alignment: .leading, spacing: 3) {
            filename
            metadata
            folder
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var compact: some View {
        VStack(alignment: .leading, spacing: 3) {
            filename
            metadata
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The whole filename remains available in the row's accessibility label
    /// and file actions when even the compact layout will not fit.
    private var titleOnly: some View {
        filename
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var folder: some View {
        Text(verbatim: locationText(item.folderPath))
            .font(AppTypography.caption)
            .foregroundStyle(Theme.subtle)
            .nameLines(1)
            .minimumScaleFactor(0.75)
    }

    /// At the accessibility sizes the row is as high as its text, so the text
    /// may take the lines it needs beside the thumbnail.
    private var filename: some View {
        Text(verbatim: dynamicTypeSize.isAccessibilitySize ? MediaFormatting.breakable(item.filename) : item.filename)
            .font(AppTypography.subheadline.weight(.medium))
            .foregroundStyle(Theme.text)
            .nameLines(2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metadata: some View {
        Text(item.displayMetadata)
            .font(AppTypography.caption2)
            .foregroundStyle(Theme.subtle)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .minimumScaleFactor(0.7)
            .allowsTightening(true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MoveDestinationSheet: View {
    @ObservedObject var store: LibraryStore
    let onMove: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    /// None while they are being read.
    @State private var folders: [MediaFolder]?
    @State private var readingTakesLong = false

    var body: some View {
        NavigationStack {
            List {
                Button { onMove(nil) } label: {
                    destination(icon: "tray") { Text("本地媒体库") }
                }
                .surfaceRow()
                ForEach(folders ?? []) { folder in
                    Button { onMove(folder.path) } label: {
                        destination(icon: "folder") {
                            Text(verbatim: folder.path.replacingOccurrences(of: "/", with: " / "))
                        }
                    }
                    .accessibilityIdentifier("move.destination.\(folder.path)")
                    .surfaceRow()
                }
                if folders == nil && readingTakesLong { ProgressView("正在读取文件夹…").surfaceRow() }
            }
            .scrollContentBackground(.hidden).background(Theme.bg)
            .appBar(tr("移动到文件夹"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.foregroundStyle(Theme.text)
                        .accessibilityIdentifier("move.cancel")
                }
            }
            .task { folders = await store.allFolders() }
            .task {
                try? await Task.sleep(for: .noticeableWait)
                readingTakesLong = true
            }
        }
        .appTextStyle()
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }

    /// Destinations read as places, not as accent-coloured actions: white
    /// names and neutral icons, like the folder rows of the library.
    private func destination<Title: View>(icon: String, @ViewBuilder title: () -> Title) -> some View {
        // Not a Label: up to iOS 18 its second line began under the icon.
        HStack(spacing: 12) {
            ListNameIcon(systemImage: icon)
            title()
                .font(AppTypography.subheadline)
                .foregroundStyle(Theme.text)
                // The way to a folder within folders.
                .nameLines(2, atLargeText: 4)
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
        .contentShape(Rectangle())
    }
}

private extension View {
    /// The bar at the bottom while selecting, importing or deleting: a surface
    /// with a hairline along its top edge, so it reads as a toolbar rather than
    /// as the last row of the list.
    func libraryStatusBar() -> some View {
        background(Theme.surface)
            .overlay(alignment: .top) {
                // From side to side, as the surface, on a phone held sideways too.
                Rectangle().fill(Theme.hairline).frame(height: 0.5).ignoresSafeArea(edges: .horizontal)
            }
    }

    /// Takes a control away and keeps its place free.
    func leftOut(_ isLeftOut: Bool) -> some View {
        opacity(isLeftOut ? 0 : 1).disabled(isLeftOut).allowsHitTesting(!isLeftOut).accessibilityHidden(isLeftOut)
    }
}

private extension MediaSort {
    var title: String {
        switch self {
        case .name: return tr("名称")
        case .importedAt: return tr("导入时间")
        case .duration: return tr("时长")
        case .lastPlayedAt: return tr("最近播放")
        case .fileSize: return tr("文件大小")
        }
    }
}

#if DEBUG
private struct MediaRowLayoutPreview: View {
    private let samples: [MediaItem] = [
        MediaItem(relativePath: "旅行/手机竖拍_一个很长很长需要换行但不应该撑高单元格的视频名称_01.mp4", kind: .video, byteCount: 24_600_000, duration: 18.8, pixelWidth: 1080, pixelHeight: 1920),
        MediaItem(relativePath: "横屏片段.mov", kind: .video, byteCount: 86_200_000, duration: 32.4, pixelWidth: 3840, pixelHeight: 2160, playbackPosition: 12),
        MediaItem(relativePath: "图片/超长文件名的竖向照片_原始尺寸不应影响网格或行高.heic", kind: .image, byteCount: 3_600_000, pixelWidth: 1200, pixelHeight: 4000)
    ]

    var body: some View {
        List {
            ForEach(Array(samples.enumerated()), id: \.element.id) { index, item in
                HStack(alignment: .center, spacing: 12) {
                    MediaThumbnailArtwork(item: item, image: image(portrait: index != 1))
                        .frame(width: 96, height: 64)
                        .clipped()
                    MediaRowDetails(item: item)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 64)
                    DesignIcon(name: "IconMore")
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 44)
                        .fixedSize()
                }
                .frame(height: 64)
                .modifier(LibraryRow(isSelecting: false, picture: 96))
                .libraryListRow(isSelecting: false)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
    }

    private func image(portrait: Bool) -> UIImage {
        let size = portrait ? CGSize(width: 90, height: 320) : CGSize(width: 320, height: 90)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.darkGray.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.lightGray.setFill()
            context.fill(CGRect(x: size.width * 0.25, y: size.height * 0.25, width: size.width * 0.5, height: size.height * 0.5))
        }
    }
}

#Preview("媒体行 · 竖视频与长文件名") {
    MediaRowLayoutPreview().frame(width: 393, height: 500)
}

#Preview("媒体行 · 辅助功能大字") {
    MediaRowLayoutPreview().environment(\.dynamicTypeSize, .accessibility3).frame(width: 393, height: 500)
}
#endif
