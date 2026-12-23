import SwiftUI

/// Shows its content only if the wait goes on. Most are over before anyone could
/// wonder, and "正在读取…" for a tenth of a second is no more than a flicker.
struct AfterAWait<Content: View, Meanwhile: View>: View {
    private let content: Content
    private let meanwhile: Meanwhile
    @State private var isShown = false

    init(@ViewBuilder content: () -> Content, @ViewBuilder meanwhile: () -> Meanwhile) {
        self.content = content()
        self.meanwhile = meanwhile()
    }

    var body: some View {
        ZStack { if isShown { content.transition(.opacity) } else { meanwhile } }
            .task {
                do { try await Task.sleep(for: .noticeableWait) } catch { return }
                withAnimation(.easeOut(duration: 0.2)) { isShown = true }
            }
    }
}

extension AfterAWait where Meanwhile == EmptyView {
    init(@ViewBuilder content: () -> Content) { self.init(content: content) { EmptyView() } }
}

extension Duration {
    /// Anything shorter needs no word about it.
    static let noticeableWait = Duration.milliseconds(500)
}
