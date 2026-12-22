import PlayitCore
import SwiftUI

/// A narrow visual track with a full 44-point touch target. Scrubbing previews
/// are rendered by the live video surface rather than a second thumbnail strip.
/// An A–B interval is drawn on the track itself.
struct PrecisionTimeline: View {
    static let height: CGFloat = 44
    let time: Double
    let duration: Double
    var loopStart: Double? = nil
    var loopEnd: Double? = nil
    let enabled: Bool
    /// A drag across the picture moves the bar. It cannot be touched meanwhile,
    /// but it looks as it does under a finger: it shows where the drag has got to.
    var followsPicture = false
    let onBegin: () -> Void
    let onChange: (Double) -> Void
    let onCommit: (Double) -> Void
    /// The drag's speed: 1, or ½, ¼ and ⅛ while the finger is held above the bar.
    var onSpeedChange: (Double) -> Void = { _ in }
    @State private var dragging = false
    @State private var scrubbing: FineScrubbing?

    var body: some View {
        GeometryReader { geometry in
            let width = max(1, geometry.size.width)
            let progress = fraction(time)
            let trackHeight: CGFloat = moves ? 5 : 3
            let thumb: CGFloat = moves ? 18 : 14
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22)).frame(height: trackHeight)
                if let start = loopStart {
                    let startX = width * fraction(start)
                    if let end = loopEnd {
                        let endX = width * fraction(end)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Theme.accent.opacity(0.3))
                            .frame(width: max(2, endX - startX), height: 11)
                            .offset(x: startX)
                        loopTick(at: endX, width: width)
                    }
                    loopTick(at: startX, width: width)
                }
                Capsule().fill(Theme.accent).frame(width: width * progress, height: trackHeight)
                Circle().fill(Theme.accentFill)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
                    // Lifts the knob off bright frames.
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .frame(width: thumb, height: thumb)
                    .offset(x: min(max(0, width * progress - thumb / 2), max(0, width - thumb)))
            }
            .frame(height: Self.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    guard enabled, duration > 0 else { return }
                    if !dragging {
                        dragging = true
                        scrubbing = FineScrubbing(x: Double(value.location.x), width: Double(width), duration: duration)
                        onBegin()
                    }
                    onChange(follow(value, width: width, announce: true))
                }
                .onEnded { value in
                    guard dragging else { return }
                    dragging = false
                    let time = follow(value, width: width, announce: false)
                    if scrubbing?.speed != 1 { onSpeedChange(1) }
                    scrubbing = nil
                    onCommit(time)
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("播放进度")
            .accessibilityValue(accessibilityDescription)
            .accessibilityAdjustableAction { direction in
                guard enabled, duration > 0 else { return }
                // A second at a time in a short clip. That took 60 swipes for
                // every minute of a film; from a quarter of an hour on it is ten.
                let step = min(max(1, (duration / 90).rounded()), 10)
                let value = min(max(0, time + (direction == .increment ? step : -step)), duration)
                onBegin(); onChange(value); onCommit(value)
            }
            .accessibilityIdentifier("player.timeline")
        }
        .frame(height: Self.height)
        .opacity(enabled || followsPicture ? 1 : 0.35)
        .animation(.easeOut(duration: 0.12), value: moves)
        .onDisappear {
            guard dragging else { return }
            dragging = false
            if scrubbing?.speed != 1 { onSpeedChange(1) }
            scrubbing = nil
            onCommit(time)
        }
    }

    private var moves: Bool { dragging || followsPicture }

    /// The time under the finger. Held above the bar, the drag slows down;
    /// each change of speed is felt and reported.
    private func follow(_ value: DragGesture.Value, width: CGFloat, announce: Bool) -> Double {
        guard var current = scrubbing else { return position(value.location.x, width: width) }
        // Distance above the bar's centre; the bar sits in the middle of this view.
        let above = Double(Self.height / 2 - value.location.y)
        let changed = current.move(toX: Double(value.location.x), distanceAbove: max(0, above),
                                   width: Double(width), duration: duration)
        scrubbing = current
        if changed, announce {
            Haptics.light()
            onSpeedChange(current.speed)
        }
        return current.time
    }

    private func loopTick(at x: CGFloat, width: CGFloat) -> some View {
        Capsule()
            .fill(Theme.accent)
            .frame(width: 2, height: 15)
            .offset(x: min(max(0, x - 1), max(0, width - 2)))
            .accessibilityHidden(true)
    }

    private var accessibilityDescription: String {
        var value = tr("%@，共 %@", MediaFormatting.spokenTime(time, milliseconds: true),
                       MediaFormatting.spokenTime(duration))
        if let loopStart, let loopEnd {
            value += tr("，区间循环 %@ 至 %@", MediaFormatting.spokenTime(loopStart, milliseconds: true),
                        MediaFormatting.spokenTime(loopEnd, milliseconds: true))
        }
        return value
    }

    private func fraction(_ seconds: Double) -> CGFloat {
        guard duration > 0, seconds.isFinite else { return 0 }
        return CGFloat(min(max(seconds / duration, 0), 1))
    }

    private func position(_ x: CGFloat, width: CGFloat) -> Double {
        min(max(0, Double(x / width)), 1) * max(0, duration)
    }
}
