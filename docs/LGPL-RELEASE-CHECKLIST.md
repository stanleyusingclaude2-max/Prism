# 上架前的 LGPL 合规清单

Prism 链接的是 MPVKit 的非 GPL 产品，其中 libmpv、FFmpeg 等组件使用 LGPL。LGPL 允许在收费 App 中使用，但分发二进制时要满足几项义务。下面是准备上架时需要逐项完成的事情。这份清单不是法律意见；有疑问时请咨询熟悉开源许可的律师。

现状：第 1、2 步在 1.0（Build 33）里已经完成。**第 3、4 步要由你来做，每上架一个版本做一次。**

## 1. 实际打包的组件与许可证（1.0 已核对）

核对的依据是 0.3.17（Build 31）的安装包，1.0 用的是同一个 MPVKit 提交 `98c3453e252922e3136422da3fbb2e341ed9edc8`（`1.1.0-n9.0.2`）：

- **库是静态链接的。**`Prism.app/Frameworks` 里有 27 个框架，但每个只有约 33 KB，是空壳；MPVKit 的二进制是静态库，代码都在 44 MB 的可执行文件 `Prism` 里。所以有哪些组件要看可执行文件的符号表，不能只看 Frameworks；用户也不能靠替换框架来换库，重新链接要用第 4 步的材料。
- **没有 GPL 的部分。**mpv 用 `-Dgpl=false` 构建，FFmpeg 没有打开 `--enable-gpl`（打开了 `--enable-version3`，所以 FFmpeg 按 LGPL v3 或更新版使用）；符号表里也没有 x264、x265、postproc、rubberband，以及 Little CMS 的 GPL 插件。
- 版本和提交按 MPVKit 各构建仓库的脚本和发布页查到，许可证取自该提交里的 LICENSE 和源文件开头的声明。

按 LGPL 使用的库（第 3、4 步的范围）：

| 组件 | 版本 | 源码 | 提交 | 许可证 |
| --- | --- | --- | --- | --- |
| FFmpeg | n9.0.2 | https://github.com/FFmpeg/FFmpeg | `946fcce` | LGPL-3.0+（本次构建的方式） |
| mpv | 0.41.0 | https://github.com/mpv-player/mpv | `41f6a64` | LGPL-2.1+ |
| libplacebo | 7.360.1 | https://github.com/haasn/libplacebo | `cee9b07` | LGPL-2.1+ |
| GnuTLS（含 libunistring） | 3.8.11 | https://github.com/gnutls/gnutls | `b841c70` | LGPL-2.1+（libunistring 为 LGPL-3.0+ 或 GPL-2.0+） |
| libtasn1（在 GnuTLS 里） | 4.20.0 | https://gitlab.com/gnutls/libtasn1 | `6b45b25` | LGPL-2.1+ |
| Nettle（nettle、hogweed） | 3.10 | https://git.lysator.liu.se/nettle/nettle | `b8c841d` | LGPL-3.0+ 或 GPL-2.0+ |
| GMP | 6.2.1 | https://github.com/alisw/GMP | `2bbd527` | LGPL-3.0+ 或 GPL-2.0+ |
| libbluray | 1.4.0 | https://code.videolan.org/videolan/libbluray | `9f07fbb` | LGPL-2.1+ |
| libudfread（在 libbluray 里） | — | https://code.videolan.org/videolan/libudfread | `c3cd5cb` | LGPL-2.1+ |
| FriBidi | 1.0.16 | https://github.com/fribidi/fribidi | `68162ba` | LGPL-2.1+ |
| uchardet | 0.0.8 | https://gitlab.freedesktop.org/uchardet/uchardet | `ae6302a` | MPL-1.1、GPL-2.0 或 LGPL-2.1（按 LGPL 使用） |

其他许可的组件：

| 组件 | 版本 | 提交 | 许可证 |
| --- | --- | --- | --- |
| MoltenVK | 1.4.2 | `db66022` | Apache-2.0 |
| SPIRV-Cross（在 MoltenVK、libplacebo 里） | — | `6c09849`、`2c32b6b` | Apache-2.0 |
| shaderc | 2025.5 | `c4b0af6` | Apache-2.0 |
| SPIRV-Tools（在 shaderc 里） | — | `262bdab` | Apache-2.0 |
| glslang（在 shaderc 里） | — | `7a47e25` | BSD、MIT 等 |
| SPIRV-Headers、Vulkan-Headers | — | `b824a46`、`e3b1eec`、`450bd22` | MIT、Apache-2.0 |
| cereal（在 MoltenVK 里） | — | `a56bad8` | BSD-3-Clause |
| fast_float、glad（在 libplacebo 里） | — | `97b54ca`、`73db193` | MIT |
| OpenSSL | 3.3.5 | `f10934c` | Apache-2.0。只有两个空壳框架，可执行文件里没有它的函数 |
| libass | 0.17.5 | `4a05d81` | ISC |
| FreeType | 2.14.3 | `0a0221a` | FreeType License（或 GPL-2.0，这里按前者） |
| HarfBuzz | 14.2.0 | `b0ffab4` | MIT（旧式） |
| libunibreak | 6.1 | `304585d` | zlib |
| dav1d | 1.5.3 | `b546257` | BSD-2-Clause |
| uavs3d | 1.2 | `0e20d2c` | BSD-3-Clause，见下 |
| libdovi（含 21 个 Rust 包和 Rust 标准库） | 3.3.2 | `4fd2b22` | MIT |
| Little CMS | 2.17 | `5176347` | MIT |

