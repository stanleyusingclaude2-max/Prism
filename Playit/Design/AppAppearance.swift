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
/// For one run only: writes down what the search field is made of after a change
/// of language, and whether a page is built anew when the text size changes.
@MainActor
enum Experiment {
    static func value(_ flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
    static let notes = value("-prism-notes")
    static let way = value("-prism-way") ?? ""
    private static let start = Date()

    static func log(_ text: String) {
        guard let notes else { return }
        let line = Data(String(format: "%6.2f %@\n", Date().timeIntervalSince(start), text).utf8)
        if let handle = FileHandle(forWritingAtPath: notes) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: URL(fileURLWithPath: notes))
        }
    }

    private static func searchBars(under view: UIView) -> [UISearchBar] {
        if let bar = view as? UISearchBar { return [bar] }
        return view.subviews.flatMap { searchBars(under: $0) }
    }

    static var bars: [UISearchBar] {
        UIApplication.shared.connectedScenes.flatMap { ($0 as? UIWindowScene)?.windows ?? [] }.flatMap { searchBars(under: $0) }
    }

    private static func describe(_ view: UIView?) -> String {
        guard let view else { return "nil" }
        let parent = view.superview.map { String(describing: type(of: $0)) } ?? "nothing"
        var text = "\(type(of: view)) \(view.frame) hidden=\(view.isHidden) alpha=\(view.alpha) in=\(parent)"
        if let picture = view as? UIImageView {
            text += " image=" + (picture.image.map { String(describing: $0.size) } ?? "nil")
        }
        return text
    }

    private static func tree(_ view: UIView, _ depth: Int) {
        guard depth < 5 else { return }
        for child in view.subviews {
            log("      " + String(repeating: "  ", count: depth) + describe(child))
            tree(child, depth + 1)
        }
    }

    static func describe(_ moment: String) {
        guard notes != nil else { return }
        log("\(moment): app=\(UIApplication.shared.userInterfaceLayoutDirection.rawValue) bars=\(bars.count)")
        for bar in bars {
            let field = bar.searchTextField
            log("   bar \(UInt(bitPattern: ObjectIdentifier(bar).hashValue) % 10_000) dir=\(bar.effectiveUserInterfaceLayoutDirection.rawValue) trait=\(bar.traitCollection.layoutDirection.rawValue) own=\(bar.semanticContentAttribute.rawValue) window=\(bar.window != nil)")
            log("   field dir=\(field.effectiveUserInterfaceLayoutDirection.rawValue) trait=\(field.traitCollection.layoutDirection.rawValue) own=\(field.semanticContentAttribute.rawValue) text=\(field.textRect(forBounds: field.bounds)) bounds=\(field.bounds)")
            log("   left mode=\(field.leftViewMode.rawValue) rect=\(field.leftViewRect(forBounds: field.bounds)) \(describe(field.leftView))")
            log("   right mode=\(field.rightViewMode.rawValue) rect=\(field.rightViewRect(forBounds: field.bounds)) \(describe(field.rightView))")
            tree(field, 0)
        }
    }

    static func follow() {
        guard notes != nil else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(50))
            describe("after 0.05")
            try? await Task.sleep(for: .milliseconds(450))
            describe("after 0.5")
            try? await Task.sleep(for: .milliseconds(500))
            for bar in bars {
                let field = bar.searchTextField
                switch way {
                case "image": bar.setImage(UIImage(systemName: "magnifyingglass"), for: .search, state: .normal)
                case "mode": field.leftViewMode = .never; field.leftViewMode = .always
                case "again": let view = field.leftView; field.leftView = nil; field.leftView = view
                case "force": field.semanticContentAttribute = field.traitCollection.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
                case "force-bar": bar.semanticContentAttribute = bar.traitCollection.layoutDirection == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
                case "layout": field.setNeedsLayout(); bar.setNeedsLayout(); bar.layoutIfNeeded()
                default: break
                }
            }
            try? await Task.sleep(for: .milliseconds(600))
            describe("after \(way)")
        }
    }
}

struct IdentityNote: ViewModifier {
    let name: String
    @State private var identity = String(UUID().uuidString.prefix(4))

    func body(content: Content) -> some View {
        content
            .onAppear { Experiment.log("\(name) \(identity) appears") }
            .onDisappear { Experiment.log("\(name) \(identity) disappears") }
    }
}
#endif
