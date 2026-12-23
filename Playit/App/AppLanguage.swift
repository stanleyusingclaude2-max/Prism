import Foundation
import ObjectiveC
import PlayitCore
import SwiftUI
import UIKit

/// The languages Prism ships, in the order the language picker lists them.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case french = "fr"
    case german = "de"
    case spanish = "es"
    case portuguese = "pt-BR"
    case italian = "it"
    case russian = "ru"
    case arabic = "ar"
    case hindi = "hi"
    case turkish = "tr"
    case vietnamese = "vi"
    case thai = "th"
    case indonesian = "id"

    var id: String { rawValue }

    /// The language's own name, so it can be found whatever language the app shows.
    var nativeName: String {
        switch self {
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .french: return "Français"
        case .german: return "Deutsch"
        case .spanish: return "Español"
        case .portuguese: return "Português (Brasil)"
        case .italian: return "Italiano"
        case .russian: return "Русский"
        case .arabic: return "العربية"
        case .hindi: return "हिन्दी"
        case .turkish: return "Türkçe"
        case .vietnamese: return "Tiếng Việt"
        case .thai: return "ไทย"
        case .indonesian: return "Bahasa Indonesia"
        }
    }

    var isRightToLeft: Bool { self == .arabic }

    /// The shipped language for a localization or language identifier such as
    /// "zh-Hant-TW", "zh-HK", "pt-PT" or "en-GB".
    static func matching(_ identifier: String) -> AppLanguage? {
        if let exact = AppLanguage(rawValue: identifier) { return exact }
        let language = Locale(identifier: identifier).language
        guard let code = language.languageCode?.identifier else { return nil }
        switch code {
        case "zh":
            if let script = language.script?.identifier {
                return script == "Hant" ? .traditionalChinese : .simplifiedChinese
            }
            let region = language.region?.identifier ?? ""
            return ["TW", "HK", "MO"].contains(region) ? .traditionalChinese : .simplifiedChinese
        case "pt":
            return .portuguese
        default:
            return AppLanguage(rawValue: code)
        }
    }
}

/// The language the app shows, chosen in the app or in iOS Settings.
///
/// The choice is kept where iOS keeps a per-app language (the app's own
/// `AppleLanguages` default), so the picker in the app and "Settings → Prism →
/// Language" always agree. Text drawn by the app switches at once; text drawn
/// by iOS itself (system buttons, the share sheet, file pickers) follows when
/// the app is next opened.
@MainActor
final class LanguageSettings: ObservableObject {
    static let shared = LanguageSettings()

    /// nil follows the language list in iOS Settings.
    @Published private(set) var choice: AppLanguage?
    /// The language strings are looked up in now.
    @Published private(set) var current: AppLanguage
    /// The language the interface was last built in. It catches up with
    /// `current` when the language picker closes (`applyToInterface()`), so a
    /// choice does not tear down the sheet it was made in.
    @Published private(set) var interfaceLanguage: AppLanguage

    private static let defaultsKey = "AppleLanguages"

    private init() {
        choice = Self.storedChoice()
        let launch = Self.launchLanguage()
        current = launch
        interfaceLanguage = launch
        Localizer.shared.use(launch)
    }

    var locale: Locale { Locale(identifier: current.rawValue) }
    /// Line height and line breaking follow this language (taller lines for
    /// Thai, Hindi and Arabic; Chinese and Japanese line-break rules).
    var typesettingLanguage: Locale.Language { Locale.Language(identifier: current.rawValue) }
    /// Follows the interface, not the picker: flipping direction inside the
    /// sheet holding the picker rebuilt its navigation stack and left the
    /// picker. The whole interface turns when it is rebuilt, with the bars.
    var layoutDirection: LayoutDirection { interfaceLanguage.isRightToLeft ? .rightToLeft : .leftToRight }

    /// The language "follow the system" resolves to right now.
    var systemLanguage: AppLanguage { Self.systemLanguage() }

    func choose(_ language: AppLanguage?) {
        let defaults = UserDefaults.standard
        if let language {
            defaults.set([language.rawValue], forKey: Self.defaultsKey)
        } else {
            defaults.removeObject(forKey: Self.defaultsKey)
        }
        choice = language
        let next = language ?? Self.systemLanguage()
        Localizer.shared.use(next)
        current = next
    }

