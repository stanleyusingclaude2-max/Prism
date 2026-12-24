import SwiftUI
import UIKit

/// Prism's colours: deep ink neutrals with even lightness steps and a whisper
/// of cool tint, three text levels, and one accent, the ice blue of the
/// prism mark. Values and contrast ratios are in Design/color-system.md.
enum Theme {
    static let bg = Color("Background")
    static let surface = Color("Surface")
    static let raised = Color("Raised")
    static let border = Color("Border")
    /// Edges and separators: white at 8%, so they read alike on every layer.
    static let hairline = Color("Hairline")
    static let text = Color("TextPrimary")
    /// Secondary text and icons: subtitles, values, controls in lists.
    static let muted = Color("Muted")
    /// Tertiary text: metadata, counts, captions.
    static let subtle = Color("Subtle")
    // Resolve the brand asset directly. Color.accentColor reads the current
    // environment tint and can otherwise resolve to iOS blue at presentation boundaries.
    static let accent = Color("AccentColor")
    static let accentDeep = Color("AccentDeep")
    static let uiAccent = UIColor(named: "AccentColor") ?? UIColor(red: 158 / 255, green: 216 / 255, blue: 250 / 255, alpha: 1)
    /// The chosen part of a segmented control, the lightest neutral.
    static let uiSelected = UIColor(named: "Selected") ?? UIColor(red: 78 / 255, green: 83 / 255, blue: 89 / 255, alpha: 1)
    static let onAccent = Color("OnAccent")
    static let accentSoft = Color("AccentSoft")
    static let success = Color("Success")
    static let danger = Color("Danger")

    /// Primary actions: the accent lit from the top, like the prism mark.
    static let accentFill = LinearGradient(colors: [accent, accentDeep], startPoint: .top, endPoint: .bottom)

    /// A faint light across the top of a card or button.
    static let sheen = LinearGradient(
        stops: [.init(color: .white.opacity(0.045), location: 0), .init(color: .white.opacity(0), location: 0.55)],
        startPoint: .top, endPoint: .bottom)

    /// Scrims behind the player's top and bottom controls.
    static let scrimTop = LinearGradient(colors: [.black.opacity(0.68), .clear], startPoint: .top, endPoint: .bottom)
    static let scrimBottom = LinearGradient(colors: [.clear, .black.opacity(0.82)], startPoint: .top, endPoint: .bottom)

    /// How round cards and the buttons between them are: as the groups of the
    /// system's lists, which stand on the pages around them. iOS 26 made those
    /// much rounder, and with this radius a button of the usual height is a
    /// capsule there, as the system's own buttons are.
    static let cardRadius: CGFloat = {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) { return 26 }
        #endif
        return 10
    }()
}

extension View {
    /// A card on the background: surface fill, a faint sheen at the top and a
    /// hairline edge, instead of a solid border.
    func surfaceCard(cornerRadius: CGFloat = Theme.cardRadius, fill: Color = Theme.surface) -> some View {
        background {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            shape.fill(fill)
                .overlay(shape.fill(Theme.sheen))
                .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
        }
    }

    /// A row of a grouped list: surface background and hairline separators.
    func surfaceRow(_ fill: Color = Theme.surface) -> some View {
        listRowBackground(fill).listRowSeparatorTint(Theme.hairline)
    }

    /// Controls over video and photos: frosted dark glass with a hairline edge.
    func glass<S: InsettableShape>(_ shape: S, darkness: Double = 0.3) -> some View {
        background(GlassBackground(shape: shape, darkness: darkness))
    }

    /// The primary action's fill, with a highlight on its upper edge.
    func accentFill<S: InsettableShape>(_ shape: S) -> some View {
        background(AccentFillBackground(shape: shape))
    }
}

/// Frosted dark glass for controls over video and photos. The tint keeps white
/// symbols legible over bright frames; the hairline separates it from dark ones.
struct GlassBackground<S: InsettableShape>: View {
    let shape: S
    var darkness: Double = 0.3

    var body: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill(Color.black.opacity(darkness)))
            .overlay(shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
    }
}

/// The accent lit from the top, with a highlight on the upper edge, for the
/// primary action and selected states.
struct AccentFillBackground<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        shape.fill(Theme.accentFill)
            .overlay(shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0)], startPoint: .top, endPoint: .center),
                lineWidth: 0.75))
    }
}

/// The main action on a screen: the accent lit from the top.
///
/// The minimum height decides at the usual text sizes. The padding above and
/// below the title counts from about twice that size on, where the title
/// otherwise reached the button's edges.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.subheadline.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .accentFill(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.78 : 1) : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

/// Actions beside the main one: a raised surface with a hairline edge.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTypography.subheadline)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .surfaceCard(fill: configuration.isPressed ? Theme.border : Theme.raised)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

/// A round button over video and photos.
struct ChromeIconButtonStyle: ButtonStyle {
    var prominent = false
    var diameter: CGFloat = 44
    var quiet = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: diameter, height: diameter)
            .foregroundStyle(prominent ? Theme.onAccent : Theme.text)
            .background {
                if prominent { AccentFillBackground(shape: Circle()) } else if !quiet { GlassBackground(shape: Circle(), darkness: 0.2) }
            }
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
            // The corners belong to the button too. A touch there went to the
            // picture, and that hid the controls.
            .contentShape(Rectangle())
    }
}

