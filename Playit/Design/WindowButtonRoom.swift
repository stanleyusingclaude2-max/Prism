import SwiftUI
import UIKit

/// The room that the system's buttons take in a lower corner of the app's
/// window, measured from the window's edges.
///
/// Built with the iOS 27 SDK, an iPhone app stands on an iPad in a window that
/// can be made larger and smaller. Its buttons "enlarge" and "turn" lie over the
/// lower right corner: side by side while the iPad is upright, one above the
/// other while it is on its side. There they covered 移动 and 删除 while
/// selecting, and half of the player's controls.
struct WindowButtonRoom: Equatable {
    /// Only one is more than zero: a bar goes around the buttons where that
    /// costs it less.
    var bottom: CGFloat = 0
    var left: CGFloat = 0
    var right: CGFloat = 0

    /// Only an iPad puts buttons into an app's window, also into that of an
    /// iPhone app, which is told that it runs on a phone.
    @MainActor static let isNeeded = UIDevice.current.model.hasPrefix("iPad")

    init() {}

    init(left: CGSize, right: CGSize) {
        // The rounding of the corners is the same on both sides and needs no room.
        guard left != right else { return }
        let onTheRight = right.width * right.height > left.width * left.height
        let corner = onTheRight ? right : left
        if corner.width > corner.height {
            bottom = corner.height
        } else if onTheRight {
            self.right = corner.width
        } else {
            self.left = corner.width
        }
    }
}

private struct WindowButtonRoomKey: EnvironmentKey { static let defaultValue = WindowButtonRoom() }

extension EnvironmentValues {
    var windowButtonRoom: WindowButtonRoom {
        get { self[WindowButtonRoomKey.self] }
        set { self[WindowButtonRoomKey.self] = newValue }
    }
}

extension View {
    /// For the outermost view of the window: measures the corners and tells the
    /// pages, also those shown over it.
    func measuresWindowButtonRoom() -> some View { modifier(WindowButtonMeasure()) }

    /// For a bar that stands on the lower safe area and ends `margin` points
    /// before the edge of the window at the sides.
    func clearOfWindowButtons(margin: CGFloat) -> some View { modifier(ClearOfWindowButtons(margin: margin)) }
}

private struct WindowButtonMeasure: ViewModifier {
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var room = WindowButtonRoom()

    func body(content: Content) -> some View {
        content
            .environment(\.windowButtonRoom, room)
            .background {
                #if compiler(>=6.2)
                if #available(iOS 26.0, *), WindowButtonRoom.isNeeded {
                    Color.clear
                        .onGeometryChange(for: WindowButtonRoom.self) { [layoutDirection] geometry in
                            let corners = geometry.containerCornerInsets
                            return layoutDirection == .rightToLeft
                                ? WindowButtonRoom(left: corners.bottomTrailing, right: corners.bottomLeading)
                                : WindowButtonRoom(left: corners.bottomLeading, right: corners.bottomTrailing)
                        } action: { room = $0 }
                        .ignoresSafeArea()
                }
                #endif
            }
    }
}

private struct ClearOfWindowButtons: ViewModifier {
    let margin: CGFloat
    @Environment(\.windowButtonRoom) private var room
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var safeArea: CGFloat = 0

    func body(content: Content) -> some View {
        let isMirrored = layoutDirection == .rightToLeft
        content
            .padding(.bottom, max(0, room.bottom - safeArea))
            .padding(isMirrored ? .trailing : .leading, max(0, room.left - margin))
            .padding(isMirrored ? .leading : .trailing, max(0, room.right - margin))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeArea = $0 }
    }
}
