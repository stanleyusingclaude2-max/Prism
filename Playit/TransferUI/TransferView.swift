import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct TransferView: View {
    @ObservedObject var store: TransferStore
    @ObservedObject var library: LibraryStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openedFiles) private var openedFiles
    @State private var showsFileImporter = false
    @State private var showsUSBHelp = false
    @State private var isInSight = false
    @State private var copiedAddress = false
    @State private var lastReceived: Int64 = 0
    @State private var lastSample = Date()
    @State private var bytesPerSecond: Double = 0
    /// The size of a caption's letters, for the dot of the status line.
    @ScaledMetric(relativeTo: .caption) private var captionSize: CGFloat = 12

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    receiverCard
                    if !store.uploads.isEmpty { transferQueue }
                    otherMethods
                    if library.isImporting {
                        ProgressView(library.importProgress).font(AppTypography.caption).tint(Theme.accent)
                    }
                }
                .padding(.vertical, 20)
                .insidePageMargins()
                // A readable width on an iPad, centred; a phone is narrower.
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .readingPageMargins()
            .background(Theme.bg)
            .appBar(tr("传文件"), in: .tabRoot)
            .onAppear {
                isInSight = true
                store.refreshCapacity()
            }
            .onDisappear { isInSight = false }
            .onReceive(store.$uploads) { uploads in updateSpeed(uploads) }
            .onChange(of: openedFiles) { _, _ in
                showsFileImporter = false
                showsUSBHelp = false
                store.errorMessage = nil
            }
            .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): Task { await library.importFiles(urls) }
                case .failure(let error): store.errorMessage = userMessage(for: error)
                }
            }
            .sheet(isPresented: $showsUSBHelp) { usbHelp }
            .alert("无法完成传输", isPresented: errorPresented) {
                Button("知道了", role: .cancel, action: clearErrors)
            } message: { Text(store.errorMessage ?? library.errorMessage ?? "") }
        }
        .foregroundStyle(Theme.text)
        .appTextStyle()
    }

    /// Only in sight, as the library's pages look at the library's message too.
    private var errorPresented: Binding<Bool> {
        Binding(get: { isInSight && (store.errorMessage != nil || library.errorMessage != nil) },
                set: { if !$0 && isInSight { clearErrors() } })
    }

    private func clearErrors() {
        store.errorMessage = nil
        library.errorMessage = nil
    }

    /// One instruction at a time: off explains how to start; on shows the address
    /// as the largest thing on the page, because it has to be typed on a computer.
    private var receiverCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                DesignIcon(name: "IconWifi", size: 26, growsWith: .subheadline).foregroundStyle(store.isRunning ? Theme.accent : Theme.muted)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Wi-Fi 传输").font(AppTypography.subheadline.weight(.semibold))
                    Text(store.isRunning ? "传输时请让 Prism 留在前台" : "电脑和手机连同一个 Wi-Fi")
                        .font(AppTypography.caption).foregroundStyle(Theme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("Wi-Fi 传输", isOn: Binding(get: { store.isRunning }, set: { $0 ? store.start() : store.stop() }))
                    .labelsHidden().tint(Theme.accent).accessibilityIdentifier("transfer.toggle")
            }
            if let address = store.address {
                addressCard(address)
            } else if store.status == .draining {
                ProgressView("正在接收").font(AppTypography.caption).tint(Theme.accent)
            } else if store.isRunning {
                ProgressView("正在开启接收…").font(AppTypography.caption).tint(Theme.accent)
            } else {
                Text("开启后，在电脑浏览器输入这里显示的地址，把视频或图片拖进网页即可上传。")
                    .font(AppTypography.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 4) {
                if let expiry = store.expiresAt, store.address != nil {
                    // Side by side where both fit on the line. In Italian, in
                    // Russian and in larger text they do not, and each broke in
                    // a narrow column of its own.
                    ViewThatFits(in: .horizontal) {
                        HStack { freeSpace; Spacer(minLength: 6); timeLeft(until: expiry) }
                        VStack(alignment: .leading, spacing: 6) { freeSpace; timeLeft(until: expiry) }
                    }
                } else {
                    freeSpace
                }
                // Turning the switch on lets the computer see this number. Apple
                // asks for the person's permission before it leaves the device
                // (reason 85F4.1 in PrivacyInfo.xcprivacy).
                if !store.isRunning {
                    Text("开启后，网页上也会显示可用空间。")
                        .foregroundStyle(Theme.subtle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(AppTypography.caption)
            if store.isRunning || store.status != .idle {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    let dot = min(captionSize / 2, 12)
                    let middleOfLetters = captionSize * 0.36
                    Circle().fill(store.isRunning ? Theme.accent : Theme.subtle)
                        .frame(width: dot, height: dot)
                        // Half as high as the letters. The middle of their line
                        // is not: it is lower in D-DIN than in the system font.
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + middleOfLetters }
                    Text(store.status.message).font(AppTypography.caption).foregroundStyle(Theme.muted)
                        // On one line the card keeps its height from one file
                        // to the next, however long their names are.
                        .lineLimit(store.status.namesFile ? 1 : nil)
                        .truncationMode(.middle)
                        .accessibilityIdentifier("transfer.status")
                }
            }
        }
        .padding(16).surfaceCard(cornerRadius: 16)
    }

    /// The address has to be typed on a computer, so it shrinks as far as it
    /// must to stay whole. In the accessibility sizes it has a line of its own,
    /// with the copy button above it.
    private func addressCard(_ address: String) -> some View {
        let hasOwnLine = dynamicTypeSize.isAccessibilitySize
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("在电脑浏览器地址栏输入").font(AppTypography.caption).foregroundStyle(Theme.muted)
                if hasOwnLine { Spacer(minLength: 4); copyButton(address) }
            }
            HStack(spacing: 8) {
                Text(displayAddress(address))
                    .font(AppTypography.numeric(.title2, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.3)
                    .textSelection(.enabled)
                    .accessibilityLabel(address)
                    .accessibilityIdentifier("transfer.address")
                if !hasOwnLine { Spacer(minLength: 4); copyButton(address) }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .surfaceCard(cornerRadius: 12, fill: Theme.raised)
        .onChange(of: address) { _, _ in copiedAddress = false }
    }

    private func copyButton(_ address: String) -> some View {
        Button {
            UIPasteboard.general.string = address
            copiedAddress = true
        } label: {
            DesignIcon(name: copiedAddress ? "IconCheck" : "IconCopy", size: 20, growsWith: .title2)
                .touchArea(minWidth: 44)
        }
        .accessibilityLabel(copiedAddress ? "地址已复制" : "复制完整传输地址")
        .accessibilityIdentifier("transfer.copy")
    }

    private var freeSpace: some View {
        Text(tr("手机可用空间 %@", store.freeBytes.map(MediaFormatting.bytes) ?? "—"))
            .foregroundStyle(Theme.muted)
    }

    private func timeLeft(until expiry: Date) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let seconds = max(0, Int(ceil(expiry.timeIntervalSince(tick.date))))
            let time = MediaFormatting.time(Double(seconds))
            ZStack(alignment: .leading) {
                // The font's digits differ in width. With room for the widest,
                // the line does not twitch whenever a "1" comes along.
                Label(tr("剩余 %@", String(time.map { $0.isNumber ? "8" : $0 })), systemImage: "timer").hidden()
                Label(tr("剩余 %@", time), systemImage: "timer")
                    .foregroundStyle(seconds <= 300 ? Theme.danger : Theme.accent)
                    .accessibilityLabel(tr("剩余 %@", MediaFormatting.spokenTime(Double(seconds))))
                    .accessibilityIdentifier("transfer.expiry")
            }
        }
    }

    /// Browsers accept "192.168.1.5:8080" without the scheme or trailing slash.
    private func displayAddress(_ address: String) -> String {
        var value = address
        if value.hasPrefix("http://") { value.removeFirst("http://".count) }
        if value.hasSuffix("/") { value.removeLast() }
        return value
    }

    private var transferQueue: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(store.uploads.contains(where: { $0.state == .receiving }) ? "正在接收" : "最近传输")
                    .font(AppTypography.subheadline.weight(.medium))
                Spacer()
                if bytesPerSecond > 0 {
                    Text(tr("%@/秒", MediaFormatting.bytes(Int64(bytesPerSecond)))).font(AppTypography.numeric(.caption)).foregroundStyle(Theme.accent)
                }
            }
            ForEach(store.uploads) { upload in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        DesignIcon(name: upload.state == .completed ? "IconCheck" : "IconFile", size: 22, growsWith: .subheadline)
                            .foregroundStyle(upload.state == .completed ? Theme.success : Theme.muted)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(upload.name).font(AppTypography.subheadline).nameLines(2)
                            Text(upload.state == .completed ? tr("已存入媒体库") : upload.state == .failed ? upload.errorMessage ?? tr("传输失败，请在电脑重试") : MediaFormatting.bytes(upload.receivedBytes) + " / " + MediaFormatting.bytes(upload.totalBytes))
                                .font(AppTypography.caption).foregroundStyle(upload.state == .failed ? Theme.danger : Theme.muted)
                        }
                        Spacer(minLength: 8)
                        if upload.state == .receiving {
                            // The locale decides the sign's place: "50 %", "%50", "٥٠٪".
                            Text(upload.progress, format: .percent.precision(.fractionLength(0)))
                                .font(AppTypography.numeric(.caption)).foregroundStyle(Theme.accent)
                        }
                    }
                    if upload.state == .receiving { ProgressView(value: upload.progress).tint(Theme.accent) }
                }
                .padding(12)
                // Only the file being received sits on a card.
                .background {
                    if upload.state == .receiving { Color.clear.surfaceCard(cornerRadius: 12) }
                }
            }
        }
        // When the computer drops out of the network nothing more comes, and
        // the last speed stayed until the receiver gave the file up.
        .task(id: lastReceived) {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { bytesPerSecond = 0 }
        }
    }

    private var otherMethods: some View {
        ButtonPair { singleLine in
            Button { showsFileImporter = true } label: {
                transferMethodLabel("从文件导入", icon: "IconFolder", singleLine: singleLine)
            }.accessibilityIdentifier("transfer.fileImport")
            Button { showsUSBHelp = true } label: {
                transferMethodLabel("USB 传输", icon: "IconTransfer", singleLine: singleLine)
            }.accessibilityIdentifier("transfer.usbHelp")
        }
        .buttonStyle(TransferMethodButtonStyle())
    }

    private func transferMethodLabel(_ title: LocalizedStringKey, icon: String, singleLine: Bool) -> some View {
        HStack(spacing: 8) {
            DesignIcon(name: icon, size: 20, growsWith: .subheadline).foregroundStyle(Theme.muted)
            Text(title)
                .font(AppTypography.subheadline)
                .foregroundStyle(Theme.text)
                .singleLineTitle(singleLine)
        }
        .frame(maxWidth: .infinity)
    }

    /// Drawn with the app's own surfaces: the system's grouped list was a
    /// lighter grey than every other sheet.
    private var usbHelp: some View {
        NavigationStack {
            List {
                Section {
                    usbStep("1. 使用数据线连接 iPhone，并在手机上选择“信任”。")
                    usbStep("2. 在 Finder 左侧选择 iPhone，打开“文件”。")
                    usbStep("3. 将视频或图片拖入 Prism，完成后回到媒体库。")
                } header: {
                    usbHeader("Mac", systemImage: "laptopcomputer")
                }
                Section {
                    usbStep("在 Apple Devices（或 iTunes）的“文件共享”中选择 Prism，再添加视频或图片。")
                } header: {
                    usbHeader("Windows", systemImage: "pc")
                }
                Section {
                    usbStep("也可以在 iPhone 的“文件”App →“我的 iPhone”→ Prism 中整理文件夹。")
                        .foregroundStyle(Theme.muted)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .appBar(tr("USB 传文件"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showsUSBHelp = false }
                        .accessibilityIdentifier("transfer.usbHelpDone")
                }
            }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func usbHeader(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage).accessibilityHidden(true)
            Text(title)
        }
        .sectionCaption()
    }

    private func usbStep(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(AppTypography.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 2)
            .surfaceRow()
    }

    private func updateSpeed(_ uploads: [TransferUpload]) {
        let now = Date()
        let total = uploads.reduce(Int64(0)) { $0 + $1.receivedBytes }
        guard uploads.contains(where: { $0.state == .receiving }) else {
            bytesPerSecond = 0; lastReceived = total; lastSample = now; return
        }
        let elapsed = now.timeIntervalSince(lastSample)
        if elapsed >= 0.5 {
            bytesPerSecond = Double(max(0, total - lastReceived)) / elapsed
            lastReceived = total; lastSample = now
        }
    }
}

private struct TransferMethodButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
            .surfaceCard(cornerRadius: 12, fill: configuration.isPressed ? Theme.raised : Theme.surface)
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
