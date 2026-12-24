import SwiftUI
import PlayitCore

/// A page that opens inside the sheet.
private enum OptionsPage: Hashable { case queue }

/// The player's "更多" sheet. Speed lives on the player itself; this sheet holds
/// the less frequent choices. Text stays white and icons neutral; the accent
/// marks values and states.
@MainActor
struct PlaybackOptionsSheet: View {
    @ObservedObject var controller: PlaybackController
    let entry: PlaybackEntry
    let entries: [PlaybackEntry]
    let index: Int
    @Binding var endAction: PlaybackEndAction
    @Binding var subtitleScale: Double
    let externalSaveState: ExternalSaveState
    let onSaveExternal: () -> Void
    let onSelect: (Int) -> Void
    let onCapture: () -> Void
    let onEditABLoop: () -> Void
    let onImportSubtitle: () -> Void
    let onLock: () -> Void
    let onShowGestureGuide: () -> Void
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(HoldPlaybackSpeed.defaultsKey) private var holdSpeed = HoldPlaybackSpeed.standard
    @State private var diagnostics: MPVEngine.Diagnostics?
    @State private var asksToDelete = false

    private var item: MediaItem { entry.item }

    var body: some View {
        NavigationStack {
            Form {
                playbackSection
                frameSection
                tracksSection
                Section {
                    actionRow("锁定触控", systemImage: "lock", identifier: "player.lock",
                              enabled: controller.isReady, action: onLock)
                    ShareLink(item: entry.url) {
                        rowLabel("分享视频", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("player.share")
                    .surfaceRow()
                }
                fileSection
                Section {
                    actionRow("操作手势", systemImage: "hand.draw", identifier: "player.openGestureGuide",
                              action: onShowGestureGuide)
                }
                // Another app's video is not Prism's to delete.
                if !entry.isExternal { deleteSection }
            }
            .task {
                // Refreshed while the sheet is open, so a stutter can be checked as it happens.
                while !Task.isCancelled {
                    diagnostics = await controller.readDiagnostics()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            .fileDeletionAlert(count: 1, isPresented: $asksToDelete, onDelete: onDelete)
            .appTextStyle()
            .foregroundStyle(Theme.text)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .appBar(tr("更多"))
            .navigationDestination(for: OptionsPage.self) { _ in
                PlaybackQueueView(entries: entries, index: index, onSelect: onSelect)
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(AppTypography.body)
                        // White, as in the other sheets.
                        .foregroundStyle(Theme.text)
                        .accessibilityIdentifier("player.settingsDone")
                }
            }
        }
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var playbackSection: some View {
        Section {
            ListPickerRow(tr("播完后"), systemImage: "repeat", identifier: "player.endAction", selection: $endAction,
                          choices: PlaybackEndAction.allCases.map { (title: $0.title, value: $0) })
            .disabled(!controller.isReady)
            .surfaceRow()

            ListPickerRow(tr("长按倍速"), systemImage: "hand.point.up.left", identifier: "player.holdSpeed", selection: Binding(
                get: { HoldPlaybackSpeed.resolve(holdSpeed) },
                set: { holdSpeed = $0 }
            ), choices: HoldPlaybackSpeed.choices.map { (title: MediaFormatting.speed($0), value: $0) })
            .surfaceRow()

            actionRow("A–B 区间循环", systemImage: "arrow.left.and.right", detail: abSummary,
                      identifier: "player.abLoop", enabled: controller.canMarkLoop || controller.loopStart != nil,
                      action: onEditABLoop)

            if entries.count > 1 {
                NavigationLink(value: OptionsPage.queue) {
                    rowLabel("当前列表", systemImage: "list.bullet", detail: number("\(index + 1) / \(entries.count)"))
                }
                .accessibilityIdentifier("player.queue")
                .surfaceRow()
            }
        } header: {
            Text("播放设置").sectionCaption()
        } footer: {
            if entries.count > 1 {
                Text("在画面上上下滑动，可切换上一个或下一个视频。").sectionCaption()
            }
        }
    }

    private var frameSection: some View {
        Section {
            actionRow("保存原帧", systemImage: "camera", identifier: "player.captureFrame",
                      enabled: controller.canExportFrame, action: onCapture)
            if entry.isExternal {
                actionRow(externalSaveState.title, systemImage: externalSaveState.icon,
                          identifier: "player.saveExternal", enabled: externalSaveState.canSave,
                          action: onSaveExternal)
                if case .failed(let message) = externalSaveState {
                    Text(message).font(AppTypography.caption).foregroundStyle(Theme.danger)
                        .surfaceRow()
                }
            }
        }
    }

    private var tracksSection: some View {
        Section {
            if controller.audioTracks.isEmpty {
                ListValueRow("音轨", systemImage: "speaker.wave.2") {
                    Text("无音轨").foregroundStyle(Theme.muted)
                }
                .surfaceRow()
            } else {
                ListPickerRow(tr("音轨"), systemImage: "speaker.wave.2", identifier: "player.audioTrack", selection: Binding(
                    get: { selectedAudioTrack },
                    set: { controller.selectAudioTrack($0) }
                ), choices: controller.audioTracks.map { (title: $0.displayName, value: $0.id) })
                .disabled(!controller.isReady)
                .surfaceRow()
            }

            ListPickerRow(tr("字幕"), systemImage: "captions.bubble", identifier: "player.subtitleTrack", selection: Binding(
                get: { selectedSubtitleTrack },
                set: { controller.selectSubtitleTrack($0 == -1 ? nil : $0) }
            ), choices: [(title: tr("关闭字幕"), value: -1)]
                + controller.subtitleTracks.map { (title: $0.displayName, value: $0.id) })
            .disabled(!controller.isReady)
            .surfaceRow()

            ListPickerRow(tr("字幕大小"), systemImage: "textformat.size", identifier: "player.subtitleSize", selection: $subtitleScale,
                          choices: SubtitleSize.allCases.map { (title: $0.title, value: $0.scale) })
            .surfaceRow()

            actionRow("导入字幕文件", systemImage: "doc.badge.plus", identifier: "player.importSubtitle",
                      enabled: controller.isReady, action: onImportSubtitle)
        } header: {
            Text("音轨与字幕").sectionCaption()
        }
    }

    private var deleteSection: some View {
        Section {
            Button { asksToDelete = true } label: {
                ListRowLabel("删除视频", systemImage: "trash", tint: Theme.danger)
            }
            .accessibilityIdentifier("player.delete")
            .surfaceRow()
        }
    }

    private var fileSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.filename)
                    .font(AppTypography.subheadline)
                    .foregroundStyle(Theme.text)
                    // The only place where a long name shows whole.
                    .nameLines(3, atLargeText: 8)
                    .textSelection(.enabled)
                Text(fileDetails)
                    .font(AppTypography.numeric(.caption))
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                if let diagnostics {
                    Text(decodingDetails(diagnostics))
                        .font(AppTypography.numeric(.caption))
                        .foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("player.decoding")
                    if diagnostics.lightRendering {
                        Text("掉帧后已改用轻量渲染，暂停的画面仍为高质量")
                            .font(AppTypography.caption)
                            .foregroundStyle(Theme.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("player.lightRendering")
                    }
                }
            }
            .padding(.vertical, 4)
            .surfaceRow()
        } header: {
            Text("文件信息").sectionCaption()
        }
    }

    private func actionRow(_ title: LocalizedStringKey, systemImage: String, detail: Text? = nil, identifier: String,
                           enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(title, systemImage: systemImage, detail: detail)
        }
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(identifier)
        .surfaceRow()
    }

