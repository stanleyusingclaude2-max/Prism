import SwiftUI
import UIKit

/// The room that two buttons of the system take in the lower right corner of the
/// app's window on an iPad, measured from the window's edges.
///
/// Built with the iOS 27 SDK, an iPhone app stands on iPadOS 27 in a window that
/// can be made larger and smaller. "Enlarge" and "turn" lie over its corner: side
/// by side while the iPad is upright, one above the other while it is on its
/// side. There they covered 移动 and 删除 while selecting, and half of the
/// player's controls.
struct WindowButtonRoom: Equatable {
    /// Only one is more than zero: a bar goes around the buttons where that
    /// costs it less.
    var bottom: CGFloat = 0
    var right: CGFloat = 0

    /// Only an iPad puts buttons into an app's window, also into that of an
    /// iPhone app, which is told that it runs on a phone.
    @MainActor static let isOnIPad = UIDevice.current.model.hasPrefix("iPad")

    init() {}

    /// The system says how much room its buttons in an upper corner take
    /// (`containerCornerInsets`), but not that these are there. On iPadOS 27.3
    /// they are 48 points wide and high and stand 20 points from the edges.
    @MainActor
    init(on screen: UIScreen) {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *), Self.isOnIPad, UIDevice.current.userInterfaceIdiom == .phone else { return }
        let depth: CGFloat = 20 + 48 + 8
        if screen.bounds.width > screen.bounds.height { right = depth } else { bottom = depth }
        #endif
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
    /// For the outermost view of the window: tells the pages about the room, also
    /// those shown over it.
    func findsWindowButtonRoom() -> some View { modifier(WindowButtonRoomFinder()) }

    /// For a bar that stands on the lower safe area and ends `margin` points
    /// before the right edge of the window.
    func clearOfWindowButtons(margin: CGFloat) -> some View { modifier(ClearOfWindowButtons(margin: margin)) }
}

private struct WindowButtonRoomFinder: ViewModifier {
    @State private var room = WindowButtonRoom()

    func body(content: Content) -> some View {
        content
            .environment(\.windowButtonRoom, room)
            .background {
                if WindowButtonRoom.isOnIPad {
                    // The window gets another height when the iPad is turned.
                    Color.clear
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in find() }
                        .ignoresSafeArea()
                }
            }
    }

    private func find() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let screen = scenes.first?.screen else { return }
        room = WindowButtonRoom(on: screen)
    }
}

private struct ClearOfWindowButtons: ViewModifier {
    let margin: CGFloat
    @Environment(\.windowButtonRoom) private var room
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var safeArea: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.bottom, max(0, room.bottom - safeArea))
            .padding(layoutDirection == .rightToLeft ? .leading : .trailing, max(0, room.right - margin))
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeArea = $0 }
    }
}
