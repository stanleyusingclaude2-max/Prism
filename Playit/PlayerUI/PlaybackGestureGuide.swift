import SwiftUI

/// What each gesture and control of the player does, in a sentence or two.
@MainActor
struct PlaybackGestureGuide: View {
    /// A wide screen has no button for landscape, and so nothing to explain.
    let hasLandscapeButton: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The icon column of the other lists (`ListRowIcon`).
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 28
    @ScaledMetric(relativeTo: .body) private var iconHeight: CGFloat = 20

    var body: some View {
        NavigationStack {
            List {
                Section {
                    rows(Self.screenInstructions)
                } header: {
                    Text("画面手势").sectionCaption()
                } footer: {
                    Text("这些手势在视频周围的黑边上也有效。屏幕边缘的滑动由 iOS 处理。").sectionCaption()
                }
                Section {
                    rows(Self.controlInstructions.filter { hasLandscapeButton || $0.id != "landscape" })
                } header: {
                    Text("精确控制").sectionCaption()
                }
                Section {
                    rows(Self.moreInstructions)
                } header: {
                    Text("更多").sectionCaption()
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .appBar(tr("操作手势"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .font(AppTypography.body)
                        .accessibilityIdentifier("player.gestureGuide.done")
                }
            }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }

    private func rows(_ instructions: [Instruction]) -> some View {
        ForEach(instructions) { row($0).surfaceRow() }
    }

    private func row(_ instruction: Instruction) -> some View {
        // At the accessibility sizes a column of icons would leave the text a
        // few characters a line; the icon then stands above it.
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout {
            icon(instruction)
                .foregroundStyle(Theme.muted)
                .frame(width: stacked ? nil : iconWidth, height: stacked ? nil : iconHeight)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(instruction.title).font(AppTypography.subheadline.weight(.semibold))
                Text(instruction.detail)
                    .font(AppTypography.subheadline)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("player.gestureGuide." + instruction.id)
    }

    @ViewBuilder
    private func icon(_ instruction: Instruction) -> some View {
        if let symbol = instruction.symbol {
            Image(systemName: symbol)
        } else {
            // The button's own.
            DesignIcon(name: "IconFramenext", size: 20, growsWith: .body)
        }
    }

    /// Title and detail are keys, looked up when shown, so they follow the
    /// app's language.
    private struct Instruction: Identifiable {
        let id: String
        let symbol: String?
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
    }

    private static let screenInstructions: [Instruction] = [
        .init(id: "seek", symbol: "arrow.left.and.right", title: "左右拖动 · 快退／快进",
              detail: "向右拖动快进，向左拖动快退。松手后保持原来的播放或暂停。"),
        .init(id: "switch", symbol: "arrow.up.and.down", title: "上下滑动 · 切换视频",
              detail: "向上滑看下一个，向下滑回到上一个。"),
        .init(id: "tap", symbol: "hand.tap", title: "轻点 · 显示／隐藏控件",
              detail: "播放时 3 秒后自动隐藏，暂停时一直显示。"),
        .init(id: "zoom", symbol: "arrow.up.left.and.arrow.down.right", title: "双指捏合 · 放大局部",
              detail: "最多放大 8 倍，放大后单指拖动看其他位置。捏回或点“还原画面”恢复。"),
        .init(id: "hold", symbol: "hand.point.up.left", title: "长按 · 临时倍速",
              detail: "按住时以 2× 播放，松手恢复。可在“更多”的“长按倍速”中改为 1.5× 或 3×。")
    ]

    private static let controlInstructions: [Instruction] = [
        .init(id: "clear", symbol: "eye", title: "看清 · 暗处和细节",
              detail: "点右上角的“看清”，提亮暗部并锐化细节，再点一次关闭。视频和保存的帧不会改变。"),
        .init(id: "frames", symbol: nil, title: "逐帧 · 帧号和步长",
              detail: "暂停后点箭头逐帧看，长按连续移动。步长在左侧选择，多帧和帧号按帧率估算。"),
        .init(id: "timeline", symbol: "slider.horizontal.3", title: "时间轴 · 精确定位",
              detail: "拖动时手指向上移开，移动会变慢到 ½、¼、⅛，便于找到某一帧。"),
        .init(id: "speed", symbol: "speedometer", title: "倍速 · 左下角",
              detail: "轻点后选择 0.25× 到 2×。不是 1× 时按钮会高亮。"),
        .init(id: "landscape", symbol: "iphone.landscape", title: "横屏 · 横向视频",
              detail: "点右下角的按钮横屏播放，再点一次恢复。"),
        .init(id: "lock", symbol: "lock", title: "锁定 · 防止误触",
              detail: "在“更多”中选择“锁定触控”。轻点屏幕会显示“解锁”。")
    ]

    private static let moreInstructions: [Instruction] = [
        .init(id: "resume", symbol: "clock.arrow.circlepath", title: "断点续播",
              detail: "15 秒以上的视频会从上次停下的位置继续，也可以在顶部提示中从头播放。"),
        .init(id: "end", symbol: "repeat", title: "播完后",
              detail: "可选择停在末尾、单条循环或自动播放下一个。"),
        .init(id: "loop", symbol: "arrow.left.and.right", title: "A–B 区间循环",
              detail: "在“更多”中打开。到起点点 A，到终点点 B，就会循环这一段。"),
        .init(id: "queue", symbol: "list.bullet", title: "当前列表",
              detail: "按媒体库中看到的顺序选择上一个、下一个或任意一个视频。"),
        .init(id: "capture", symbol: "camera", title: "保存原帧",
              detail: "暂停在当前画面，可将 PNG 存到相册、文件或分享。")
    ]
}
