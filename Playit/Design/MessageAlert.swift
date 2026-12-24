import SwiftUI
import UIKit

/// What went wrong in one part of the app, until it has been read.
struct AppMessage {
    let title: LocalizedStringKey
    @Binding var text: String?
}

extension View {
    /// Says what went wrong, one thing at a time, once nothing else is open. For
    /// the app's outermost view: pages that all looked at one message took it from
    /// each other. `waits` holds the messages back.
    func messageAlert(_ messages: [AppMessage], waits: Bool) -> some View {
        modifier(MessageAlert(messages: messages, waits: waits))
    }

    /// Asks before files are deleted. An alert, as nothing deleted comes back. A
    /// confirmation dialog is a bubble on an iPad and, from iOS 26, on an iPhone:
    /// its arrow points at the view the dialog belongs to, and in the middle of
    /// the page that was some other file.
    func fileDeletionAlert(count: Int, isPresented: Binding<Bool>, onDelete: @escaping () -> Void) -> some View {
        alert("删除 \(count) 个文件？", isPresented: isPresented) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive, action: onDelete)
        } message: {
            Text("文件将从 Prism 的本地媒体库中删除，变空的文件夹会自动清理。")
        }
    }
}

extension UIApplication {
    /// The windows' own pages, as far as another page, an alert or a system sheet is
    /// open over them. A search is part of the page it searches.
    var coveredPages: [UIViewController] {
        var covered: [UIViewController] = []
        for case let scene as UIWindowScene in connectedScenes {
            for window in scene.windows where window.windowLevel == .normal {
                guard let page = window.rootViewController else { continue }
                var shown = page.presentedViewController
                while let search = shown as? UISearchController { shown = search.presentedViewController }
                if shown != nil { covered.append(page) }
            }
        }
        return covered
    }
}

/// An import can take minutes and fail while a film plays. SwiftUI closes the film
/// to show an alert, and then the alert went as well before it could be read. So a
/// message waits until the user has closed what is open.
private struct MessageAlert: ViewModifier {
    let messages: [AppMessage]
    let waits: Bool
    @Environment(\.openedFiles) private var openedFiles
    @State private var isShown = false
    @State private var index = 0

    private struct Turn: Equatable {
        let texts: [String?]
        let waits: Bool
        let isShown: Bool
    }

    func body(content: Content) -> some View {
        content
            .alert(messages[index].title, isPresented: $isShown) {
                Button("好", role: .cancel) { messages[index].text = nil }
            } message: {
                Text(messages[index].text ?? "")
            }
            // What another app opens takes the place of a message on the screen.
            .onChange(of: openedFiles) { _, _ in if isShown { messages[index].text = nil } }
            .task(id: Turn(texts: messages.map(\.text), waits: waits, isShown: isShown)) { await showNext() }
    }

    /// Only the button takes a message away. An alert that went for another reason
    /// comes back.
    private func showNext() async {
        if isShown {
            if messages[index].text == nil { isShown = false }
            return
        }
        guard !waits, messages.contains(where: { $0.text != nil }) else { return }
        repeat {
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
        } while !UIApplication.shared.coveredPages.isEmpty
        guard let next = messages.firstIndex(where: { $0.text != nil }) else { return }
        index = next
        isShown = true
    }
}
