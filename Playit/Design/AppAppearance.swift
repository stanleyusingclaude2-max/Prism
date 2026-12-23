import SwiftUI
import UIKit

@MainActor
enum AppAppearance {
    static func install() {
        let accent = Theme.uiAccent
        let muted = UIColor(named: "Muted") ?? .secondaryLabel

        UIBarButtonItem.appearance().tintColor = accent

        // The bar keeps its height at every text size. Labels larger than this
        // ran into the icons above them.
        let label = AppTypography.uiFont(for: .caption2, upTo: 13)
        let chosenLabel = AppTypography.uiFont(for: .caption2, weight: .bold, upTo: 13)
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        for appearance in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            appearance.normal.iconColor = muted
            appearance.normal.titleTextAttributes = [.foregroundColor: muted, .font: label]
            appearance.selected.iconColor = accent
            appearance.selected.titleTextAttributes = [.foregroundColor: accent, .font: chosenLabel]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab
        UITabBar.appearance().unselectedItemTintColor = muted

        UISwitch.appearance().onTintColor = accent
        UISlider.appearance().minimumTrackTintColor = accent
        UIProgressView.appearance().progressTintColor = accent
        UIActivityIndicatorView.appearance().color = accent
    }
}

/// UIView tint is inherited from its actual window rather than configured
/// through the unsupported UIView tintColor appearance-proxy path.
struct AppWindowTint: UIViewRepresentable {
    func makeUIView(context: Context) -> TintAnchorView {
        let view = TintAnchorView()
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: TintAnchorView, context: Context) {
        uiView.applyTint()
    }

    final class TintAnchorView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            applyTint()
            // A window opened after a change of language starts out in the
            // direction of the language the app was launched in.
            if let scene = window?.windowScene { LanguageSettings.shared.turn(scene) }
            #if DEBUG
            // UI tests see the pages as narrow as on an iPhone whose Display
            // Zoom is set to larger text. No Simulator has that setting.
            if ProcessInfo.processInfo.arguments.contains("-prism-narrow-window"), let window {
                DispatchQueue.main.async { window.frame.size.width = 320 }
            }
            #endif
        }

        func applyTint() { window?.tintColor = Theme.uiAccent }
    }
}

#if DEBUG
/// Temporary, for `testWindowReport`: what the system says about the window and
/// its corners, written twice a second into the folder after `-prism-window-report`.
struct WindowReport: View {
    let name: String

    private static let folder: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-prism-window-report"), flag + 1 < arguments.count else { return nil }
        return arguments[flag + 1]
    }()

    var body: some View {
        if let folder = Self.folder {
            GeometryReader { geometry in
                Writer(file: folder + "/" + name, geometry: Self.describe(geometry))
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private static func describe(_ geometry: GeometryProxy) -> String {
        var text = "SwiftUI size \(geometry.size) safe \(geometry.safeAreaInsets)"
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let corners = geometry.containerCornerInsets
            text += "\nSwiftUI corners TL \(corners.topLeading) TR \(corners.topTrailing) BL \(corners.bottomLeading) BR \(corners.bottomTrailing)"
        }
        #endif
        return text
    }

    private struct Writer: UIViewRepresentable {
        let file: String
        let geometry: String

        func makeUIView(context: Context) -> WriterView { WriterView() }

        func updateUIView(_ view: WriterView, context: Context) {
            view.file = file
            view.geometry = geometry
        }
    }

    private final class WriterView: UIView {
        var file = ""
        var geometry = ""
        private var timer: Timer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            timer?.invalidate()
            guard window != nil else {
                try? FileManager.default.removeItem(atPath: file)
                return
            }
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.write() }
            }
        }

        private func write() {
            guard let window, let scene = window.windowScene else { return }
            var lines = [geometry]
            func findTabs(in controller: UIViewController?) -> UITabBarController? {
                guard let controller else { return nil }
                if let tabs = controller as? UITabBarController { return tabs }
                for child in controller.children { if let tabs = findTabs(in: child) { return tabs } }
                return nil
            }
            if let tabs = findTabs(in: window.rootViewController) {
                let raise: CGFloat = ProcessInfo.processInfo.arguments.contains("-prism-raise-tabs") ? 56 : 0
                if raise > 0, tabs.additionalSafeAreaInsets.bottom != raise { tabs.additionalSafeAreaInsets.bottom = raise }
                lines.append("tabs \(tabs.tabBar.frame) hidden \(tabs.tabBar.isHidden) bar safe \(tabs.tabBar.safeAreaInsets) tabs safe \(tabs.view.safeAreaInsets) added \(tabs.additionalSafeAreaInsets) page safe \(tabs.selectedViewController?.view.safeAreaInsets ?? .zero)")
                for view in tabs.tabBar.subviews { lines.append("tabs has \(type(of: view)) \(view.frame)") }
            }
            let device = UIDevice.current, traits = window.traitCollection
            lines.append("device model \(device.model) system \(device.systemName) \(device.systemVersion) idiom \(device.userInterfaceIdiom.rawValue) traits idiom \(traits.userInterfaceIdiom.rawValue) width \(traits.horizontalSizeClass.rawValue) height \(traits.verticalSizeClass.rawValue)")
            lines.append("window \(window.frame) safe \(window.safeAreaInsets) screen \(scene.screen.bounds) x\(scene.screen.scale) native \(scene.screen.nativeBounds) x\(scene.screen.nativeScale) orientation \(scene.interfaceOrientation.rawValue) fullscreen \(scene.isFullScreen) scene \(scene.effectiveGeometry)")
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                var controller = window.rootViewController
                while let next = controller?.presentedViewController { controller = next }
                for (who, view) in [("root", window.rootViewController?.view), ("top", controller?.view), ("self", self)] {
                    guard let view else { continue }
                    var regions: [(String, UIView.LayoutRegion)] = [
                        ("plain", .safeArea(cornerAdaptation: nil)), ("horizontal", .safeArea(cornerAdaptation: .horizontal)),
                        ("vertical", .safeArea(cornerAdaptation: .vertical)),
                        ("margins-h", .margins(cornerAdaptation: .horizontal)), ("margins-v", .margins(cornerAdaptation: .vertical))
                    ]
                    #if compiler(>=6.4)
                    if #available(iOS 27.2, *) {
                        regions.append(("bar-top", .bar(onEdge: UIRectEdge.top)))
                        regions.append(("bar-bottom", .bar(onEdge: UIRectEdge.bottom)))
                    }
                    #endif
                    for (name, region) in regions { lines.append("\(who) \(name) \(view.edgeInsets(for: region))") }
                }
            }
            #endif
            try? lines.joined(separator: "\n").write(toFile: file, atomically: true, encoding: .utf8)
        }
    }
}
#endif