    /// Rebuilds the interface in the chosen language, so text computed in code
    /// is looked up again. Called when the language picker closes.
    func applyToInterface() {
        guard interfaceLanguage != current else { return }
        // Bar fonts depend on the language (AppTypography.usesSystemFont).
        AppAppearance.install()
        interfaceLanguage = current
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes { turn(scene) }
    }

    /// Whether the interface runs the other way than at the launch. UIKit keeps
    /// to the launch in places (`SearchFieldSymbol`).
    var interfaceIsTurned: Bool {
        interfaceLanguage.isRightToLeft != (UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft)
    }

    /// UIKit bars take their direction from the language the app was launched
    /// in, unless the scene says otherwise.
    func turn(_ scene: UIWindowScene) {
        let direction: UITraitEnvironmentLayoutDirection = interfaceLanguage.isRightToLeft ? .rightToLeft : .leftToRight
        guard scene.traitCollection.layoutDirection != direction else { return }
        scene.traitOverrides.layoutDirection = direction
    }

    /// The app's own setting. `UserDefaults.standard` alone would also return
    /// the system-wide list.
    private static func storedChoice() -> AppLanguage? {
        guard let identifier = Bundle.main.bundleIdentifier,
              let list = UserDefaults.standard.persistentDomain(forName: identifier)?[defaultsKey] as? [String],
              let first = list.first else { return nil }
        return AppLanguage.matching(first)
    }

    /// What iOS picked at launch from the app's setting, launch arguments or
    /// the system list.
    private static func launchLanguage() -> AppLanguage {
        Bundle.main.preferredLocalizations.lazy.compactMap(AppLanguage.matching).first ?? .english
    }

    /// The system's preferred languages matched against the shipped ones. Read
    /// after the app's own setting is removed, this is the system-wide list.
    private static func systemLanguage() -> AppLanguage {
        let preferred = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? Locale.preferredLanguages
        let shipped = Bundle.main.localizations.filter { $0 != "Base" }
        return Bundle.preferredLocalizations(from: shipped, forPreferences: preferred)
            .lazy.compactMap(AppLanguage.matching).first ?? .english
    }
}

/// Looks strings up in the app's current language, from any thread.
final class Localizer: @unchecked Sendable {
    static let shared = Localizer()

    private let lock = NSLock()
    private var bundle: Bundle = .main
    private var locale = Locale.current
    private var current = AppLanguage.english
    private var launch: AppLanguage?

    func use(_ language: AppLanguage) {
        let languageBundle = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
        lock.withLock {
            bundle = languageBundle ?? .main
            locale = Locale(identifier: language.rawValue)
            current = language
            if launch == nil { launch = language }
        }
        _ = LanguageOverrideBundle.installed
    }

    func string(_ key: String) -> String {
        lock.withLock { bundle }.localizedString(forKey: key, value: key, table: nil)
    }

    var formattingLocale: Locale { lock.withLock { locale } }

    /// The language text is looked up in now.
    var language: AppLanguage { lock.withLock { current } }

    /// Whether another language was chosen since the app was opened. The words of
    /// some system formatters stay in the one it was opened in.
    var languageHasChanged: Bool { lock.withLock { launch != nil && launch != current } }

    /// The language's own bundle, or nil while that is the main bundle itself.
    fileprivate var languageBundle: Bundle? {
        lock.withLock { bundle === Bundle.main ? nil : bundle }
    }
}

/// Routes the main bundle's lookups (`String(localized:)`, `NSLocalizedString`
/// and anything else that asks `Bundle.main`) to the language chosen in the app,
/// so they switch together with SwiftUI text without relaunching. It keeps no
/// state of its own (Localizer guards the language with a lock), so it can
/// restate the Sendable conformance Bundle declares.
private final class LanguageOverrideBundle: Bundle, @unchecked Sendable {
    static let installed: Void = { object_setClass(Bundle.main, LanguageOverrideBundle.self) }()

    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        if let bundle = Localizer.shared.languageBundle {
            return bundle.localizedString(forKey: key, value: value, table: tableName)
        }
        return super.localizedString(forKey: key, value: value, table: tableName)
    }
}

