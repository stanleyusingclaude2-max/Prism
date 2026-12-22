# D-DIN typography

The interface uses D-DIN, an open-source DIN-style text family by Datto Inc.

The app bundles the author's unmodified OpenType distribution from
https://github.com/amcchord/datto-d-din under SIL OFL 1.1:

| File | PostScript name | SHA-256 |
| --- | --- | --- |
| D-DIN.otf | D-DIN | 6d67834e2a76646c456c087ce42a6bd6b6b0c85c88dd9918618a8b4c563c2bdf |
| D-DIN-Bold.otf | D-DIN-Bold | b0f96a3730041605b139ca2d15e29a36c55e49058ba2b72ee4d09b5e4ca210c1 |

FontTools inspection confirmed 231 Unicode glyph mappings in each font, with
the complete printable ASCII range. Neither file includes Chinese characters,
so Chinese text uses iOS's Core Text fallback. Latin letters and numbers use
D-DIN within the same string. The original font binaries are unchanged.

`AppTypography` exposes semantic SwiftUI text roles with `.custom(...,
relativeTo:)` for Dynamic Type, and a UIFontMetrics-based UIKit counterpart for
segment and tab text. Semibold/bold roles select the actual bundled bold face.
SF Symbol icons retain their system symbol font.

Titles in the navigation bars are drawn by the app (`appBar`). A title font set
with `UINavigationBar.appearance()` is lost on every page that sets
`toolbarBackground`: SwiftUI then gives the bar an appearance of its own, and
the titles came out in the system font beside buttons in D-DIN.

Six languages use the system font throughout (`AppTypography.usesSystemFont`):
Turkish and Vietnamese, because D-DIN lacks some of their letters; Arabic,
Hindi and Thai, for the line height their marks need; and Russian, whose
letters all come from the system font, so that single Latin words do not stand
out among them. The upload page follows the same list.

D-DIN's vertical metrics (ascender 831, descender 169, line gap 86 per
1000 units) set lines 1.09 em apart; the system font's are about 1.3 em.
Chinese and Japanese drawn by the fallback font at that spacing nearly
touched, and Latin paragraphs looked cramped. `AppTypography.lineSpacing`
adds 3 points between wrapped lines (about 1.3 em for 12–17 pt text), applied
with `appTextStyle()` at the root of every screen and sheet. Languages drawn
in the system font keep its spacing, and the 64-point library rows keep the
font's own spacing so their filename, details and folder still fit.

`UIAppFonts` lists the two filenames at the bundle root, matching the existing
project generator's handling of font resources. After adding these files, run
`python3 scripts/generate-project.py` before the next Xcode build.

Linux checks cover font structure, PostScript names, glyph coverage, license,
Info.plist registration and Swift source syntax. Actual UIFont registration,
mixed Chinese/Latin line layout and accessibility scaling require Xcode/iPhone
verification.
