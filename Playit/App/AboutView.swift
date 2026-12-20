import SwiftUI
import UIKit

/// The app version and the open-source notices that ship inside the app.
struct AboutView: View {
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
        NavigationStack {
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
                    NavigationLink {
                        LanguagePicker()
                    } label: {
                        LabeledContent {
                            Text(verbatim: language.choice?.nativeName ?? language.current.nativeName)
                                .foregroundStyle(Theme.muted)
                        } label: {
                            rowLabel("语言", systemImage: "globe")
                        }
                    }
                    .accessibilityIdentifier("about.language")
                    .surfaceRow()
                    LabeledContent {
                        Text(version).font(AppTypography.numeric(.body)).foregroundStyle(Theme.muted)
                    } label: {
                        rowLabel("版本", systemImage: "info.circle")
                    }
                    .surfaceRow()
                }
                Section {
                    Link(destination: URL(string: "mailto:\(Self.contactEmail)?subject=Prism%20\(version.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!) {
                        LabeledContent {
                            Text(Self.contactEmail).foregroundStyle(Theme.muted)
                        } label: {
                            rowLabel("反馈邮箱", systemImage: "envelope")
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
                    Text("联系与反馈").font(AppTypography.caption)
                } footer: {
                    Text("长按邮箱地址可以复制。").font(AppTypography.caption)
                }
                Section {
                    licenseLink("第三方组件说明", systemImage: "doc.text", resource: "THIRD-PARTY-NOTICES")
                    licenseLink("MPVKit · libmpv · FFmpeg (LGPL)", systemImage: "play.rectangle", resource: "MPVKit-LICENSE")
                    licenseLink("D-DIN 字体（SIL OFL 1.1）", systemImage: "textformat", resource: "D-DIN-OFL")
                } header: {
                    Text("开源许可").font(AppTypography.caption)
                } footer: {
                    Text("Prism 的播放内核使用以上开源组件。对应源码的获取地址见“第三方组件说明”。")
                        .font(AppTypography.caption)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            // Bar text as plain strings: a localization key in a bar kept its old
            // language when the language changed inside this sheet.
            .navigationTitle(tr("关于 Prism"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.bg, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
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

    private func licenseLink(_ title: LocalizedStringKey, systemImage: String, resource: String) -> some View {
        NavigationLink {
            LicenseTextView(title: title, resource: resource)
        } label: {
            rowLabel(title, systemImage: systemImage)
        }
        .surfaceRow()
    }

    /// Every row has an icon in one column, so the titles line up; "语言" had
    /// one and "版本" below it did not. Icons stay neutral, as in the player's
    /// options.
    private func rowLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Theme.muted)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(Theme.text)
                // In the rows that open a link the separator started under the
                // icon; everywhere else it starts under the title.
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        }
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
    let title: LocalizedStringKey
    let resource: String

    var body: some View {
        ScrollView {
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Theme.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
        }
        .background(Theme.bg)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var text: String {
        guard let url = Bundle.main.url(forResource: resource, withExtension: "txt"),
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return tr("未找到许可文本。")
        }
        return content
    }
}