FFmpeg、mpv、libplacebo、GnuTLS、Nettle 里还有一些自带其他声明的文件（BSD、MIT、ISC、zlib、IJG），都列在 App 的许可页里。

### uavs3d：不是 2019 年那一版

uavs3d 换过许可证：2019 年的 1.0 标签（`5914c21`）用的是“Open-Intelligence Open Source License V1.1”，对商业使用另有条件；2020 年的 v1.1 是 BSD 四条款；现在的 1.2（`0e20d2c`，2025-12-13）是普通的 BSD 三条款。

MPVKit 的构建脚本里写着 1.0，但同时设了 `pullLatestVersion = true`，实际取的是默认分支的最新提交。证据在二进制里：MPVKit 链接的 `Libuavs3d.xcframework.zip`（`mpvkit/libuavs3d-build` 1.2.1-fix，SHA-256 `bd5256081486d16c51c868d755bf70266c424b54c895269580de44ec6707f789`，和 MPVKit 的 `Package.swift` 里的校验值相同），iOS 版自带的头文件开头就是 2018–2022 的 BSD 三条款声明。

所以 App 里的这一版可以商用，不需要登记；要做的只有两件：附上版权声明和许可原文（1.0 已附上），以及不拿那几家单位的名义做宣传。许可证没有提到 AVS3 的专利，这里没有查。

## 2. 在 App 内展示许可（1.0 已完成）

“关于与开源许可”（媒体库右上角“设置”菜单，或点左上角的 Prism 标志）里有七页：

| 页 | 文件（`Playit/Resources/`） | 内容 |
| --- | --- | --- |
| 第三方组件说明 | `THIRD-PARTY-NOTICES.txt` | 使用 LGPL 库的说明、组件清单、版权人、源码索取方式 |
| MPVKit · libmpv · FFmpeg (LGPL) | `MPVKit-LICENSE.txt` | GNU LGPL v3 全文 |
| GNU LGPL v2.1 | `LGPL-2.1.txt` | 全文 |
| GNU GPL v3 | `GPL-3.0.txt` | 全文。Prism 没有按 GPL 使用任何部分；LGPL v3 第 4 条要求同时附上它 |
| Apache License 2.0 | `Apache-2.0.txt` | 组件、版权行和全文 |
| MIT · BSD · ISC · zlib · FreeType | `OTHER-LICENSES.txt` | 其余组件的版权声明和许可原文 |
| D-DIN 字体（SIL OFL 1.1） | `Fonts/D-DIN-OFL.txt` | 字体许可 |

`scripts/validate-project.py` 会核对：七页都在 App 里，四份长许可逐字完整，说明里的 MPVKit 提交和工程一致，清单里的每个组件都有对应的许可。

## 3. 提供对应源码（每个上架版本）

- 按第 1 步第一张表，把每个 LGPL 组件在那个提交的完整源码各存一份（连同子模块）。
- 同时存下 MPVKit 本身（`98c3453`）和它的构建仓库：里面有构建脚本和补丁，也属于对应源码。补丁有四处：mpv（在 MPVKit 的 `Sources/BuildScripts/patch/libmpv`）、libbluray（[libbluray-build](https://github.com/mpvkit/libbluray-build)）、MoltenVK（[moltenvk-build](https://github.com/mpvkit/moltenvk-build)）和 uavs3d（[libuavs3d-build](https://github.com/mpvkit/libuavs3d-build)）；公用的构建脚本在 [BuildShared](https://github.com/mpvkit/BuildShared)。
- 不要只记网址：上游的仓库和标签以后可能会没有。
- `THIRD-PARTY-NOTICES.txt` 写的是“可通过 s7anleyzn@gmail.com 向开发者索取”。这是一项承诺：上架后要确实能按请求提供。如果改用下载链接，请同步修改这段文字。

## 4. 保存重新链接材料（每个上架版本）

LGPL 要求用户能够用修改过的库重新链接你的 App。库是静态链接的，所以要留下能重新链接的材料：

- 保存每个上架版本的 App 目标文件（`.o`／静态库）或可重新链接的工程材料，以及对应的构建说明；
- 在源码提供方式中一并说明如何获取这些材料。

具体可接受的形式存在不同解读，建议在第一次上架前确认一次。

## 5. 每次发布时

- 版本号（`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION`）与保存的源码、重新链接材料一一对应。
- MPVKit 固定提交变化时，重新执行第 1、2 步。
