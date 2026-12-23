import SwiftUI
import UIKit

/// The room that two buttons of the system take in the lower right corner of the
/// app's window on an iPad, measured from the window's edges.
///
/// Built with the iOS 27 SDK, an iPhone app stands on iPadOS 27 in a window that
/// can be made larger and smaller. "Enlarge" and "turn" lie over its corner: side
/// by side while the iPad is upright, one above the other while it is on its
/// side. There they covered 移动 and 删除 while selecting, a third of the tabs
/// and half of the player's controls.
struct WindowButtonRoom: Equatable {
    /// Only one is more than zero: a bar goes around the buttons where that
    /// costs it less.
    var bottom: CGFloat = 0
    var right: CGFloat = 0
    /// How far up they reach. A page of rows goes around them only at its end.
    var height: CGFloat = 0

    /// Whether the system has put its buttons there.
    var isNeeded: Bool { bottom > 0 || right > 0 }

    /// Only an iPad puts buttons into an app's window, also into that of an
    /// iPhone app, which is told that it runs on a phone.
    @MainActor static let isOnIPad = UIDevice.current.model.hasPrefix("iPad")

    /// Whether the system may put the two there: into the window of an iPhone app
    /// on iPadOS 27.
    @MainActor static var isPossible: Bool {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *), isOnIPad, UIDevice.current.userInterfaceIdiom == .phone else { return false }
        // A Mac and a Vision Pro that run the app can pass for an iPad.
        return !ProcessInfo.processInfo.isiOSAppOnMac && !ProcessInfo.processInfo.isiOSAppOnVision
        #else
        return false
        #endif
    }

    init() {}

    /// The system says how much room its buttons in an upper corner take
    /// (`containerCornerInsets`), but not that these are there. On iPadOS 27.3
    /// they are 48 points wide and high, 17 points apart, and stand 20 points
    /// from the edges.
    @MainActor
    init(on screen: UIScreen) {
        guard Self.isPossible else { return }
        let depth: CGFloat = 20 + 48 + 8
        if screen.bounds.width > screen.bounds.height {
            right = depth
            height = depth + 17 + 48
        } else {
            bottom = depth
            height = depth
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
    /// For the outermost view of the window: lifts the tabs above the buttons and
    /// tells the pages about the room, also those shown over it.
    func findsWindowButtonRoom() -> some View { modifier(WindowButtonRoomFinder()) }

    /// For a bar that stands on the lower safe area and ends `margin` points
    /// before the right edge of the window.
    func clearOfWindowButtons(margin: CGFloat) -> some View { modifier(ClearOfWindowButtons(margin: margin)) }

    /// For a page of rows: lets the last one be scrolled above the buttons. In a
    /// sheet no tab bar stands below it, and they lay on its right half, where the
    /// files under 已选 have their check marks. While the iPad is on its side they
    /// reach higher than the tabs, and lay on the menu of the library's last file.
    func endsAboveWindowButtons(_ isNeeded: Bool) -> some View {
        modifier(EndsAboveWindowButtons(isNeeded: isNeeded))
    }
}

private struct WindowButtonRoomFinder: ViewModifier {
    @State private var room = WindowButtonRoom()

    func body(content: Content) -> some View {
        content
            .environment(\.windowButtonRoom, room)
            .background {
                if WindowButtonRoom.isPossible {
                    WindowProbe { found in if room != found { room = found } }
                        .ignoresSafeArea()
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Looks at the window again when it gets another size and when the iPad is
/// turned. SwiftUI cannot move the tabs, so this does it.
private struct WindowProbe: UIViewRepresentable {
    let onChange: (WindowButtonRoom) -> Void

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ view: ProbeView, context: Context) { view.onChange = onChange }

    final class ProbeView: UIView {
        var onChange: (WindowButtonRoom) -> Void = { _ in }
        private var geometry: NSKeyValueObservation?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // A small window can keep its size while the iPad is turned.
            geometry = window?.windowScene?.observe(\.effectiveGeometry) { [weak self] _, _ in
                DispatchQueue.main.async { [weak self] in self?.setNeedsLayout() }
            }
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            DispatchQueue.main.async { [weak self] in self?.read() }
        }

        private func read() {
            guard let window, let scene = window.windowScene else { return }
            let room = WindowButtonRoom(on: scene.screen)
            if let root = window.rootViewController {
                liftTabs(of: root, by: max(0, room.bottom - window.safeAreaInsets.bottom))
            }
            onChange(room)
        }

        private func liftTabs(of controller: UIViewController, by height: CGFloat) {
            if let tabs = controller as? UITabBarController {
                if tabs.additionalSafeAreaInsets.bottom != height { tabs.additionalSafeAreaInsets.bottom = height }
            } else {
                controller.children.forEach { liftTabs(of: $0, by: height) }
            }
        }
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

private struct EndsAboveWindowButtons: ViewModifier {
    let isNeeded: Bool
    @Environment(\.windowButtonRoom) private var room
    @State private var safeArea: CGFloat = 0

    @ViewBuilder
    func body(content: Content) -> some View {
        if isNeeded, WindowButtonRoom.isPossible {
            content
                .safeAreaPadding(.bottom, max(0, room.height - safeArea))
                .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeArea = $0 }
        } else {
            content
        }
    }
}
