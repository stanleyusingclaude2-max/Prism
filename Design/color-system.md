# Prism 颜色系统

深色界面，只用一种强调色。中性色是带一丝冷调的深墨色：按 OKLCH 色相 255° 设计，色度只有 0.006–0.011（取整到 8 位后，这么低的色度量出的色相会偏几度），亮度每层约增加 0.05，所以层次均匀、不发蓝。原来的中性色越亮越蓝（色度 0.010 → 0.019），两级灰色文字只差 0.044 的亮度。文字分三级，强调色是棱镜标志的冰蓝。

颜色在 `Playit/Resources/Assets.xcassets` 的 color set 中，代码通过 `Theme`（`Playit/Design/Theme.swift`）使用；电脑上传网页的 CSS 变量使用同样的数值。

| 名称 | `Theme` | 值 | OKLCH (L / C / h) | 对 Background | 对 Surface | 对 Raised | 用途 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Background | `Theme.bg` | #08090C | 0.140 / 0.007 / 270° | 1.00 | 1.09 | 1.25 | 页面底色。接近 OLED 的深墨色，让视频缩略图成为主角 |
| Surface | `Theme.surface` | #131519 | 0.195 / 0.009 / 264° | 1.09 | 1.00 | 1.14 | 卡片、列表行 |
| Raised | `Theme.raised` | #1F2226 | 0.251 / 0.009 / 256° | 1.25 | 1.14 | 1.00 | 卡片内的输入区、次要按钮、选中的列表行 |
| Border | `Theme.border` | #2A2E33 | 0.299 / 0.011 / 254° | 1.46 | 1.34 | 1.17 | 次要按钮按下时 |
| Selected | `Theme.uiSelected` | #4E5359 | 0.440 / 0.012 / 253° | 2.57 | 2.35 | 2.06 | 最亮的中性色：分段控件的选中块 |
| Hairline | `Theme.hairline` | #FFFFFF @ 8% | — | — | — | — | 分隔线和卡片边缘：8% 白色，在任何层上看起来一致 |
| TextPrimary | `Theme.text` | #F2F3F5 | 0.964 / 0.003 / 265° | 17.93 | 16.46 | 14.38 | 标题、正文、文件名 |
| Muted | `Theme.muted` | #ABB0B6 | 0.755 / 0.010 / 253° | 9.12 | 8.37 | 7.31 | 二级文字与图标：副标题、取值、列表里的图标 |
| Subtle | `Theme.subtle` | #7F848A | 0.611 / 0.011 / 253° | 5.28 | 4.85 | 4.24 | 三级文字：元数据、计数、说明、每行重复的“更多”按钮 |
| AccentColor | `Theme.accent` | #9ED8FA | 0.854 / 0.076 / 235° | 12.95 | 11.89 | 10.38 | 唯一的强调色（棱镜标志的冰蓝）：主要操作、选中、进度 |
| AccentDeep | `Theme.accentDeep` | #84C3ED | 0.790 / 0.088 / 239° | 10.44 | 9.58 | 8.37 | 主要按钮渐变的下端，形成自上而下的光感 |
| AccentSoft | `Theme.accentSoft` | #122F3F | 0.291 / 0.045 / 235° | 1.43 | 1.31 | 1.14 | 强调色的深色底：网页的状态胶囊和拖入状态 |
| OnAccent | `Theme.onAccent` | #061925 | 0.204 / 0.035 / 239° | 1.11 | 1.02 | 1.12 | 强调色上的文字和图标 |
| Success | `Theme.success` | #96D6B6 | 0.824 / 0.079 / 162° | 11.94 | 10.96 | 9.57 | 完成状态 |
| Danger | `Theme.danger` | #EF9D93 | 0.775 / 0.100 / 27° | 9.40 | 8.63 | 7.54 | 错误与删除 |

强调色上的文字（OnAccent 对 AccentColor）对比度 11.64。三级文字在 Background 和 Surface 上都高于 WCAG AA 的 4.5:1。

## 材质

- **卡片** `surfaceCard()`：Surface 底 + 顶部 4.5% 白色的微光（`Theme.sheen`）+ 0.5 pt Hairline 边线，代替实色边框。圆角是 `Theme.cardRadius`，和系统分组列表的一组一样：iOS 26 起 26 pt，更早 10 pt；主要按钮和次要按钮也用它，普通高度时在 iOS 26 上正好是胶囊形。卡片里的小卡片和缩略图是 10 pt。
- **分组列表行** `surfaceRow()`：Surface 底 + Hairline 分隔线。媒体库的分隔线从文字处开始，不从缩略图开始；它画在行里（`LibraryRow`），选择文件时跟着文字右移，系统的分隔线不会。
- **视频与图片上的控件** `glass()` / `GlassBackground`：超薄材质 + 20–55% 黑色（保证亮画面上白色图标清楚）+ 14% 白色边线。
- **主要操作** `accentFill()` / `AccentFillBackground` / `PrimaryButtonStyle`：AccentColor → AccentDeep 的纵向渐变，上缘一道高光。次要操作 `SecondaryButtonStyle`：Raised 底的卡片。
- **顶部光晕**：只用在电脑上传网页（两层径向渐变：10% 冰蓝、6% 紫）。App 的导航栏保持 Background：iOS 只取工具栏背景渐变的第一个颜色，画成一条和内容之间有明显分界的色带（模拟器截图中导航栏是纯色 #171C25，下面接 #08090C）。
- **播放器遮罩** `Theme.scrimTop` / `scrimBottom`：上下控件后面的黑色渐变。
- **缩略图**：10 pt 连续圆角，0.5 pt Hairline 内边线，时长标签是 58% 黑色胶囊 + 12% 白色边线（列表里每行都有，不用实时模糊以免影响滚动）。图片网格例外：方形格子贴边排列、间隔 2 pt，没有圆角和边线（圆角贴着屏幕边缘像没做完）。

## 使用规则

- 强调色只用于：主要按钮、选中状态、进度和时间轴、开关、导航栏的“＋”和选中的标签。导航栏里的“选择”和设置齿轮用 TextPrimary，看图和播放器里叠在画面上的按钮也用 TextPrimary。列表里的图标用 Muted，并放在同宽（28 pt）的一列里，让每行标题对齐（用明确的 HStack，不用 Label：Label 在选择器行和按钮行里的间距不同），分隔线从标题开始；行尾的值用 Muted，打开菜单的行（`ListPickerRow`）也一样，只有值后面的上下箭头用强调色；“移动到文件夹”这类选择目的地的列表，文字也用 TextPrimary，不用强调色。删除类按钮用 Danger，不用 `role: .destructive` 带出的系统红。
- 同一屏的文字最多三级：TextPrimary → Muted → Subtle。
- 分段控件（`SegmentedPicker`）的底色设为透明。系统总会在底色上再叠一层半透明的灰：底下是 Surface 时轨道成了 (43, 44, 50)，和原来的选中块 #2A2E33（42, 46, 51）几乎一样，看不出选了哪一项；底下是页面时轨道是 (34, 35, 40)，和 Raised 接近。选中块对轨道 2.02:1，选中的文字 7.0:1，未选中的文字用 Muted，7.2:1（原来用 Subtle，在 (43, 44, 50) 上只有 3.7:1）。
- 不再在视图里直接写 `.black.opacity(…)`、`.white.opacity(…)` 作为控件背景，改用上面的材质。
- 只有深色外观（App 各处设置 `preferredColorScheme(.dark)`）。
- 每个面板都用 Background 底和 `surfaceRow()` 行，不用系统分组列表的灰色（USB 说明、已选项目、移动到文件夹都改过来了）。