extension View {
    /// Room for a finger around a button's label. Only what is drawn takes a
    /// touch: an empty frame does not, nor one that is set on the button
    /// itself. The library's layout button took none beside its 15-point symbol.
    func touchArea(minWidth: CGFloat? = nil) -> some View {
        frame(minWidth: minWidth, minHeight: 44).contentShape(Rectangle())
    }

    /// A name or a place in a list, cut in the middle where it is too long: the
    /// end tells one part from the next. A line holds only a few letters of the
    /// accessibility text sizes, so one more is allowed there. At the largest
    /// "本地媒体库" was cut down to its first and its last character.
    func nameLines(_ usual: Int, atLargeText: Int? = nil) -> some View {
        modifier(NameLines(usual: usual, atLargeText: atLargeText ?? usual + 1))
    }
}

private struct NameLines: ViewModifier {
    let usual: Int
    let atLargeText: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? atLargeText : usual)
            .truncationMode(.middle)
    }
}

/// One of the app's own icons. Beside a text it can grow with that text's
/// style, as the system's symbols do; in a round button it keeps its size.
struct DesignIcon: View {
    private let name: String
    private let size: CGFloat
    private let growsWithText: Bool
    @ScaledMetric private var scaledSize: CGFloat

    init(name: String, size: CGFloat = 22, growsWith style: Font.TextStyle? = nil) {
        self.name = name
        self.size = size
        growsWithText = style != nil
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: style ?? .body)
    }

    /// Never so large that the text loses much of its line.
    private var side: CGFloat { growsWithText ? min(scaledSize, size * 1.75) : size }

    var body: some View {
        Image(name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

enum MediaFormatting {
    /// "0:33", "12:05", "1:02:03"; milliseconds are for paused inspection only.
    static func time(_ seconds: Double, milliseconds: Bool = false) -> String {
        guard seconds.isFinite, seconds >= 0,
              let totalMilliseconds = Int(exactly: (seconds * 1_000).rounded(.down)) else {
            return milliseconds ? "0:00.000" : "0:00"
        }
        let whole = totalMilliseconds / 1_000
        let prefix = whole >= 3_600
            ? String(format: "%d:%02d:%02d", whole / 3_600, whole / 60 % 60, whole % 60)
            : String(format: "%d:%02d", whole / 60, whole % 60)
        return milliseconds ? prefix + String(format: ".%03d", totalMilliseconds % 1_000) : prefix
    }

    /// "1 minute, 23.5 seconds", for VoiceOver: "1:23" sounds like a time of day.
    static func spokenTime(_ seconds: Double, milliseconds: Bool = false) -> String {
        guard seconds.isFinite, seconds >= 0, let total = Int64(exactly: (seconds * 1_000).rounded(.down)) else {
            return spokenTime(0)
        }
        return Duration.milliseconds(milliseconds ? total : total / 1_000 * 1_000)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide,
                              fractionalPart: milliseconds ? .init(lengthLimits: 0...3) : .hide)
                .locale(Localizer.shared.formattingLocale))
    }

    /// "1.5" or "29.97", with a comma in the languages that write one.
    static func decimal(_ value: Double) -> String {
        let text = String(format: "%g", value)
        guard Localizer.shared.formattingLocale.decimalSeparator == "," else { return text }
        return text.replacingOccurrences(of: ".", with: ",")
    }

    /// "1.5×"
    static func speed(_ rate: Double) -> String { decimal(rate) + "×" }

    /// "24.5 MB", whose number and unit stay on one line.
    static func bytes(_ count: Int64) -> String {
        let text: String
        if Localizer.shared.languageHasChanged {
            // ByteCountFormatter keeps to the language the app was opened in:
            // after Arabic, the sizes in English still ended in Arabic letters.
            let locale = Locale(identifier: Localizer.shared.language.rawValue + "@numbers=latn")
            text = count.formatted(.byteCount(style: .file, spellsOutZero: false).locale(locale))
                .replacingOccurrences(of: "kB", with: "KB")
        } else {
            text = ByteCountFormatter.string(fromByteCount: count, countStyle: .file)
        }
        return text.replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    /// "MOV · 1080p · 24 MB". Right to left, the parts follow one another from
    /// the right, each in its own direction. Without the marks the line took
    /// the direction of its first letters, and "201 ك.ب." ended at the wrong
    /// side of its unit.
    static func details(_ parts: [String]) -> String {
        // Where the line has to break, it breaks after a dot, not before it.
        let separator = "\u{00A0}· "
        guard Localizer.shared.language.isRightToLeft else { return parts.joined(separator: separator) }
        return "\u{200F}" + parts.map { "\u{2068}" + $0 + "\u{2069}" }.joined(separator: separator)
    }

    /// A file name that may break before its extension, for the accessibility
    /// text sizes: "sample-rotated.mov" ended with a "v" on a line of its own.
    static func breakable(_ filename: String) -> String {
        guard let dot = filename.lastIndex(of: "."), dot != filename.startIndex else { return filename }
        return String(filename[..<dot]) + "\u{200B}" + String(filename[dot...])
    }
}