    /// An explicit icon column rather than a Label: a Label spaced its title
    /// differently inside a picker than inside a button, and each title started
    /// where its own symbol ended, so no two rows lined up. Neutral icons keep
    /// the list calm; the accent marks values and states.
    @ViewBuilder
    private func rowLabel(_ title: LocalizedStringKey, systemImage: String, detail: Text? = nil) -> some View {
        if let detail {
            ListValueRow(title, systemImage: systemImage) {
                detail.foregroundStyle(Theme.muted)
            }
        } else {
            ListRowLabel(title, systemImage: systemImage)
        }
    }

    private var abSummary: Text {
        if let start = controller.loopStart, let end = controller.loopEnd {
            return number(MediaFormatting.time(start, milliseconds: true) + "–" + MediaFormatting.time(end, milliseconds: true))
        }
        if let start = controller.loopStart {
            return number("A " + MediaFormatting.time(start, milliseconds: true))
        }
        return Text("未设置").font(AppTypography.subheadline)
    }

    private func number(_ text: String) -> Text {
        Text(verbatim: text).font(AppTypography.numeric(.subheadline))
    }

    private var selectedAudioTrack: Int {
        if let selected = controller.selectedAudioTrackID,
           controller.audioTracks.contains(where: { $0.id == selected }) { return selected }
        return controller.audioTracks.first?.id ?? -1
    }

    private var selectedSubtitleTrack: Int {
        guard let selected = controller.selectedSubtitleTrackID,
              controller.subtitleTracks.contains(where: { $0.id == selected }) else { return -1 }
        return selected
    }

    private var fileDetails: String {
        var parts: [String] = []
        let duration = controller.duration > 0 ? controller.duration : item.duration ?? 0
        if duration.isFinite, duration > 0 { parts.append(MediaFormatting.time(duration)) }

        let width = controller.videoWidth > 0 ? controller.videoWidth : item.pixelWidth ?? 0
        let height = controller.videoHeight > 0 ? controller.videoHeight : item.pixelHeight ?? 0
        if width > 0, height > 0 { parts.append("\(width)\u{00A0}×\u{00A0}\(height)") }
        if controller.nominalFPS.isFinite, controller.nominalFPS > 0 {
            parts.append(MediaFormatting.decimal(controller.nominalFPS) + "\u{00A0}fps")
        }
        parts.append(MediaFormatting.bytes(item.byteCount))
        return MediaFormatting.details(parts)
    }

    /// “硬件解码 · 丢帧 0 · 首帧 0.42 秒”: whether the phone's video decoder is in
    /// use, the frames dropped at 1× so far (smooth playback keeps the count at
    /// 0), and how long the first frame took to appear after the player opened.
    private func decodingDetails(_ diagnostics: MPVEngine.Diagnostics) -> String {
        let decoder: String
        switch diagnostics.hardwareDecoder {
        case nil: decoder = tr("软件解码")
        case let name? where name.hasSuffix("-copy"): decoder = tr("硬件解码（拷贝）")
        default: decoder = tr("硬件解码")
        }
        var parts = [decoder, tr("丢帧 %lld", diagnostics.droppedFrames)]
        if let delay = diagnostics.firstFrameDelay, delay.isFinite {
            let seconds = String(format: "%.2f", locale: Localizer.shared.formattingLocale, delay)
            parts.append(tr("首帧 %@ 秒", seconds))
        }
        return MediaFormatting.details(parts)
    }
}

enum ExternalSaveState {
    case available, saving, saved, failed(String)

    var canSave: Bool {
        switch self {
        case .available, .failed: return true
        case .saving, .saved: return false
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .available: return "保存到媒体库"
        case .saving: return "正在保存…"
        case .saved: return "已保存到媒体库"
        case .failed: return "重试保存到媒体库"
        }
    }

    var icon: String {
        if case .saved = self { return "checkmark" }
        return "square.and.arrow.down"
    }
}
