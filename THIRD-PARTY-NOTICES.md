# Third-party sources

The application uses the non-GPL `MPVKit` Swift Package product from
https://github.com/mpvkit/MPVKit at revision
`98c3453e252922e3136422da3fbb2e341ed9edc8` (`1.1.0-n9.0.2`).

MPVKit supplies libmpv, FFmpeg, libplacebo, MoltenVK and their codec/rendering
dependencies as binary frameworks. They are static libraries: their code is
linked into the app's executable. The pinned upstream Package.swift identifies
every binary release URL and checksum.

The app shows these files on its page "关于与开源许可", all from
`Playit/Resources/`:

- `THIRD-PARTY-NOTICES.txt`: every component with its version, copyright
  holders and licence, and how to ask for the source code
- `MPVKit-LICENSE.txt`: GNU LGPL version 3
- `LGPL-2.1.txt`: GNU LGPL version 2.1
- `GPL-3.0.txt`: GNU GPL version 3. Nothing in the app is used under it; the
  LGPL version 3 asks for a copy of both
- `Apache-2.0.txt`: Apache License 2.0 with the components under it
- `OTHER-LICENSES.txt`: the notices and licences of all other components
- `Fonts/D-DIN-OFL.txt`: SIL Open Font License 1.1

The licence texts were copied from the sources of the versions that are in the
app. [docs/LGPL-RELEASE-CHECKLIST.md](docs/LGPL-RELEASE-CHECKLIST.md) lists
those versions with their repositories and commits.

This source deliverable is a development project. Before distributing a binary,
keep the corresponding dependency sources and the required relinking materials
for the exact shipped artifacts, and provide them on request. Selecting the LGPL
product does not itself satisfy distribution obligations.

Figma icon vectors were authored for this prism design and exported directly
from the approved file. Test fixtures are synthetic FFmpeg test patterns and
sine-wave audio; they do not contain third-party video content.

## D-DIN typeface

The application bundles the unmodified D-DIN Regular and Bold OpenType fonts
by Datto Inc., distributed under the SIL Open Font License 1.1. The license and
copyright notices are included in `Playit/Resources/Fonts/D-DIN-OFL.txt` and
copied into the application bundle.

- Author's public distribution: https://github.com/amcchord/datto-d-din
- Original font names: `D-DIN` and `D-DIN-Bold`.

The D-DIN files have no Chinese glyphs. iOS supplies the system Chinese fallback
within mixed-language labels; the font files are not modified to invent glyphs.
