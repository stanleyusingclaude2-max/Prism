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
