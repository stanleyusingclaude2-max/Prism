import SwiftUI
import UIKit

/// A page that opens inside the sheet. By its value: a link that holds the page
/// itself takes it away again when its row leaves the list underneath, as the
/// licences' rows did when the text grew.
private enum AboutPage: Hashable {
    case language
    /// The title is a key of the string catalog.
    case license(title: String, resource: String)
}

/// The app version and the open-source notices that ship inside the app.
struct AboutView: View {
    /// The pages opened in the sheet. The page that shows the sheet keeps them:
    /// in the stack's own keeping they were gone on iOS 26 once the text size
    /// changed, and a licence closed by itself.
    @Binding var path: NavigationPath
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var language = LanguageSettings.shared

    static let contactEmail = "s7anleyzn@gmail.com"

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "—"
        let build = info?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    VStack(spacing: 12) {
                        PrismBrandMark(height: 144)
                            .padding(.top, 12)
                        Text("Prism").font(AppTypography.title2.weight(.semibold)).foregroundStyle(Theme.text)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 4)
                    .listRowBackground(Color.clear)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("about.mark")
                }
                Section {
                    NavigationLink(value: AboutPage.language) {
                        ListValueRow("语言", systemImage: "globe") {
                            Text(verbatim: language.choice?.nativeName ?? language.current.nativeName)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .accessibilityIdentifier("about.language")
                    .surfaceRow()
                    ListValueRow("版本", systemImage: "info.circle") {
                        Text(verbatim: version).foregroundStyle(Theme.muted)
                    }
                    .surfaceRow()
                }
                Section {
                    Link(destination: URL(string: "mailto:\(Self.contactEmail)?subject=Prism%20\(version.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!) {
                        ListValueRow("反馈邮箱", systemImage: "envelope") {
                            // A break after "@" where the address has to wrap,
                            // rather than one letter on a line of its own.
                            Text(verbatim: Self.contactEmail.replacingOccurrences(of: "@", with: "@\u{200B}"))
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    .contextMenu {
                        Button("复制邮箱地址") { UIPasteboard.general.string = Self.contactEmail }
                    }
                    .accessibilityIdentifier("about.email")
                    .surfaceRow()
                    Link(destination: URL(string: "https://stanleyusingclaude2-max.github.io/Prism/support.html")!) {
                        webRow("技术支持", systemImage: "questionmark.circle")
                    }
                    .surfaceRow()
                    Link(destination: URL(string: "https://stanleyusingclaude2-max.github.io/Prism/privacy.html")!) {
                        webRow("隐私政策", systemImage: "hand.raised")
                    }
                    .surfaceRow()
                } header: {
                    Text("联系与反馈").sectionCaption()
                } footer: {
                    Text("长按邮箱地址可以复制。").sectionCaption()
                }
                Section {
                    licenseLink("第三方组件说明", systemImage: "doc.text", resource: "THIRD-PARTY-NOTICES")
                    licenseLink("MPVKit · libmpv · FFmpeg (LGPL)", systemImage: "play.rectangle", resource: "MPVKit-LICENSE")
                    licenseLink("D-DIN 字体（SIL OFL 1.1）", systemImage: "textformat", resource: "D-DIN-OFL")
                } header: {
                    Text("开源许可").sectionCaption()
                } footer: {
                    Text("Prism 的播放内核使用以上开源组件。对应源码的获取地址见“第三方组件说明”。")
                        .sectionCaption()
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .appBar(tr("关于 Prism"))
            .modifier(IdentityNote(name: "about list"))
            .navigationDestination(for: AboutPage.self) { page in
                switch page {
                case .language: LanguagePicker().modifier(IdentityNote(name: "language"))
                case let .license(title, resource): LicenseTextView(title: tr(title), resource: resource)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("完成")) { dismiss() }
                        .accessibilityIdentifier("about.done")
                }
            }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        // The sheet shows a language chosen in it at once.
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.layoutDirection)
        .typesettingLanguage(language.typesettingLanguage)
    }

    private func licenseLink(_ title: String, systemImage: String, resource: String) -> some View {
        NavigationLink(value: AboutPage.license(title: title, resource: resource)) {
            rowLabel(LocalizedStringKey(title), systemImage: systemImage)
        }
        .accessibilityIdentifier("about.license." + resource)
        .surfaceRow()
    }

    /// Every row has an icon in one column, so the titles line up; "语言" had
    /// one and "版本" below it did not. Icons stay neutral, as in the player's
    /// options. In the rows that open a link the separator started under the
    /// icon; `ListRowLabel` starts it under the title everywhere.
    private func rowLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        ListRowLabel(title, systemImage: systemImage)
    }

    /// A page that opens in Safari: the arrow tells it apart from the rows
    /// that open inside the app.
    private func webRow(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 8) {
            rowLabel(title, systemImage: systemImage)
            Spacer(minLength: 8)
            Image(systemName: "arrow.up.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.subtle)
                .flipsForRightToLeftLayoutDirection(true)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}

private struct LicenseTextView: View {
    let title: String
    let resource: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The texts are in English, whichever way the interface runs.
                .environment(\.layoutDirection, .leftToRight)
                .padding(.vertical, 16)
                .insidePageMargins()
        }
        .readingPageMargins()
        .background(Theme.bg)
        .appBar(title)
    }

    private var text: String {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "txt"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return tr("未找到许可文本。")
        }
        return content
    }
}
