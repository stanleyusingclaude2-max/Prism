import SwiftUI
import UIKit

/// D-DIN (Datto Inc., SIL OFL 1.1) is the app's text family. The bundled, unmodified
/// open-source fonts cover Latin text and numbers; Core Text supplies the system
/// fonts for characters outside that font's glyph repertoire (Chinese, Japanese,
/// Korean).
enum AppTypography {
    static let regularName = "D-DIN"
    static let boldName = "D-DIN-Bold"

    /// Languages drawn in the system font throughout. D-DIN lacks letters that
    /// Turkish (ğ, ş, İ) and Vietnamese (ơ, ư, most tone marks) use in nearly
    /// every word, which would mix two typefaces letter by letter. Arabic,
    /// Devanagari and Thai stack marks above and below the line; with D-DIN as
    /// the primary font their lines were spaced by D-DIN's short ascent and
    /// descent and nearly touched. Russian has all its letters from the system
    /// font already, and the odd Latin word among them ("E-mail для отзывов")
    /// stood out in D-DIN's narrower and lighter ones.
    static var usesSystemFont: Bool {
        switch Localizer.shared.language {
        case .turkish, .vietnamese, .arabic, .hindi, .thai, .russian: return true
        default: return false
        }
    }

    static var largeTitle: Font { font(size: 34, weight: .bold, relativeTo: .largeTitle) }
    static var title: Font { font(size: 28, relativeTo: .title) }
    static var title2: Font { font(size: 22, relativeTo: .title2) }
    static var title3: Font { font(size: 20, relativeTo: .title3) }
    static var headline: Font { font(size: 17, weight: .semibold, relativeTo: .headline) }
    static var subheadline: Font { font(size: 15, relativeTo: .subheadline) }
    static var body: Font { font(size: 17, relativeTo: .body) }
    static var callout: Font { font(size: 16, relativeTo: .callout) }
    static var footnote: Font { font(size: 13, relativeTo: .footnote) }
    static var caption: Font { font(size: 12, relativeTo: .caption) }
    static var caption2: Font { font(size: 11, relativeTo: .caption2) }
    static var wordmark: Font { font(size: 32, weight: .bold, relativeTo: .largeTitle) }

    /// Extra space between the lines of wrapped text. D-DIN's lines are
    /// 1.09 em apart and the system font's about 1.3 em, so two lines of
    /// Chinese or Japanese (drawn by the system's fallback font at D-DIN's
    /// spacing) nearly touched, and Latin paragraphs looked cramped. 3 points
    /// brings 12–17 pt text to about 1.3 em. The system-font languages keep
    /// their own spacing. A single line is not affected.
    static var lineSpacing: CGFloat { usesSystemFont ? 0 : 3 }

    /// Fixed-width system numerals for times, counters and addresses. D-DIN's
    /// figures are proportional ("1" is 36% narrower than "8") and the font has
    /// no `tnum` feature, so `.monospacedDigit()` cannot steady it.
    static func numeric(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .default, weight: weight).monospacedDigit()
    }

    /// Uses a real bundled bold face for heavier roles. `relativeTo` retains
    /// Dynamic Type instead of fixing every label to its Figma point size.
    static func font(size: CGFloat, weight: Font.Weight = .regular, relativeTo: Font.TextStyle = .body) -> Font {
        // Each size above is the system default of its text style.
        if usesSystemFont { return .system(relativeTo, design: .default, weight: weight) }
        let name: String
        switch weight {
        case .semibold, .bold, .heavy, .black:
            name = boldName
        default:
            name = regularName
        }
        return .custom(name, size: size, relativeTo: relativeTo)
    }

    /// Matching font for the UIKit-backed tab labels, up to a size that still
    /// fits. SwiftUI content should use the semantic Font properties.
    static func uiFont(for style: UIFont.TextStyle, weight: UIFont.Weight = .regular, upTo maximum: CGFloat) -> UIFont {
        let defaultTraits = UITraitCollection(preferredContentSizeCategory: .large)
        let pointSize = UIFont.preferredFont(forTextStyle: style, compatibleWith: defaultTraits).pointSize
        return UIFontMetrics(forTextStyle: style)
            .scaledFont(for: uiFont(ofSize: pointSize, weight: weight), maximumPointSize: maximum)
    }

    /// For a search field. With the app's own font it keeps its height at every
    /// text size, 44 points from iOS 26 and 36 before, and larger text was cut
    /// off above and below. With the system's it grows with the text.
    static func searchField(at textSize: DynamicTypeSize) -> Font {
        // 33 points of text at the most, or 28.
        let largest: DynamicTypeSize
        if #available(iOS 26.0, *) { largest = .accessibility2 } else { largest = .accessibility1 }
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(textSize, largest)))
        guard usesSystemFont else {
            let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: traits)
            return .custom(regularName, fixedSize: size)
        }
        // Not `.system(size:)`: a system font that belongs to no text style
        // makes the field half as high again, 62 points or 51.
        return Font(UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits) as CTFont)
    }

    /// The font at exactly this size, for a control that works out its own.
    static func uiFont(ofSize size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let name = weight.rawValue >= UIFont.Weight.semibold.rawValue ? boldName : regularName
        let custom = usesSystemFont ? nil : UIFont(name: name, size: size)
        return custom ?? UIFont.systemFont(ofSize: size, weight: weight)
    }
}

extension View {
    /// The body font and line spacing, set at the root of each screen and
    /// sheet (a full-screen cover does not inherit them).
    func appTextStyle() -> some View {
        font(AppTypography.body).lineSpacing(AppTypography.lineSpacing)
    }

    /// The heading above a section of a grouped list and the note below it, a
    /// level under the white titles of its rows. They took the white that the
    /// sheets set for everything in them. Before iOS 26 the system also wrote the
    /// headings in capitals: "MAC" for "Mac", and whole lines in German.
    func sectionCaption(_ tint: Color = Theme.muted) -> some View {
        font(AppTypography.caption).foregroundStyle(tint).textCase(nil)
    }
}