/// The text for `key` in the app's language. The key is the Simplified Chinese
/// source text, with printf placeholders such as `%@` and `%lld` for arguments.
func tr(_ key: String, _ arguments: CVarArg...) -> String {
    let format = Localizer.shared.string(key)
    guard !arguments.isEmpty else { return format }
    return String(format: format, locale: Localizer.shared.formattingLocale, arguments: arguments)
}

/// A message for an error, in the app's language where Prism wrote the text.
func userMessage(for error: Error) -> String {
    guard let error = error as? MediaLibraryError else { return error.localizedDescription }
    switch error {
    case .invalidPath: return tr("文件路径无效，无法访问媒体库之外的位置。")
    case .invalidName: return tr("名称不能为空，也不能包含斜杠或使用隐藏文件名称。")
    case .nameTooLong: return tr("名称太长，请缩短后重试。")
    case .unsupportedFile: return tr("此文件不是支持导入的视频或图片。")
    case .fileChanged: return tr("文件已更改，请重新选择。")
    case .fileNotFound: return tr("文件已被移动或删除，请刷新媒体库。")
    case .destinationExists(let name): return tr("目标位置已存在“%@”，请使用其他名称。", name)
    case .sourceIsDestination: return tr("文件已经在此位置。")
    case .insufficientSpace: return tr("手机剩余空间不足，请释放空间后重试。")
    }
}

/// Lists every shipped language under its own name, with "follow the system"
/// first. The picker switches at once; the rest of the interface is rebuilt in
/// the new language when the sheet holding the picker closes.
struct LanguagePicker: View {
    @ObservedObject private var settings = LanguageSettings.shared
    /// How often the list was sent to the chosen language.
    @State private var scrolls = 0

    var body: some View {
        ScrollViewReader { page in
            list
                .onChange(of: scrolls) { _, _ in page.scrollTo(identifier(of: settings.choice), anchor: nil) }
                // The rows are higher in some languages: in Arabic the one just
                // tapped slid below the screen. More than once, for the reason
                // given in `PlaybackQueueView`.
                .onChange(of: settings.current) { _, _ in
                    Task {
                        for _ in 0..<5 {
                            scrolls += 1
                            try? await Task.sleep(for: .milliseconds(50))
                        }
                    }
                }
        }
    }

    private func identifier(of language: AppLanguage?) -> String { "language." + (language?.rawValue ?? "system") }

    private var list: some View {
        List {
            Section {
                row(for: nil) {
                    Text("跟随系统")
                } subtitle: {
                    Text(verbatim: settings.systemLanguage.nativeName)
                }
            }
            Section {
                ForEach(AppLanguage.allCases) { language in
                    row(for: language) {
                        Text(verbatim: language.nativeName)
                    } subtitle: {
                        if language != settings.current,
                           let name = settings.locale.localizedString(forIdentifier: language.rawValue) {
                            Text(verbatim: name)
                        }
                    }
                }
            } footer: {
                Text("App 里的文字会立即切换；系统提供的按钮和面板在下次打开 App 时切换。")
                    .sectionCaption()
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        // Here rather than in LanguageSheet, so the page opened from 关于 has
        // the same bar as the sheet.
        .appBar(tr("语言"))
    }

    /// The row of a language, or of the system's choice.
    private func row<Title: View, Subtitle: View>(
        for language: AppLanguage?, @ViewBuilder title: () -> Title, @ViewBuilder subtitle: () -> Subtitle
    ) -> some View {
        let selected = settings.choice == language
        return Button { settings.choose(language) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    title().foregroundStyle(Theme.text)
                    subtitle().font(AppTypography.caption).foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark").foregroundStyle(Theme.accent).accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .surfaceRow()
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier(of: language))
        .id(identifier(of: language))
    }
}

/// The language picker on its own, opened from the library's settings menu.
struct LanguageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var settings = LanguageSettings.shared

    var body: some View {
        NavigationStack {
            LanguagePicker()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(tr("完成")) { dismiss() }.accessibilityIdentifier("language.done")
                    }
                }
        }
        .appTextStyle()
        .foregroundStyle(Theme.text)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        // The sheet shows a language chosen in it at once.
        .environment(\.locale, settings.locale)
        .environment(\.layoutDirection, settings.layoutDirection)
        .typesettingLanguage(settings.typesettingLanguage)
    }
}
