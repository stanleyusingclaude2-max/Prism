# Prism 0.3.16（Build 30）验证记录

基于 0.3.15（Build 29）。这次补上文件夹缺的几件事（改名、移动、从电脑整个传进来），加上在看图和播放时直接删除，让扫描媒体库更快，并修了接连收文件时列表不更新、拒收时原因会丢、列表更新时点击落空的问题（第 8～10 条）。解码和渲染没有改。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 真机上测过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 改动与依据

1. **文件夹改名**　以前只有新建和删除，建好以后名字就定了。磁盘上只改文件夹自己的名字（`MediaLibraryRepository.renameFolder`），里面的文件不动；索引里的路径一起换（`MediaRelocation`），播放位置、导入时间、时长和尺寸都留着。名称的规则和新建文件夹一样；有同名的文件夹或文件时说明原因，什么都不动。
2. **文件夹移动**　`move(folders:items:to:)` 把文件夹和文件当作一次操作：先查完所有目标，有一个重名就都不动；移到一半出错时，已经移走的放回原处。文件夹不能移进自己或自己的子文件夹，目标列表里不列出它们。勾选了文件夹、又勾选了里面的文件时，只移动文件夹。
3. **移动时新建文件夹**　「移动到文件夹」第一行是「新建文件夹」，建在当前打开的文件夹里。文件夹和移动是一步：移动没有成功时，新文件夹也不留下，勾选的内容还在。起名字的地方是移动页面里的下一页，键盘自己出来，点「创建」或键盘上的「完成」都行；名字已经有了或不能用时，就在这一页说明，改了再点，不用从头再来。先前用的是和媒体库里一样的提示框，叠在移动页面上面，iOS 17.5 上没有问题，iOS 26.4 的模拟器上却不能用：填了名字，「创建」仍是灰的（51474253713）；改成一直可以点以后，点了只关掉提示框，没有移动，也没有任何说明（51478204619）。媒体库里同样的提示框正常，没有输入框的删除提示框叠在播放页的「更多」上也正常。系统里的原因没有查清，所以不再把带输入框的提示框叠在弹出的页面上。换成这一页以后，iOS 26.4 上走完了整个流程（51484360863）。
4. **列表跟着一起变**　改名、移动或删除完成以后，文件夹、文件和标题在同一刻换成新的路径，或一起消失，不等重新扫描；下层没有显示的页面也一起换，返回时不会先看到旧名字。第一次在 iOS 18.5 上跑的录屏里，标题已经换了，文件要等下一次查询，下面多出一行旧的位置，留了 0.2 秒以上；现在页面上的文件也跟着一起换。文件夹空了以后关掉的页面，滑走时保持原样，不会中途变成“文件夹是空的”。正在导入到这个文件夹的文件，改名以后继续放进新的文件夹。缩略图的缓存改按文件编号记，改名和移动以后不用重新解码。移进刚新建的文件夹时，新文件夹连同里面的数量也在同一刻出现：iOS 17.5 的录屏里，原来那一行先消失，约 0.2 秒以后新文件夹才插进来，下面的行往上跳又跳回来。多选移动或删除以后，多选也在同一刻结束：iOS 26.4 的录屏里（51484360863），行已经不在了，底部的「已选 2 项」还留约 0.2 秒，要等重新扫描完才收起，文件越多留得越久。
5. **从电脑传整个文件夹**　上传网页能拖入文件夹，或点「选择文件夹」。每个文件带上所在文件夹的路径（`folder` 参数），手机逐级检查名称，和文件名同一套规则，出不了媒体库；文件夹在第一个文件收完时才建，传输失败不会留下空文件夹。隐藏文件不传，其他格式跳过，并写明跳过了几个。
6. **看着就能删**　看图片时底部右侧有删除按钮，看视频时「更多」最后一行是「删除视频」，都先弹出和媒体库一样的提示框。删除以后接着显示下一个，在最后一个上时显示前一个，只有一个时关闭。文件和媒体库里的删除走同一条路（删除日志、清理空文件夹）。从别的 App 打开的视频没有这一行，那不是 Prism 的文件。字号很大时，图片下方的信息原来和删除按钮抢地方，折成四行，变成一个圆；现在两者并排，信息用得上另一边空着的位置。
7. **扫描更快**　每次回到前台、导入、删除以后都要扫描媒体库，以前每个文件要向系统问好几次。现在一次读完一个文件夹里需要的属性。本机 Linux 上用随机生成的库测，改之前 → 改之后：2,000 个文件都在根目录，329 → 152 毫秒；2,000 个文件分在 40 个文件夹，625 → 205 毫秒；10,000 个文件分在 100 个文件夹，3,110 → 988 毫秒；同样 10,000 个文件，打开 App 时清理空文件夹 2,466 → 588 毫秒。手机上的秒数会不一样，没有测。
8. **接连收文件时列表不更新**　每收到一个文件就扫描一次媒体库；扫描到一半又来了新文件，这次的结果就作废重来。文件来得比扫描快时，列表一直不更新，直到最后一个传完，手机也一直在扫描。以前就是这样，能传整个文件夹以后更容易碰到。现在第一个文件马上扫描，之后每次扫完歇它用时的四倍再扫（`PacedWork`）。本机 Linux 上用同样的步骤模拟：媒体库有 2,000 个文件，每 40 毫秒来一个，8.2 秒里列表从更新 0 次变为 8 次，处理器从一直占满一个核变为 22%；有 10,000 个文件时，每 100 毫秒来一个，10.1 秒里从 0 次变为 2 次。最后一个文件到了以后，都在约 1 秒内看得到全部。
9. **拒收时说得清原因**　在 iOS 17.5 的模拟器上，手机拒绝一个上传（文件夹路径指到媒体库外面）时，测试没有读到原因，只看到连接断了。手机回答完就立刻挂断，而对方还在发文件，这时系统会丢掉对方还没读到的回答（[RFC 9112 第 9.6 节](https://www.rfc-editor.org/rfc/rfc9112.html#section-9.6)）。网页会当成连接中断，整个队列停下；重新连接以后又从这个文件开始，后面的一直传不了。能传整个文件夹以后，名称五花八门，更容易碰到。现在手机拒绝以后先把对方还在发的内容收完再挂断，最多 10 秒；网页在发送每个文件之前也先问名称能不能用，不能用的直接标为失败，写明原因，接着传下一个。以前只在空间不够时这样先问。Linux 上的 Chromium 在手机立刻挂断时也读得到原因，丢失的情况只在模拟器的测试里见到。
10. **列表更新时点击不落空**　iOS 26.4 上跑各语言截图时，有一次点「选择」没有反应：录屏里按钮亮了一下，没有进入多选（51474489590）。列表每重新读一次，「选择」「全选」「移动」「删除」就停用一小会儿，勾选文件也不算数，等新的结果出来才恢复。导入和接收文件时不断重新读，手指按着按钮时正好碰到，这一下就白点了。新增的测试让列表每 0.25 秒重新读一次，再连续三遍选择、勾选、全选、打开移动页面和结束：改之前的代码第一次点「选择」就没有反应，录屏里和那次一样（51482031940）。现在重新读同一个列表时照常能点，只有换了分类、搜索或排序时才等新的结果；同样的测试三遍都一次点中，录屏里按钮的亮度也不再跟着刷新变化（51484360863）。

## 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 本机 Linux（Swift 6.0.3）286 项，0 失败，1 项跳过（只能在 macOS 上测的照片格式）。新增的 `PacedWorkTests` 覆盖接连到来的文件，`FolderChangesTests` 覆盖改名、移动、重名、失败时放回、名称太长、符号链接、路径跟随和删除 |
| PlayitTransferCore | 本机 Linux 上 23 项，0 失败，新增的两项覆盖文件夹路径 |
| 上传网页 | `node --test scripts/test-upload-page.cjs` 24 项通过；另外在 Chromium 里拖入带子文件夹的真实文件夹，一次选 230 个文件，再让模拟的手机拒绝一个名称，后面的文件照常传完 |
| Swift 语法 | tree-sitter 语法检查 103 个 Swift 文件，0 个错误 |
| 本地化 | 17 种语言各 402 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，App 和 UI 测试的版本都是 0.3.16（30），都只支持 iPhone |
| iOS 构建与测试 | GitHub Actions，见下表 |

## GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [51469902428](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51469902428) | 025efe5 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，新功能 5 项，全程录屏，4 项通过：重名时只提示一次、次级页面截图、看图片时删除、看视频时删除。「文件夹改名和移动」停在测试自己的一处检查上：它拿标题的宽度和 100 点比，是按长名字写的，两个字的“清晨”只有 34 点宽；测试改好了。同一段录屏里看到真问题：打开着的文件夹改名以后，标题已经是“清晨”，两个文件下面多出一行旧位置“春天 / 第 1 天”，至少 0.2 秒；删掉最后一张图片时，底下的首页先露出“整理你的本地媒体”，再换成空媒体库的页面。两处是同一个原因，见第 4 条，后面的运行用改好的代码 |
| [51472549525](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51472549525) | a1665ca | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，新功能 5 项，全程录屏，4 项通过：重名时只提示一次、次级页面截图、看图片时删除、看视频时删除；17 张截图逐一看过。「文件夹改名和移动」在开头就停下：手机拒绝了一个路径指到媒体库外面的上传，测试没有读到原因，只看到连接断了。这是真问题，见第 9 条，后面的运行用改好的代码 |
| [51474253713](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51474253713) | d42e5a3 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，新功能 5 项，全程录屏，4 项通过；23 张截图逐一看过。「文件夹改名和移动」收下文件夹、改名、移动都通过了，到「移动时新建文件夹」停下：填了名字，「创建」仍是灰的，点了没有反应。这是真问题，见第 3 条，后面的运行用改好的代码 |
| [51476473184](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51476473184) | b17ad06 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，新功能 5 项和「Wi-Fi 传输」，全程录屏，**全部通过**：「文件夹改名和移动」走完整个流程，包括移动时新建文件夹；被拒绝的上传读得到原因；删掉最后一个视频时，播放页一收起，后面就是空的媒体库。27 张截图逐一看过。录屏里还看到一处：移进刚新建的文件夹时，原来那一行先消失，约 0.2 秒以后新文件夹才出现，下面的文件往上跳又跳回来，见第 4 条，后面的运行用改好的代码 |
| [51474278042](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51474278042) | d42e5a3 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的第 1 份（共 5 份），15 项，**全部通过**；63 张截图逐一看过，包括德语、法语、俄语、阿拉伯语和泰语的各个弹出页面 |
| [51474489590](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51474489590) | d42e5a3 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的第 2 份，15 项，14 项通过；94 张截图逐一看过。「各语言截图」停在 16 种语言里的第 14 种（葡萄牙语）：点「选择」，按钮亮了一下，没有进入多选，见第 10 条 |
| [51478204619](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51478204619) | 6c090df | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，3 项，全程录屏：「Wi-Fi 传输」和「离开 App」通过，被拒绝的上传在这个系统上也读得到原因。「文件夹改名和移动」又停在「移动时新建文件夹」：「创建」不再是灰的，可是点了只关掉提示框，没有移动，也没有说明，见第 3 条，后面的运行用改好的代码 |
| [51482031940](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51482031940) | 236002a | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，只跑「列表重新读取时点击有效」，全程录屏，对照用：App 还是改之前的代码，第一次点「选择」就没有反应，**按预期失败**，见第 10 条 |
| [51482570524](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51482570524) | c4148c9 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，改动涉及的测试第 1 份（共 2 份），19 项，**全部通过**；59 张截图逐一看过。「文件夹改名和移动」走完整个流程，移动时新建文件夹用的是移动页面里的新一页：键盘自己出来，点「创建」和键盘上的「完成」都行。这次运行里名字重复时还是回到媒体库提示，后来改成就在这一页说明 |
| [51482522277](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51482522277) | c4148c9 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的第 3 份，16 项，15 项通过；82 张截图逐一看过，包括三档大字号的 39 张。「每个分类从头开始」停在切换分类：字号很大时，手指在分类上停久一点，系统会弹出放大的选项，这台机器忙，测试里轻点的一下被当成了停留。App 没有问题；测试改成在放大的选项里也会选，并新增一步，确认在那里选了以后分类真的切换 |
| [51484360863](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51484360863) | bcd493b | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，3 项，全程录屏，**全部通过**：「文件夹改名和移动」走完整个流程，移动时新建文件夹、名字重复时在这一页说明、用键盘上的「完成」创建都正常；「列表重新读取时点击有效」三遍都一次点中；德语、法语、俄语、阿拉伯语和泰语的各个弹出页面。54 张截图逐一看过；录屏里，移进刚新建的文件夹时，原来的两行和新文件夹在同一刻换好 |
| [51485841700](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51485841700) | bcd493b | `xcode-27`（Xcode 27.3 RC），**iPhone Duo，iOS 27.2**，合着，新功能 6 项，全程录屏，3 项通过：「文件夹改名和移动」（包括移动时新建文件夹）、看图片时删除、重名时只提示一次。18 张截图逐一看过，外屏上「新建文件夹」页的标题、输入框、说明和「创建」都放得下。没有通过的 3 项**都不是 App 的问题**：「列表重新读取时点击有效」点的是最后一行，合着时它被多选的操作条盖住，点到了「全选」，测试改成点第一行；「看视频时删除」取消删除以后找不到「完成」，因为合着时列表往上推，系统会把标题栏一起收起，测试改成先拉回来；「合上、半开和展开」要设置铰链角度，iOS 27.2 的模拟器不支持，这次忘了指定 27.3。改好以后在 27.3 上再跑 |
| [51485739661](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51485739661) | bcd493b | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的第 4 份，16 项**全部通过**：文件夹改名和移动、横屏页面、最大几档字号下的弹出页面、弹出页面的无障碍检查、手指按住时的画面（中、法、俄、阿四种语言）、降低透明度、续播、逐帧、A-B 区间、保存原帧。114 张截图逐一看过，移动时「新建文件夹」的一页在最大字号下也放得下。看出一处不好看：最大字号下，看图片时下方的信息折成四行，变成一个圆（第 6 条），改好以后在后面的运行里再看 |
| [51487710766](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51487710766) | ee9fc74 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，这一版改到的功能的另一组，22 项，21 项通过：看图片和看视频时删除、「Wi-Fi 传输」、别的 App 打开的视频、续播、当前列表、上下切换视频、横屏、逐帧保存、A-B 区间、操作手势、损坏的文件、最大几档字号下的弹出页面、无障碍检查。44 张截图逐一看过。「列表重新读取时点击有效」**没有通过，是测试的问题**：「选择」「全选」「移动」三遍都一次点中，接着检查打开的「…」菜单时，测试问系统「多选」能不能点到，系统正好在重新生成菜单，答不出位置；录屏里菜单从头到尾都开着。测试改成点在菜单打开时看到的位置，以后再跑 |

运行还在进行，结果逐条补到上表。

## 0.3.15（Build 29）历史验证记录

基于 0.3.14（Build 28）。改成只支持 iPhone 的 App，修了播放页的两处小问题（第 3、4 条）和媒体库里闪一下的空页面（第 7 条），并在 iPad 上给系统的窗口按钮让位（第 6 条），其余代码没有改。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 真机上测过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **只支持 iPhone**　`TARGETED_DEVICE_FAMILY` 从 `1,2` 改为 `1`（App 和 UI 测试），Info.plist 里去掉 iPad 的方向声明；Bundle ID 仍是 `com.playit.app`。App Store 的更新能加上 iPad，但不能去掉已经支持的设备（[Apple QA1623](https://developer.apple.com/library/archive/qa/qa1623/_index.html)，旧文档，已不再更新），所以要在第一次上架前决定。`validate-project.py` 现在也检查这两处，免得以后不小心又带上 iPad。iPad 的排版还留在代码里：其中一部分展开的 iPhone Duo 也在用，其余的不会用到，等以后加上 iPad 时再用。
2. **Xcode 的运行目标**　`SUPPORTS_XR_DESIGNED_FOR_IPHONE_IPAD = NO`：和早就关掉的 Mac 一样，Xcode 的设备列表里不再出现“Apple Vision（Designed for iPhone）”。App Store 是否在 Mac 和 Vision Pro 上提供这个 App，要在 App Store Connect 里设，写进了 [APP-STORE.md](docs/APP-STORE.md)。
3. **播放页顶部一行往上跳**　看 iPadOS 26.4 的录屏时发现的。没有刘海的屏幕上，状态栏和控制按钮一起收起，它占的 20 pt 也跟着没了，顶部一行就在淡出的 0.2 秒里往上跳 12 pt；在 iPad 显示 iPhone App 的窗口里，还会滑到系统的窗口按钮下面。iPhone SE 也没有刘海，按同样的代码也会这样（改之前没有在 SE 上录过）。现在记住状态栏在的时候的高度，收起时也留着。`testPlayingControlsAutoHideAndVideoTapRestoresThem` 多比一次收起前后的位置。
4. **播放页的圆按钮**　它们原来只有圆里面能点，点到边角会落在画面上，把控制按钮收起来。iPadOS 26 的窗口能拖着顶部移动，XCUITest 避开那里，改点按钮的左下角，因此查了出来。现在整个 44×44 pt 的方块都能点。
5. **测试在 iPad 上怎么量**　iPhone App 在 iPad 上不占满屏幕，而系统告诉 App 和测试的是“从左上角开始”，所以原来的滑动和截图都对不准。测试现在从 App 的窗口量起，截图截整个屏幕，点播放页的按钮时点它的中心；在 iPhone 上没有变化。
6. **iPadOS 27 上的窗口**　用 iOS 27 的 SDK 构建的 iPhone App，在 iPad 上不再是固定大小，而是一个能自由调整大小的窗口（[WWDC26 278](https://developer.apple.com/videos/play/wwdc2026/278/)）。窗口一开始和屏幕一样高，iPad mini 上 378 pt 宽，13 英寸 iPad 上 516 pt 宽。系统的按钮都在窗口里面：左上角是关闭、最小化和放大；右下角是「放大」和「转向」，iPad 竖着时左右并排，横着时上下叠放。看 iPadOS 27.3 的截图时发现，它们盖住了播放页的返回、「下一帧」和横屏按钮，多选时的「移动」和「删除」，以及「传文件」标签的右边三分之一，手指点到的是系统的按钮。左上角要让多少，系统会告诉 App（`containerCornerInsets`，66×75 pt）；播放页顶部一行原来只在 iPad App 里让，现在 iPhone App 在 iPad 上也让。右下角的两个系统不报告：四个角都只有 32 pt 的圆角，所以按量到的位置让（48×48 pt，离边 20 pt；两种尺寸的 iPad 上一样）。iPad 竖着时，标签栏、播放页的按钮、多选栏、进度栏和图片说明移到它们上方；横着时让到它们左边（标签栏在中间，不用让）。「更多」、「已选 N 项」这样的弹出页面没有标签栏，滚到最底时最后一行的右半边也压在它们下面（已选文件的勾就在右边，点不到），现在能一直滚到它们上方。iPad 横着时，叠在上面的「放大」比标签栏还高，媒体库的文件多到要滚动时，最后一个文件的「…」正好在它下面；所以有标签栏的页面也一样能滚到它们上方。播放页自己的横屏按钮在这个窗口里没有用：系统不接受 App 要求的转屏，要转只能用它的「转向」，所以这里不再显示它，「操作手势」里也不再介绍。这些只在 iPad 上、iPadOS 27 以上、用 iOS 27 的 SDK 构建时才起作用，iPhone 和 iPhone Duo 不变。Mac 和 Vision Pro 也能运行 iPhone App，在那里可能被当成 iPad，但窗口角上没有这两个按钮，所以用 `isiOSAppOnMac` 和 `isiOSAppOnVision` 排除（按 Apple 的文档写的，这两种设备都没有测过）。新的 UI 测试 `testControlsAreClearOfTheButtonsInAnIPadsWindow` 在竖放和横放时逐个点这些按钮，也点「更多」最后一行的右端，以及横放时长列表里最后一个文件的「…」。
7. **传完文件切回媒体库时闪一下空页面**　看第 6 条的录屏时发现的，以前的版本在每台设备上都是这样。媒体库还是空的时候用电脑传文件，传完切回媒体库，页面手里还是“媒体库是空的”那个旧答案，要等新的查询完成才换掉，于是先显示「导入视频或图片」，在较慢的模拟器上有 0.6 秒，接着才是列表。现在离开过再回来、而媒体库里已经有了文件时，不再显示那一页，直接等列表出来。停在这一页上从相册导入时照旧：它留到列表准备好再换。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 本机 Linux（Swift 6.0.3）262 项，0 失败，1 项跳过（只能在 macOS 上测的照片格式）。这一版没有改这个包 |
| PlayitTransferCore | 本机 Linux 上 21 项，0 失败。这一版没有改这个包 |
| 上传网页 | `node --test scripts/test-upload-page.cjs` 17 项通过 |
| Swift 语法 | tree-sitter 语法检查 98 个 Swift 文件，0 个错误 |
| 本地化 | 17 种语言各 398 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，App 和 UI 测试的版本都是 0.3.15（29），都只支持 iPhone |
| iOS 构建与测试 | GitHub Actions，见下表 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [51356928301](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51356928301) | df55c84 | `xcode-27`（Xcode 27.3 RC），**iPhone Duo，iOS 27.3**，只支持 iPhone 的版本，带录屏，和 0.3.14 一样的 7 项。6 项通过：合上、半开和展开时的媒体库、多选和播放页，主要的次级页面、文件夹里的搜索、操作手势、每个列表上方的搜索框，以及多选时切换网格；第 7 项 `testTheTabsComeBackHoweverASelectionEnds` 按设计跳过（合上的 Duo 标签在侧边，不占底部）。33 张截图和 0.3.14 的逐张比较了像素：排版完全一样，展开后仍铺满内屏，不同的只有时钟、版本号、光标、传输地址、视频暂停的时刻、还没读完的缩略图和文件夹的随机名字 |
| [51356995109](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51356995109) | df55c84 | `macos-15`（Xcode 26.3），**iPad Pro 11 英寸（M4），iPadOS 18.5**，只支持 iPhone 的版本第一次在 iPad 上跑，13 项里 **8 项通过**：播放和自动隐藏控制按钮、转横屏、左右滑动、上下切换视频、保存原帧、多选、文件夹搜索、Wi-Fi 传输。iPad 把它显示成屏幕中间 375×667 的竖屏窗口，右下角有系统的转向和放大按钮；窗口里和 iPhone SE 上一样，没有被裁的地方，文字写的是“手机”。没有通过的 5 项是测试的问题：测试从屏幕的左上角量位置，滑动落在窗口外面；iPad 横过来时，这个窗口仍是竖的。测试已改成从 App 的窗口量起，再跑的结果见下面 |
| [51356960542](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51356960542) | df55c84 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，只支持 iPhone 的版本，带录屏，13 项里 **6 项通过**：转横屏、左右滑动、上下切换视频、多选、文件夹搜索、Wi-Fi 传输。iPad 把它显示成屏幕中间一个竖着的窗口，里面是 390×844 pt，按屏幕的高度放大（iPad 竖着 1.63 倍，横着 1.22 倍）；左上角有系统的窗口按钮，在状态栏的高度里，不挡媒体库的内容。没有通过的 7 项有两个原因：测试从屏幕的左上角量位置（和 iPadOS 18.5 上一样，已改），以及点「更多」时点的是按钮的左下角，那里点不中，第 3、4 条就是从这里查出来的。改好以后再跑的结果见下面 |
| [51360491412](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51360491412) | 7690888 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，媒体库一组 17 项，**全部通过**。0.3.14 最后两处改动（分类切换后的搜索框、多选后的删除）之后，这个系统还没来得及再跑，这次补上：换分类后从顶部开始、三项搜索框的检查、搜索中的标题栏、文件夹的搜索和改名、多选和删除、标签栏的收起和回来、竖屏和横屏的主要页面。82 张截图看过，没有问题 |
| [51366140293](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51366140293) | eadad7d | `macos-15`（Xcode 26.3），**iPad Pro 11 英寸（M4），iPadOS 18.5**，测试改好、播放页两处修好以后再跑，带录屏，8 项**全部通过**：上次没有通过的 5 项，加上转横屏、保存原帧和 Wi-Fi 传输。34 张整屏截图看过：媒体库、多选、播放页、「更多」、当前列表、图片和传文件都在窗口里排得下，系统的两个按钮在窗口外面，不挡内容 |
| [51360460525](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51360460525) | 7690888 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，只支持 iPhone 的版本，13 项里 **7 项通过**：竖屏主要页面、播放和自动隐藏控制按钮、左右滑动、上下切换视频、保存原帧、多选、Wi-Fi 传输。这里和以前的 iPadOS 不同：用 iOS 27 的 SDK 构建的 iPhone App 放在 378 pt 宽、和屏幕一样高的窗口里，能自由调整大小；左上角的窗口按钮和右下角的「放大」「转向」两个系统按钮都在窗口里面，盖住了播放页的返回和「下一帧」、多选栏的「移动」「删除」。第 6 条就是从这里查出来的。没有通过的 6 项里，除了被盖住的按钮，还有测试按横屏量竖着的窗口、按钮边角点不中（第 4 条，已改） |
| [51369160598](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51369160598) | b664362 | **用 Xcode 27.3 构建安装包**（手动运行 `ipa.yml`，`runner` 选 `xcode-27`），给 iPhone Duo 用：前两次没有分到机器，第三次 Release 构建成功，生成 `Prism-0.3.15-29-unsigned.ipa`（16 MB，未签名）。构建后检查：SDK 是 iOS 27.3，`UIDeviceFamily` 只有 iPhone，版本 0.3.15（29），Bundle ID 是 `com.playit.app`，17 种语言齐全，不含测试素材。这是最后几处改动之前的代码，用来确认 [INSTALL.md](docs/INSTALL.md) 里的办法可行；本版的安装包见下面 |
| [51367034336](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51367034336) | b664362 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，测试改好、播放页两处修好以后再跑，带录屏，和上次相同的 13 项**全部通过**（上次 6 项）：主要和次级页面、转横屏、播放和自动隐藏控制按钮、操作手势、左右滑动、上下切换视频、保存原帧、多选、文件夹搜索、搜索后的标题栏、Wi-Fi 传输。43 张整屏截图看过：iPad 竖着、横着，窗口缩小后，每一页都排得下；左上角的窗口按钮在状态栏的高度里，不挡播放页的返回按钮，右下角只有一道调大小的弧线，在按钮外面 |
| [51368112410](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51368112410) | b664362 | `xcode-27`（Xcode 27.3 RC），**iPhone Duo，iOS 27.3**，播放页两处改动（第 3、4 条）以后再跑，带录屏，8 项：**7 项通过**，1 项按设计跳过（合上的 Duo 标签在侧边）。除了上次的 7 项，加上播放和自动隐藏控制按钮。33 张截图和上一次运行的逐张比较了像素：合上、半开和展开时的排版都没有变，不同的只有时钟、视频停在哪一帧、传输地址和刚读完的缩略图 |
| [51371464390](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51371464390) | aa02723 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，为第 6 条测量窗口，带录屏，6 项里 **4 项通过**：横屏主要页面、次级页面、操作手势、搜索后的标题栏。`testLandscapeVideoRotatesToLandscapeAndBack` 没有通过：系统的「转向」按钮还盖着播放页的横屏按钮。临时的测量量完三种状态后中断：模拟器上按系统的「放大」只亮了一下，窗口没有变；按「转向」以后「放大」不见了，窗口也没有转，下一次点就落在标签栏上。量到的：窗口 378×1158 pt；左上角要让 66×75 pt，另外三个角报告的都是 32×32 pt，而右下角其实有两个 48×48 pt 的系统按钮。33 张截图看过：播放页顶部一行已经在窗口按钮旁边，右下角还盖着多选栏和播放页的按钮 |
| [51375672351](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51375672351) | a7b3d46 | `macos-latest`（Xcode 26.6），**iPhone SE（第 3 代），iOS 26.4**，没有刘海的屏幕，带录屏，9 项**全部通过**：主要和次级页面、横屏页面、转横屏、播放和自动隐藏控制按钮、上下切换视频、双指放大、旋转编码的视频、操作手势。第 3 条就是在这块屏幕上确认的：录屏里时间、电量和顶部一行一起在约 0.2 秒里淡出，返回按钮始终在同一行（35 pt 处），再点画面时也在原处淡入；测试里另外比较了隐藏前后的位置。28 张截图看过，没有发现问题。前两次没有分到机器 |
| [51374677565](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51374677565) | a7b3d46 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，播放页两处改动（第 3、4 条）以后，和播放有关的 33 项**全部通过**：逐帧、拖动和精确拖动、长按倍速、双指放大、上下切换、当前列表、A-B 循环、保存原帧、续播、损坏的文件、从别的 App 打开、横屏、操作手势，以及中文、阿拉伯语、法语和俄语下手指按着时的画面。91 张截图都看过，没有发现问题 |
| [51378604110](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51378604110) | 993c483 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，右下角让位以后再量一次，带录屏，4 项里 **3 项通过**。新的 `testControlsAreClearOfTheButtonsInAnIPadsWindow` 第一次跑就通过：iPad 竖着、横着，「移动」「删除」「全选」「下一帧」和返回的中心都点得到。横屏页面和临时的测量也通过：窗口拉小以后（378×1035 pt）、再把 iPad 横过来，按钮仍在系统按钮的上方或左边。`testLandscapeVideoRotatesToLandscapeAndBack` 没有通过：横屏按钮点得到了，但系统不接受 App 要求的转屏，录屏里图标只变了一帧就恢复，所以现在这里不再显示它。测量里还试了把标签栏抬高，可行，也已采用。27 张截图看过，除了标签栏右端还压在「放大」下面，没有别的问题 |
| [51381050324](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51381050324) | 4549346 | `xcode-27`（Xcode 27.3 RC），**iPhone Duo，iOS 27.3**，窗口按钮让位（第 6 条）以后再跑，8 项：**7 项通过**，1 项按设计跳过（合上的 Duo 标签在侧边）。33 张截图和上一次运行的逐张比较了像素：合上、半开、展开和展开后竖着拿时的排版都没有变，不同的只有时钟、可用空间、视频停在哪一帧和文件夹的随机名字 |
| [51384826315](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51384826315) | 9d53ae7 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，标签栏抬高、不再显示横屏按钮以后（第 6 条）再跑，带录屏，14 项**全部通过**（第一次 13 项里只有 7 项）：竖屏、横屏和次级页面，横向视频上没有横屏按钮，播放和自动隐藏控制按钮，左右滑动，上下切换视频，保存原帧，多选，文件夹搜索，搜索后的标题栏，操作手势，Wi-Fi 传输，以及 iPad 竖着、横着时逐个点窗口角上的按钮，这次加上了「传文件」标签的右半边。编译没有警告。47 张整屏截图看过：标签栏、播放页、多选栏和图片说明都让开了系统的按钮。还剩一处：弹出的页面滚到最底时，最后一行的右半边压在系统的按钮下面。已改（第 6 条），再跑的结果见下面 |
| [51384909339](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51384909339) | 9d53ae7 | `macos-latest`（Xcode 26.6），**iPhone 17 Pro，iOS 26.4**，媒体库一组，第 6 条改动以后再跑，确认手机上没有受影响，19 项**全部通过**：换分类后从顶部开始、搜索框的两组检查、文件夹的搜索、新建、改名和删除、重名提示、多选和删除、标签栏的收起和回来、图片查看时改文字大小，以及竖屏、横屏的主要和次级页面。90 张截图看过，没有问题 |
| [51388415672](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51388415672) | 0f857a7 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，让位改完以后（弹出页面的结尾除外）再跑，带录屏，5 项**全部通过**：竖屏主要页面、横向视频转横屏、播放和自动隐藏控制按钮、标签栏在多选时收起和回来，以及 iPad 竖着、横着时逐个点窗口角上的按钮。第一次分配没有等到机器。24 张整屏截图看过：这个系统的窗口右下角没有按钮，只有一道调大小的弧线，所以底部的位置和以前一样，播放页的横屏按钮也还在；左上角的窗口按钮不挡返回按钮 |
| [51378147446](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51378147446) | a7b3d46 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，和播放有关的 33 项，32 项通过。没有通过的是 `testALongerVideoGoesOnWhereItWasLeft`：“从头播放”只显示 5 秒，这台机器慢，测试准备点它的时候按钮已经收起；续播本身是对的，截图上从 0:12 继续播放。测试改为先记下按钮的位置，点的时候不再重新找它（836431b），单独重跑后通过（见下面）。89 张截图都看过，没有发现问题 |
| [51386173640](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51386173640) | 1fdd285 | **用 Xcode 26.6 试构建一次安装包**（手动运行 `ipa.yml`，默认的 `macos-latest`）：Release 构建成功，生成 `Prism-0.3.15-29-unsigned.ipa`（16 MB，未签名）。构建后检查：SDK 是 iOS 26.5，`UIDeviceFamily` 只有 iPhone，版本 0.3.15（29），Bundle ID 是 `com.playit.app`，17 种语言齐全，不含测试素材。之后还改了弹出页面的结尾，本版的安装包见下面 |
| [51392656224](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51392656224) | 2753878 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，只重跑 `testALongerVideoGoesOnWhereItWasLeft`，**通过**：看到 0:12 离开，再打开时从 0:12 继续，点「从头播放」回到开头；回到媒体库，缩略图下面有看到一半的细线 |
| [51388160321](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51388160321) | 0f857a7 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，Mac 和 Vision Pro 上不让位的改动以后再跑，带录屏，3 项**全部通过**：竖屏主要页面、横向视频上没有横屏按钮，以及竖着、横着时逐个点窗口角上的按钮。15 张截图和上次（51384826315）逐张比较：除了时间和暂停在哪一帧，没有差别 |
| [51394282701](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51394282701) | bea94cd | **再用 Xcode 27.3 构建一次安装包**（手动运行 `ipa.yml`，`runner` 选 `xcode-27`），给 iPhone Duo 用：Release 构建成功，生成 `Prism-0.3.15-29-unsigned.ipa`（16 MB，未签名）。构建后检查：SDK 是 iOS 27.3，`UIDeviceFamily` 只有 iPhone，版本 0.3.15（29），Bundle ID 是 `com.playit.app`，17 种语言齐全，不含测试素材。之后只再改了 iPadOS 27 的窗口里媒体库滚到最底的位置 |
| [51394337113](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51394337113) | bea94cd | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，弹出页面的结尾改好以后再跑，3 项里 **2 项通过**：次级页面、操作手势。没有通过的是 `testControlsAreClearOfTheButtonsInAnIPadsWindow`：竖着时窗口角上的按钮、「更多」滚到最底以后点最后一行都通过了，打开「操作手势」以后，测试程序的查询 90 秒没有等到回答。App 的日志里，主线程一直在逐个回答，每一步和卡住以前一样是 0.1～0.2 毫秒，只是最慢的 55 秒里有 54 秒在等那台机器分给它时间；不是 App 停住了。单独重跑的结果见下面。13 张整屏截图看过，没有问题；其中 9 张和改动以前（51367034336）逐张比较，除了时间没有差别 |
| [51399132032](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51399132032) | 3c5b79e | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，弹出页面的结尾改好以后再跑，4 项**全部通过**：主要页面、次级页面、从标志打开「关于」、操作手势。确认那次改动在手机上不起作用：18 张截图里，11 张和改动以前（51384909339）逐像素比较，除了时间没有差别；6 张只是示例文件的先后顺序不同；多出来的一张是「操作手势」滚到最底 |
| [51400215929](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51400215929) | 3c5b79e | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，这一版还没有重跑过的 23 项里的 13 项，**全部通过**：三项无障碍检查，「关于」里的页面在字号改变时不关闭，别的 App 打开的文件，从后台回来时的提示，降低透明度时的标签栏，导入和设置的入口，USB 说明，拖动带菜单的行，第一次打开时的画面（8 种语言，几档字号）。43 张截图里，39 张和 0.3.14 的同名截图逐像素比较：除了时间、版本号、可用空间和暂停的那一帧，没有差别；另外 4 张看过，没有问题 |
| [51402847372](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51402847372) | 80fff85 | `xcode-27`（Xcode 27.3 RC），**iPad Pro 13 英寸（M5），iPadOS 27.3**，看另一种尺寸的 iPad 上窗口角上的按钮是否也在同样的位置，2 项**全部通过**：竖屏主要页面，以及竖着、横着时逐个点窗口角上的按钮和弹出页面最后一行的右端。窗口是 516×1376 pt（横着 516×1032 pt），比 iPad mini 上宽；从截图量，右下角两个按钮离窗口底边的距离和 iPad mini 上完全一样，所以同样的让位就够了。19 张整屏截图看过，没有问题。这次跑的还不包括媒体库的长列表（10cbae1），那一步在 iPad mini 上测 |
| [51396902506](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51396902506) | 3c5b79e | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，另外的 10 项，**全部通过**：最大的几档字号下的页面和面板、17 种语言的主要页面、播放页和次级页面、320 点宽的页面、在 App 里切换语言、着色器缓存、MKV 和 AVI 的时长、标志随手机倾斜。229 张截图里，215 张和 0.3.14 的同名截图逐像素比较：不同的只有时间、版本号、传输地址、可用空间、首帧用时、暂停的那一帧和列表滚到的位置；另外 14 张看过，没有问题。到这里，78 项里除了只在 iPad App 上有意义的 `testCaptureSmallWindow`，这一版都重跑过并通过了 |
| [51408779093](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51408779093) | 8feafb8 | **用 Xcode 27.3 构建安装包**（手动运行 `ipa.yml`，`runner` 选 `xcode-27`），给 iPhone Duo 用：Release 构建成功，生成 `Prism-0.3.15-29-unsigned.ipa`（16 MB，未签名）。构建后检查：SDK 是 iOS 27.3，`UIDeviceFamily` 只有 iPhone，版本 0.3.15（29），Bundle ID 是 `com.playit.app`，17 种语言齐全，不含测试素材。之后只再改了媒体库里闪一下的空页面（第 7 条） |
| [51407596335](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51407596335) | 289ae72 | `xcode-27`（Xcode 27.3 RC），iPhone 15 Pro，**iOS 27.3**，窗口按钮的让位全部改完以后，在普通手机上再跑一次，6 项**全部通过**：竖屏、横屏和次级页面，操作手势，横向视频转横屏，多选时切换网格。26 张截图看过，没有问题；和 0.3.14 同一机型的截图逐像素比较，竖屏的除了时间、版本号和可用空间没有差别 |
| [51404964119](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51404964119) | f60bbc2 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，弹出页面的结尾和媒体库的长列表也让开按钮以后再跑，带录屏，6 项**全部通过**：竖屏、横屏和次级页面，保存原帧，操作手势，以及竖着、横着时逐个点窗口角上的按钮。「更多」和「操作手势」滚到最底，最后一行都在系统两个按钮的上方，「更多」最后一行点右端也有反应；横着时媒体库放 9 个视频，滚到最底，最后一个的「…」点得到。37 张整屏截图看过：32 张和以前（51384826315）逐张比较，除了时间、可用空间和暂停的那一帧，只有「操作手势」和当前列表的结尾两张不同，正是这次改的；另外 5 张是新的，最后一行也都在按钮上方。第 7 条是看这次的录屏时发现的 |
| [51409312567](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51409312567) | 8feafb8 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，让位全部改完以后再跑，2 项**全部通过**：竖屏主要页面，以及上次（51394337113）没有等到回答的 `testControlsAreClearOfTheButtonsInAnIPadsWindow`。19 张整屏截图看过：15 张和以前（51367034336、51388415672）逐张比较，除了时间、传输地址和暂停的那一帧，没有差别；另外 4 张是弹出页面滚到最底，这个系统的右下角没有按钮，结尾和手机上一样。第一次分配没有等到机器 |
| [51413116937](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51413116937) | f66c08d | `macos-15`（Xcode 26.3），**iPad Pro 13 英寸（M4），iPadOS 18.5**，全部改完以后（包括第 7 条）再跑，6 项**全部通过**：主要和次级页面、多选时切换网格、横向视频转横屏、播放和自动隐藏控制按钮、操作手势。18 张整屏截图看过：和 11 英寸的 iPad 上一样，是屏幕中间 375×667 pt 的窗口，每一页都排得下；系统的两个按钮在窗口外面，不用让位。前两次没有分到机器 |
| [51413009336](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51413009336) | f66c08d | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，空页面不再闪以后（第 7 条）再跑，从空的媒体库开始的几项和主要页面，8 项**全部通过**：第一次打开时的画面、导入入口、续播、当前列表、图片查看时改文字大小、损坏的文件、别的 App 打开的视频，以及竖屏主要页面。28 张截图和以前的（51400215929、51378147446）逐张比较：除了时间、传输地址和播放位置，没有差别 |
| [51416295658](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51416295658) | 242caee | `xcode-27`（Xcode 27.3 RC），iPhone 15 Pro，**iOS 27.3**，空页面不再闪以后（第 7 条）再跑，带录屏，3 项**全部通过**：续播、当前列表从正在播放的视频开始、竖屏主要页面。前两项都从空的媒体库开始，传完文件再切回来。录屏逐帧看过：切回媒体库后没有再出现「导入视频或图片」，列表的位置先空着（这台较慢的模拟器上约半秒），然后直接是列表。12 张截图看过，没有问题；其中 9 张和以前的（51407596335）逐张比较，除了时间、传输地址和暂停的那一帧，没有差别 |
| [51424230550](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51424230550) | ac49d0f | **本版的安装包。**用 Xcode 26.6 构建（手动运行 `ipa.yml`，默认的 `macos-latest`），和推到 `main` 的是同一个提交：Release 构建成功，生成 `Prism-0.3.15-29-unsigned.ipa`（16 MB，未签名）。构建后检查：SDK 是 iOS 26.5，`UIDeviceFamily` 只有 iPhone，版本 0.3.15（29），Bundle ID 是 `com.playit.app`，17 种语言齐全，不含测试素材。推到 `main` 时自动触发的那次（51422008711）第一回等了 15 分钟没有分到机器，重跑后也构建成功 |

78 项 UI 测试里，77 项这一版都重跑过并通过了（每一项都是在表里某个提交上通过的，不都是最后一个提交）：iPhone 上，iOS 27.3 是 8 项，26.4 是 73 项（其中 9 项在没有刘海的 iPhone SE 上），18.5 是 33 项，17.5 是 17 项；iPhone Duo 上，iOS 27.3 是 7 项；iPad 上，iPadOS 27.3 是 14 项，26.4 是 14 项，18.5 是 14 项。剩下的一项 `testCaptureSmallWindow` 只在 iPad App 上有意义，只支持 iPhone 的版本在哪台设备上都会跳过它；代码留着，等以后加上 iPad 时再用。最后几次改代码：从 9d53ae7 到 f60bbc2 都只对着 iPadOS 27 上的窗口，在 iPhone 上不起作用，改完以后在 iPhone（iOS 27.3）和 iPad（iPadOS 27.3、26.4）上各跑了一组；之后只再改了媒体库里闪一下的空页面（第 7 条），改完以后在 iPhone（iOS 27.3、26.4）和 iPad（iPadOS 18.5）上又各跑了一组。这几组都通过了。

UI 测试能确认改过的流程仍然走得通，截图能确认各种屏幕上的排版，逐帧看的录屏能确认顶部一行在淡出时不动。没有测到的有：任何一台真机；Mac 和 Vision Pro；iPadOS 27 上点系统的「放大」「转向」以后的样子（模拟器上点了，窗口没有变化）；用 Xcode 26 构建的版本在 iPadOS 27 上的样子；iOS 17.0～17.4、27.0、27.1 和 iPadOS 17；真实 Wi-Fi 下的上传、从移动硬盘和 iCloud 导入、蓝牙耳机和 VoiceOver 的朗读；合上的 iPhone Duo 横着拿，以及它的分屏。这些要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 0.3.14（Build 28）历史验证记录

基于 0.3.13（Build 27）。这次只改界面：打开和切换时的闪烁、横屏和 iPad 上的媒体库、多选时的底栏、iPad 上的搜索、「操作手势」、圆角、播放页的时间，以及几处小问题。解码、渲染、文件处理和 Wi-Fi 接收没有改。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 或 iPad 真机上测过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **横屏和宽屏的媒体库**　量 0.3.13 的截图：iPhone 17 Pro 横着拿时（402 pt 高），第一个缩略图从 244 pt 开始，只看得见一个半视频。分类、网格/列表切换和排序现在在同一行，单独的数量不再显示。只用在竖直方向是紧凑的手机、iPad 和展开的 iPhone Duo 上；竖着拿的手机照旧，因为那里放不下。辅助功能字号下也照旧上下排。
2. **iPad 的网格**　iPad 上「所有视频」默认用网格，格子最小宽度从 150 pt 改为 200 pt，图片从 104 pt 改为 150 pt。以前选过列表的人不受影响。
3. **多选时的标签栏**　选择模式里标签栏和操作条上下叠在一起，约 117 pt。`tabBarMakesRoom` 在选择时收起标签栏，「完成」后恢复。它先看标签是不是真的占着页面底部：iPad 的标签在顶部，iPhone Duo 横向时在侧边，那里收起来不会多出地方，所以不动。新的 UI 测试 `testTheTabsComeBackHoweverASelectionEnds` 确认标签栏不会收了不回来：选到一半退出文件夹、点「完成」、把文件夹里的内容全选删除后自动返回上一级。这项测试在 iOS 17.5 上查出一个问题：在文件夹里点「选择」，标签栏没有收起，两条栏仍叠在一起；在媒体库首页是好的。原来是文件夹那一页自己提出收起，iOS 17 不理会页面打开以后才提的要求；现在改由外层的整个媒体库来收。另一项新测试 `testNothingIsLeftOfTheTabsWithReducedTransparency` 在系统设置里打开“降低透明度”，确认操作条仍贴着屏幕底部，没有留下空条。
4. **看到哪里的细线**　检查界面时以为媒体库里看不出视频看到了哪里，其实缩略图底部一直有这条细线：15 秒以上、并且记住了位置的视频才画，当时用的测试视频都太短。代码没有改，只补了一项截图和颜色的检查（`testALongerVideoGoesOnWhereItWasLeft`）。
5. **操作手势**　16 条说明缩短，17 种语言重写；卡片改成和「更多」「关于」一样的分组列表，图标改用 Muted，和颜色规范一致。没有横屏按钮的宽屏上不再介绍它。
6. **圆角**　卡片原来是 16 pt，旁边的系统分组列表在 iOS 26 上约 26 pt，在 iOS 17 和 18 上约 10 pt。现在 `Theme.cardRadius` 按系统取这两个值，主要按钮和次要按钮也用它。
7. **播放页的时间**　时间衬着深色底，因此比进度条两端各缩进 10 pt，竖着看横向视频时后面本来就是黑的，看不出底，只看得出没对齐。现在只有画面真的在时间后面时才衬底，其余时候和进度条对齐。
8. **小问题**　媒体库为空时「选择」是白色，看着能点；传输中断、没有 Wi-Fi 或在等网络时，圆点是蓝色；上传网页写着要保持「传文件」页打开，与实际不符（离开这一页仍在接收，进入后台才停）。
9. **横屏的「所有图片」**　图片格子贴着屏幕边缘排，和「照片」App 一样；手机横过来时，贴的是看不见的安全区边缘，比分类栏往左多出 16 pt。看这一版的横屏截图时才注意到，0.3.13 也是这样。横屏时改为和分类栏对齐。多选栏顶部的分隔线横屏时两端各短 62 pt，现在和栏一样宽。
10. **打开和切换时的闪烁**　逐帧看 iOS 27.3 的录屏时才发现，0.3.13 也是这样。打开 App 后，媒体库还没读就先显示首次使用的「导入视频或图片」（0.19～0.36 秒），接着是加载圈（0.07～0.19 秒），读完以后、列表查好之前又显示「把喜欢的片段带过来」（0.27～0.51 秒），然后才是列表。切换分类和清空搜索时，列表先消失，闪过「正在检索…」（0.2～0.4 秒）；打开文件夹、打开「移动到文件夹」时也有约 0.1 秒。以上都是模拟器上的时间，真机应该短一些。原因是页面把“还没有答案”当成“没有内容”。现在页面只记一份答案（文件，以及它们所属的分类和搜索文字），下一份完整了才换；在「文件夹」里还要等文件夹读好，两者一起出现。媒体库第一次读完之前页面什么都不说，等了 0.5 秒才淡入加载圈；从别的 App 打开视频时的提示也一样。删除文件夹时，底部冒出「正在删除文件夹…」的横条，0.27 秒后又没了，列表跟着跳两下；「传文件」的开关打开后，卡片先换成「正在开启接收…」，马上又换成地址。这两处现在也等 0.5 秒以上才显示提示，平时只变一次。多选后删除或移动时，操作条留在原处，数量也不变，做完才收起；只选了文件时，它原来会先变成「已选 0 项」，停约 0.2 秒（iOS 27.2 的录屏里看到）。`testACategoryBeginsAtItsTop` 确认换了分类以后，新的列表仍从顶部开始；`testAFolderAndAFileAreDeletedTogether` 把一个文件夹和一个文件一起删掉，这种情况以前没有测试。
11. **横屏和 iPad 上切换、排序按钮能点的范围**　第 1 条把这两个按钮放进分类栏以后，它们 44 pt 高的范围比分类栏高，上沿有一条伸进系统的导航栏，点那里打开的是搜索。iPad 上的 `testVideoSelectionSurvivesGridToggle` 查了出来。现在从分类栏的顶部开始，往下用到分类栏的底边，仍是 44 pt。
12. **iPad 上文件夹的名称**　iPadOS 26 把标签放在标题的位置，所以从 0.3.13 起，文件夹的名称由 App 显示在返回按钮旁边。在文件夹里点「选择」以后，系统又在下面单独一行显示了一遍，字体不同，也不居中。现在不让系统再显示这个标题。
13. **切换分类后没有搜索框**　列表往上推，搜索框按系统的设计收起；这时切换分类，新的列表从顶部开始，搜索框却没有回来，要再往下拉一下。截图和录屏查出来的：iOS 18.5 上只在切到网格时这样，iOS 27.0 上每次都这样（四次里四次）。0.3.13 没有专门查过，不清楚是不是也这样。iOS 26 和更早的系统上，换成另一个列表时先固定搜索框 0.1 秒，再交还给系统；iOS 27.2 起它一直固定，手指推动列表时才放开。这两种做法在 iOS 17.5、18.5、26.4、27.2 和 27.3 的模拟器上都确认有效，录屏里搜索框和新的列表一起出现，没有跳动。iOS 27.0 上同样的做法不起作用；为它准备的对照实验（九种做法各试一遍，[51285939074](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51285939074)）两次卡在模拟器安装 App 这一步，一次没有分到机器，没有结果。所以在 iOS 27.0 和没有测过的 27.1 上，搜索框一直显示，不再收起，列表推动时少大约 50 pt 的高度。这个写法用的是系统“一直显示”的设定，但没有在 iOS 27.0 上实际看过：改好以后又试了三次（iPhone 两次，iPad 一次），模拟器都在安装 App 时或第一项测试之前卡死。`testACategoryBeginsAtItsTop` 检查十次切换，包括切到网格、切到没有文件的分类，以及从没有文件的分类切出来（那里推一下，搜索框也会收起）。
14. **iPad 上的搜索**　`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 第一次在 iPad 上跑时没有通过，由此查出来的：iPadOS 26 上点搜索框，它移到最上面一行，原来在那里的 Prism、标签、「选择」、设置和「+」都不见，旁边也没有结束搜索的按钮（iPadOS 18 上有「取消」，iPhone 上有 ×；[Apple 的文档](https://developer.apple.com/documentation/uikit/uisearchbar/setshowscancelbutton(_:animated:))写明 iPad 上不显示取消按钮）。现在 iPadOS 26 以上搜索时标题栏留在原处，搜到以后可以直接点「选择」，也可以换标签；用的是 `searchPresentationToolbarBehavior(.avoidHidingContent)`。新的 UI 测试 `testTheBarIsThereAfterASearch` 在搜索中点「选择」、选中一个文件、换到「传文件」再回来，每一步都确认标题栏在。同样的写法在 iPadOS 18.5 上试过，没有采用：那里搜索时系统自己收起顶部的标签，原来标签的位置上又出现一次「Prism」。所以 iPhone 和较早的 iPadOS 照旧。看截图时还发现：iPad 上键盘收起后，或者接着硬件键盘时，底部只剩一条小工具条，它后面那一整条是纯黑的，比页面的底色深；现在页面的底色一直铺到最下面，同一个测试也比较这两处的颜色。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | GitHub 的 Mac 上 266 项，0 失败；本机 Linux（Swift 6.0.3）262 项，0 失败，1 项跳过（只能在 macOS 上测的照片格式）。这一版没有改这个包 |
| PlayitTransferCore | GitHub 的 Mac 和本机 Linux 上 21 项，0 失败。这一版没有改这个包 |
| 上传网页 | `node --test scripts/test-upload-page.cjs` 17 项通过 |
| Swift 语法 | tree-sitter 语法检查 97 个 Swift 文件，0 个错误 |
| 本地化 | 17 种语言各 398 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，App 和 UI 测试的版本都是 0.3.14（28） |
| iOS 构建与测试 | GitHub Actions，见下表 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [51246908609](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51246908609) | 829002f | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，第一次编译这一版，没有警告。改动涉及的 9 项**全部通过**：`testCaptureLandscape`、`testCaptureMainScreens`、`testCaptureFirstScreen`、`testCaptureSecondaryScreens`、`testWiFiTransferSaysWhatFitsAndTakesAFile`、`testALongerVideoGoesOnWhereItWasLeft`、`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo`、`testPinchZoomAndResetKeepPausedVideo`、`testRotatedVideoGivesUprightFrames`。42 张截图都看过：横屏时第一个缩略图从 150 pt 开始（同一种模拟器上 0.3.13 是 202 pt），看得见两个完整的视频和第三个的一半；选择时底部只有操作条；时间和进度条两端对齐，竖拍视频上有深色底；中断后圆点是红色；看到一半的视频有细线。看出第 9 项里横屏图片没有对齐的问题。 |
| [51247052878](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51247052878) | 829002f | `xcode-27`，**iPhone Duo，iOS 27.3**，选了 3 项，1 项通过：`testALongerVideoGoesOnWhereItWasLeft`（合着，看到一半的细线也在）。另外两项失败的原因都在测试里。`testCaptureFoldingPhone` 展开手机后要等内屏亮起来，外屏在切换前多亮了一会儿，测试以为已经好了，再量时内屏还是黑的；后面的步骤都走完了。`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo`：合着的 iPhone Duo 屏幕矮，iOS 27.3 在列表往上走时收起面板的标题栏，「完成」跟着不见，往回滚才出来（「更多」也一样，这是系统的做法，没有改），测试直接去点就找不到。两处都改了测试。截图看过：展开时分类、切换和排序在同一行，一屏五个视频；网格一行四个；选择时侧边的标签还在；转成竖向后标签在底部；播放页的时间和进度条对齐，竖向时左边的时间压在画面上、有深色底，右边的不在画面上、没有。 |
| [51247074546](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51247074546) | 829002f | `macos-latest`，**iPad Pro 13 英寸（M5），iPadOS 26.4**，选了 6 项，5 项通过：`testCaptureMainScreens`、`testCaptureLandscape`、`testCaptureSecondaryScreens`、`testCaptureSmallWindow`、`testTheSearchFieldStandsAboveEveryList`。`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo` 失败的原因在测试里：它打开面板以后才看是不是宽屏，这时系统报的已经不是整个屏幕的尺寸，于是去找 iPad 上本来就没有的“横屏”那一条；改为先看播放页有没有横屏按钮。51 张截图看过：首次打开就是网格，竖屏一行四个、横屏一行六个的位置；分类、切换和排序在同一行；选择时顶部的标签还在，底部只有操作条；窗口缩小后标签到了底部，数量和排序回到单独一行。 |
| [51247097292](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51247097292) | 829002f | `xcode-27`，iPhone 15 Pro，**iOS 27.3**，和 iOS 18.5 上相同的 9 项，**全部通过**。42 张截图看过：和 iOS 18.5 上一样，横屏时看得见两个完整的视频和第三个的一半，选择时标签栏收起；从 iOS 26 起，「传文件」页的卡片和「操作手势」的分组圆角一样大，按钮是胶囊形。 |
| [51249373284](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51249373284) | 74ff021 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，和 iOS 18.5 上相同的 9 项，**全部通过**。43 张截图看过：横屏时第一个缩略图从 192 pt 开始（0.3.13 是 244 pt），选择时底部只有操作条，时间和进度条两端对齐，卡片、按钮和系统的分组列表一样圆，中断后圆点是红色。这个提交还没有第 9 条的修正，横屏的图片仍往左多出 16 pt。 |
| [51251226841](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51251226841) | 57606d8 | `xcode-27`，**iPhone Duo，iOS 27.3**，改好测试后再跑一次，加上另外两项，4 项**全部通过**：`testCaptureFoldingPhone`、`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo`、`testTheSearchFieldStandsAboveEveryList`、`testCaptureSecondaryScreens`。31 张截图看过：展开后横着，选择时侧边的标签还在；竖着，标签在底部，选择时收起；时间只有压在画面上的那一端衬深色底；合着时「操作手势」能滚到最后一条，不被右侧的状态栏挡住。 |
| [51250266106](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51250266106) | 34d844e | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，第 9 条改好之后，整套测试的前一半，47 项**全部通过**：播放、逐帧、手势、旋转、锁定、保存原帧，文件夹的新建、改名、移动、搜索和删除，多选，切换语言，Wi-Fi 接收。49 张截图看过：选择和删除时底部只有操作条，「操作手势」最后一组完整，「保存原帧」和「传文件」的按钮与卡片是 10 pt 的小圆角，和系统的分组列表一样；最大字号下数量、排序和切换按钮仍各占一行。 |
| [51252371655](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51252371655) | 3823a17 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，第 9 条改好之后，图片和特殊情况的一组，13 项里 **11 项通过**；另外 2 项（`testCaptureSmallWindow`、`testCaptureFoldingPhone`）在 iPhone 上按设计跳过。113 张截图看过：「操作手势」在德语、法语、俄语、阿拉伯语和泰语里分成三组，没有截断；第一次打开时媒体库是空的，十二种语言和字号下「选择」都是灰的；320 pt 宽的页面和 AX2、AX5 字号没有重叠或缺字；选择时底部只有操作条。 |
| [51255356127](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51255356127) | 4a0782b | `xcode-27`（Xcode 27），iPhone 18 Pro，**iOS 27.3**，媒体库和播放器的 16 项，**全部通过**，包括新增的 `testTheTabsComeBackHoweverASelectionEnds`：点「完成」、删掉所选的文件夹、中途离开文件夹后，标签栏都会回来。90 张截图看过：搜索框在每个列表上方，删除前的询问在操作条上方，四种语言的拖动、长按和放大提示都完整。 |
| [51252444944](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51252444944) | 3823a17 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，第 9 条改好之后，图片和无障碍检查的另一组，12 项**全部通过**。220 张截图看过：17 种语言的媒体库、多选、「传文件」和「关于」，放不下的几种语言里操作条自动分成两行，没有缺字；XXXL、AX2、AX5 三档字号没有重叠；横屏时三个控件在同一行，图片和分类栏对齐；看过一段的 20 秒视频，缩略图底部有进度细线。 |
| [51255110119](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51255110119) | a38ed46 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，选了 14 项，13 项通过：主要页面、多选和删除、「传文件」接收和中断、「操作手势」、五种语言的次要页面、四种语言的播放设置、320 pt 宽的页面、无障碍检查。117 张截图看过。新增的 `testTheTabsComeBackHoweverASelectionEnds` **没有通过，是 App 的问题**：首页上点「选择」会收起标签栏，在文件夹里不会，两条栏仍叠在一起；iOS 27.3 上没有这个问题。见第 3 条，改好后重跑的结果在下面。 |
| [51260432974](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51260432974) | bf0ee39 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，标签栏和横屏的 3 项，**全部通过**。`testTheTabsComeBackHoweverASelectionEnds` 在点「选择」和「完成」前后连续截图：标签栏和操作条同时换过来，没有拍到两条叠着的画面。`testNothingIsLeftOfTheTabsWithReducedTransparency` 在系统设置里打开“降低透明度”：操作条仍贴着屏幕底部，没有留下空条。横屏最长的排序名称（西班牙语）在 L 和 XXXL 字号下都和分类在同一行。 |
| [51260452741](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51260452741) | bf0ee39 | `xcode-27`（Xcode 27），iPhone 18 Pro，**iOS 27.3**，和 iOS 26.4 上相同的 3 项，**全部通过**，截图里看到的也一样。 |
| [51259009858](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51259009858) | d7e9b4a | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，播放、手势、多选、语言切换和横屏的 26 项，**全部通过**：逐帧和拖动定位、长按倍速、A-B 循环、竖拍和横拍视频的转向、从别的 App 打开视频，以及改成英语、阿拉伯语再改回跟随系统。55 张截图看过，没有发现问题。 |
| [51261925117](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51261925117) | db1d010 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，图片和特殊情况的 14 项，**12 项通过**；另外 2 项（`testCaptureSmallWindow`、`testCaptureFoldingPhone`）在 iPhone 上按设计跳过。121 张截图看过：第一次打开时的空媒体库（7 种语言，三档字号，「选择」是灰色）、五种语言的多选、「操作手势」和保存原帧、AX2 和 AX5 的面板、320 pt 宽的页面、损坏的文件，以及接收停止后的说明。标签栏和操作条同时换过来。 |
| [51264413537](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51264413537) | d209a48 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，第 3 条改好之后的 16 项，**全部通过**，包括上次失败的 `testTheTabsComeBackHoweverASelectionEnds`：在文件夹里点「选择」，标签栏收起，底部只剩操作条；中途返回上一级、点「完成」和全选删除之后都回来。其余是大字号、横屏、手指按住时的画面、空媒体库、分类和搜索、文件夹删除、转向的视频和播放页面板的无障碍检查。167 张截图看过，没有发现别的问题。 |
| [51267330649](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51267330649) | 2d453d8 | `xcode-27`（Xcode 27），iPhone 18 Pro，**iOS 27.3**，多选、文件夹删除和横屏的 10 项，全程录屏，**全部通过**。逐帧看了录屏：点「选择」时两条底栏同时出现的只有一帧（不到 20 毫秒），点「完成」时有一两帧两条都不在，看不出跳动；中途返回上一级时，操作条跟着那一页滑走，标签栏已经在原处。录屏里还看到打开 App 和切换分类时的闪烁，见第 10 条。 |
| [51268087377](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51268087377) | 415456e | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，第 3 条改好之后，播放、手势、横屏和标签栏的 15 项，**全部通过**：上下滑切换、斜向拖动、长按倍速、双指放大、可变帧率的帧号、保存原帧时不允许访问照片，以及选到一半离开文件夹。39 张截图看过，没有发现问题。 |
| [51267419972](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51267419972) | 2d453d8 | `macos-26-intel`，iPhone 17 Pro，**iOS 26.4**，多选和文件夹的 7 项，6 项通过。`testVideoSelectionSurvivesGridToggle` 没有真正跑起来：这种 Intel 机器很慢，打开 App 后两分钟还读不到第一个页面；同一项在 Apple 芯片的机器上是通过的。之后不再用这种机器跑界面测试。 |
| [51268007634](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51268007634) | 415456e | `macos-26-intel`，**iPad Pro 13 英寸（M5），iPadOS 26.4**，选了 6 项，5 项通过：图片多选、文件夹多选和全选删除、隐藏的已选项、「关于」和看图、十二种语言和字号下的空媒体库。`testVideoSelectionSurvivesGridToggle` **没有通过，是 App 的问题**：网格/列表切换按钮的上沿有一条伸进了系统的导航栏，点那里打开的是搜索，见第 11 条。15 张截图看过；在文件夹里多选时，文件夹的名称出现了两次，见第 12 条。 |
| [51277501520](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51277501520) | f4c20bf | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，第 10、11 条改好之后，媒体库、多选、文件夹和横屏的 16 项，全程录屏，15 项通过。`testCaptureLandscape` **没有通过，是测试的问题**：它要求切换、排序按钮和分类栏的中线相差不到 2 pt，而第 11 条把按钮能点的范围往下移了 4 pt；截图里图标、文字和分类栏在同一条线上。82adfa8 改为比较上沿。逐帧看了四段录屏：打开 App 后，标题栏下面空约 0.5 秒，然后直接是列表；整轮里第一次启动最慢，空 1.2 秒后淡入加载圈，再过 0.5 秒是列表。切换分类、打开文件夹时没有空白页，也没有一闪而过的提示。69 张截图看过，其中一张看出第 13 条的问题：切到「所有图片」后没有搜索框。 |
| [51278034300](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51278034300) | 4d7c230 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，第 11、12 条改好之后，8 项，全程录屏，5 项通过：三种大小的窗口、空文件夹的删除、文件夹里的搜索、多选文件夹后删除、网格和列表之间的多选（上一轮在这里查出第 11 条，现在按钮按得到）。另外三项**没有通过，都是测试的问题**：两项按手机的方式找标签栏，而 iPadOS 26 不把顶部的标签列为标签栏；一项在列表里找「…」，而 iPad 现在默认用网格。dd6b2cc 已改。23 张截图看过：在文件夹里多选时名称只有一处，在返回按钮旁边（第 12 条）；窗口最窄时（375 pt）名称放不下，由系统省掉，和 0.3.13 一样。 |
| [51277478776](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51277478776) | f4c20bf | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，媒体库、多选、文件夹和横屏的 16 项，全程录屏，14 项通过。`testCaptureLandscape` 和 `testACategoryBeginsAtItsTop` **没有通过，是测试的问题**：前一项和 iOS 18.5 那轮一样，比的是中线；后一项在大字号下等最后一个视频出现，而 iOS 26 要滚到那里才建立那一行，两项都已改。64 张截图看过。录屏里打开 App 后，标题栏下面空约 1 秒，然后直接是列表；这台机器上的第一次启动空 1.3 秒，加载圈 0.8 秒。 |
| [51277523170](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51277523170) | f4c20bf | `xcode-27`（Xcode 27.3），iPhone 18 Pro，**iOS 27.0**，同样的 16 项，全程录屏，15 项通过；`testCaptureLandscape` 是同一处测试问题。73 张截图看过，查出一个 App 的问题：列表往下滑以后切换分类，新的列表上面没有搜索框，四次里四次都是这样，见第 13 条。 |
| [51280862593](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51280862593) | 09fc9ad | `xcode-27`（Xcode 27.3），**iPhone Duo，iOS 27.2**，合着，选了 7 项，全程录屏，3 项通过，1 项按设计跳过（合着时标签在侧边，不收）。另外三项**没有通过，都不是 App 的问题**：`testCaptureFoldingPhone` 和 `testCaptureSecondaryScreens` 要设置铰链角度，iOS 27.2 的模拟器不支持，这次忘了指定 27.3；`testVideoSelectionSurvivesGridToggle` 选最后一行，那一行在合着的小屏上被操作条盖住，点到的是「全选」，已改为选第一行。12 张截图看过。录屏里删除文件夹时，底部不再闪过提示条。 |
| [51282760034](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51282760034) | e88e4f3 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，搜索框相关的 4 项，全程录屏，**全部通过**：列表往下滑以后切换分类，七次里搜索框每次都在，录屏里它和新的列表一起出现，没有跳动；再往下滑，它照样收起。29 张截图看过。 |
| [51279472707](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51279472707) | 97e5422 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，其余测试的第一份（14 项），13 项通过。`testCaptureLanguages` 逐个走完 16 种语言、截图也都在，但**算没有通过，是测试的问题**：有两种语言在「完成」之后等标签栏回来，只等 5 秒，而这台机器当时查一次就要 4 秒多；已改为等 12 秒。111 张截图看过：各语言的媒体库、选择栏、「传文件」和「关于」，320 pt 宽的窄页，切换到阿拉伯语再切回，接收文件和传输中断（圆点是红色）。 |
| [51284361083](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51284361083) | 078d1e6 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，第 13 条改好之后，媒体库、多选、文件夹、搜索框和横屏的 16 项，全程录屏，15 项通过。`testACategoryBeginsAtItsTop` **算没有通过，是测试的问题**：开头等最后一个视频出现，而大字号下要滚到那里才有，已改为等第一个；它后面的内容照样跑完，切换八次分类和一次切到没有图片的「所有图片」，搜索框每次都在。75 张截图看过。 |
| [51285987748](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51285987748) | cdea327 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，第 13 条的试验，全程录屏：同一段操作（往下滑、切换分类、再往下滑、再切换）用九种写法各走一遍，比较搜索框回不回来。这项测试用“失败”来报告读数，所以这一轮按设计是红的。现在用的写法两次都带回搜索框，和新的列表一起出现，没有跳动，再往下滑照样收起。试验代码已经撤掉，没有留在工程里。 |
| [51286140351](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51286140351) | cdea327 | `xcode-27`（Xcode 27.3），iPhone 18 Pro，**iOS 27.3**，同一个试验，全程录屏，同样按设计是红的。现在用的写法两次都带回搜索框，和新的列表一起出现，没有跳动，再往下滑照样收起。 |
| [51289713419](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51289713419) | f7a8d18 | `macos-latest`（Xcode 26.6），iPhone 17 Pro，**iOS 26.4**，同一个试验，全程录屏，同样按设计是红的。结果和 iOS 18.5 一样：现在用的写法两次都带回搜索框，没有跳动。 |
| [51290592282](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51290592282) | 07966e3 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，其余测试的第一份（22 项），第一次编译撤掉试验代码以后的提交，没有警告。21 项通过，包括 `testCaptureLanguages`（16 种语言，搜索框的高度都一样）、切换到阿拉伯语再切回、逐帧和拖动定位、长按倍速，以及把一个文件夹和一个文件一起删掉。`testVerticalSwipeSwitchesVideosInTheCurrentList` **没有通过，是测试的问题**：这一次点过搜索框以后，模拟器一直不报告动画结束，每一步都多等 1 分钟；打开的正好是列表里最后一个视频，测试靠“已经是最后一个”的提示改往反方向滑，等它去看时提示早已消失。已改为看文件名有没有变。86 张截图看过，没有发现问题。 |
| [51293166479](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51293166479) | 07966e3 | `macos-latest`（Xcode 26.6），**iPad Pro 13 英寸（M5），iPadOS 26.4**，第 11 到 13 条改好之后的 13 项，**全部通过**：主要页面、多选、横屏、三种大小的窗口、十二种语言和字号下的空媒体库、文件夹里的搜索、「操作手势」、网格和列表之间的多选，以及每个列表上方的搜索框。71 张截图看过，没有发现问题。 |
| [51295092828](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51295092828) | 717e338 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，其余测试的第二份（20 项），**全部通过**：左右拖动、长按倍速、A-B 循环、「看清」、当前列表、保存原帧、不允许访问照片、损坏的文件、从别的 App 打开文件、降低透明度后的多选、可变帧率的帧号，以及次要页面的无障碍检查。20 张截图看过，没有发现问题。 |
| [51297743228](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51297743228) | 9ea3832 | `xcode-27`（Xcode 27.3），iPhone 18 Pro，**iOS 27.2**，搜索框相关的 4 项，全程录屏，**全部通过**：往下滑以后切换分类，十次里搜索框每次都在，包括切到网格、切到没有图片的「所有图片」，以及在那一页往上推一下再切回网格。34 张截图看过。 |
| [51293191254](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51293191254) | 07966e3 | `macos-15`，iPhone 16 Pro，**iOS 18.5**，选了 11 项（这个系统上还没跑过的）：全部通过。包括三项辅助功能检查、各语言和大字号的页面、手指按住时的画面、文件夹和文件一起删除、打开着页面时的提示、「降低透明度」下的标签栏，以及换字号后看图页停在原来的图片。216 张截图都看过，没有发现新问题 |
| [51295831335](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51295831335) | 9ea3832 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，选了 20 项：媒体库 16 项，加上这个系统上还没跑过的 4 项，**全部通过**。`testACategoryBeginsAtItsTop` 十次切换，每次新的列表上面都有搜索框（第 13 条），没有图片的「所有图片」也是。97 张截图都看过，没有发现新问题 |
| [51303928996](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51303928996) | 4bff2d1 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，媒体库 16 项，全程录屏，**全部通过**。这是最后一次改操作条（第 10 条）之后的代码：录屏里删除选中的图片时，「已选 1 项」和「取消全选」一直保留，整条一起变灰，做完收起，标签栏随后回来。87 张截图都看过，没有发现新问题 |
| [51304029068](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51304029068) | 4bff2d1 | `xcode-27`（Xcode 27.3），iPhone 18 Pro，**iOS 27.3**，媒体库 16 项，全程录屏，**全部通过**。四段录屏里打开 App，都是标题栏、搜索框和分类先出来（0.5～0.7 秒），接着是列表，中间没有别的画面；删除时的操作条和 iOS 26.4 上一样。切换分类十次，搜索框每次都在。78 张截图都看过 |
| [51303953251](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51303953251) | 4bff2d1 | `macos-latest`，**iPad Pro 13 英寸（M5），iPadOS 26.4**，最后一次改操作条（第 10 条）之后的 19 项，**18 项通过**：主要页面、多选、横屏、三种大小的窗口、十二种语言和字号下的空媒体库、文件夹里的搜索、重名提示、删除列表里最后一个视频、文件夹和文件一起删除。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` **没有通过**：语言切换本身正常，它随后退出搜索时要点搜索框旁边的按钮，而 iPadOS 26 上没有这个按钮（iPadOS 18 上有「取消」）。83 张截图都看过 |
| [51311989962](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51311989962) | 2b63e04 | `macos-15`（Xcode 26.3），**iPad Pro 13 英寸（M4），iPadOS 18.5**，13 项里 **12 项通过**，`testCaptureSmallWindow` 按设计跳过（拖窗口的一角缩小它，是 iPadOS 26 才有的）：主要页面、多选、横屏、十二种语言和字号下的空媒体库、文件夹里的搜索、「操作手势」、网格和列表之间的多选，以及每个列表上方的搜索框。52 张截图都看过，没有发现问题 |
| [51317698576](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51317698576) | c8b1e49 | `macos-15`（Xcode 26.3），iPhone 15 Pro，**iOS 17.5**，媒体库 16 项，加上上下滑切换视频、「看清」和「传文件」各一项，全程录屏，19 项**全部通过**，包括上次因测试问题没有通过的 `testACategoryBeginsAtItsTop` 和 `testVerticalSwipeSwitchesVideosInTheCurrentList`。切换分类九次，新的列表上面都有搜索框（第 13 条）。录屏里打开 App 先出现标题栏和分类（0.27 秒），接着是列表；「传文件」的开关打开后，卡片直接换成地址，只变一次（第 10 条）。82 张截图都看过，没有发现问题 |
| [51319475498](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51319475498) | 4c9e2c3 | `macos-15`（Xcode 26.3），**iPad Pro 13 英寸（M4），iPadOS 18.5**，第 14 条的第一种写法（所有 iPad 都用），和搜索、多选、语言、主要页面、横屏有关的 10 项，**9 项通过**，包括 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`。`testTheBarIsThereAfterASearch` **没有通过**：iPadOS 18 搜索时自己收起顶部的标签，测试换不了标签；截图里原来标签的位置上又出现一次「Prism」。这个系统本来就有「取消」，所以第 14 条改为只用在 iPadOS 26 以上。52 张截图都看过 |
| [51319449308](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51319449308) | 4c9e2c3 | `macos-latest`，**iPad Pro 13 英寸（M5），iPadOS 26.4**，第 14 条改好之后，和搜索、多选、语言、主要页面、横屏、三种大小的窗口有关的 11 项，全程录屏，**全部通过**，包括上次没有通过的 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`。搜索时标签、「选择」、设置和「+」都在原处，搜索中选中文件、换标签再回来都正常；阿拉伯语和最窄的窗口里也是。78 张截图都看过，没有发现问题 |
| [51329493990](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51329493990) | 76dbd2f | `macos-latest`，**iPad Pro 13 英寸（M5），iPadOS 26.4**，最终的代码（第 14 条只用在 iPadOS 26 以上，底色铺到键盘后面），3 项**全部通过**：主要页面、每个列表上方的搜索框，以及 `testTheBarIsThereAfterASearch`，它也比较了键盘小条后面和页面的颜色，现在一样。25 张截图都看过，没有发现问题 |
| [51329545461](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51329545461) | 76dbd2f | `macos-15`（Xcode 26.3），**iPad Pro 13 英寸（M4），iPadOS 18.5**，最终的代码，和搜索有关的 5 项**全部通过**。这里第 14 条不起作用，和系统原来的做法一样：搜索框占标题栏那一行，旁边有「取消」，点了以后标题栏回来；「Prism」只出现一次。19 张截图都看过，没有发现问题 |
| [51334769831](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51334769831) | ebd0b6d | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，最终的代码，媒体库 16 项**全部通过**：主要页面、多选、文件夹、重名提示、横屏、搜索和切换分类。切换分类九次，新的列表上面都有搜索框（第 13 条）。80 张截图都看过，没有发现问题 |
| [51337336201](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51337336201) | 6d35dd8 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，最终的代码，和搜索有关的 5 项**全部通过**。`testTheBarIsThereAfterASearch` 第一次在 iPhone 上跑：搜索时搜索框占标题栏那一行，旁边有关闭按钮，点了以后「选择」、设置和「+」都回来。19 张截图都看过，没有发现问题 |
| [51337724374](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51337724374) | 6d35dd8 | `xcode-27`（Xcode 27.3 RC），**iPhone Duo，iOS 27.3**，最终的代码，带录屏。6 项通过：合上、半开和展开时的媒体库、多选和播放页，主要的次级页面、文件夹里的搜索、操作手势、每个列表上方的搜索框，以及多选时切换网格。第 7 项 `testTheTabsComeBackHoweverASelectionEnds` 按设计跳过，因为合上的 Duo 标签在侧边，不占底部。33 张截图和三段录屏看过：操作条的按钮不和标签重叠；打开 App、切换分类和进出多选时没有闪过别的页面 |
| [51343819578](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51343819578) | 5723449 | `macos-15`（Xcode 26.3），iPhone 16 Pro，**iOS 18.5**，最终的代码，补两项，都通过：`testTheBarIsThereAfterASearch`（搜索框旁边有「取消」，点了以后标题栏回来）和 `testTheTabsComeBackHoweverASelectionEnds`。15 张截图都看过，没有发现问题 |
| [51340559449](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51340559449) | 6d35dd8 | `xcode-27`（Xcode 27.3 RC），**iPad mini（A20 Pro），iPadOS 27.3**，最终的代码，和搜索、窗口有关的 11 项**全部通过**。第 14 条第一次在 iPadOS 27 上看到：搜索时标题栏一直在，搜到以后能直接点「选择」，键盘小条后面和页面一个颜色。也是第一次在小尺寸的 iPad 上跑：竖着三列网格，横着五列，两档小窗口里都没有挤。71 张截图都看过，没有发现问题 |
| [51339046984](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51339046984) | 6d35dd8 | **本版的安装包。**`macos-latest`，Xcode 26.6（17F113）Release 构建成功，没有编译警告，生成 `Prism-0.3.14-28-unsigned.ipa`（16 MB，在运行页面 Artifacts 的 Prism-unsigned-ipa 里，未签名）。构建后检查：17 种语言的 398 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 227 个中文键都在目录中，App 包内 6766 条编译后的字符串与目录一致；包里的 Info.plist 是 0.3.14（28）、最低 iOS 17.0、深色外观，隐私清单也在，没有测试素材 |

77 项 UI 测试在各系统上通过的情况（每一项都是在表里某个提交上通过的，不都是最后一个提交）：iPhone 上，iOS 26.4 和 18.5 各 75 项，17.5 是 74 项，27.3 是 28 项，27.0 是 15 项，27.2 是 4 项；iPad 上，iPadOS 26.4 是 21 项，18.5 是 15 项，27.3 是 11 项；iPhone Duo 上，iOS 27.3 是 7 项，27.2 是 3 项。iPhone 上缺的两项要用别的设备：`testCaptureSmallWindow` 在 iPad 上通过，`testCaptureFoldingPhone` 在 iPhone Duo 上通过。17.5 上还缺 `testTheBarIsThereAfterASearch`，它没有在那里跑过。App 的代码最后几次改动是 4bff2d1（删除和移动时的操作条）、7a85e96（只影响 iOS 27.0 和 27.1 的搜索框）、4c9e2c3 和 3461ada（iPadOS 26 以上搜索时的标题栏）、76dbd2f（媒体库的底色铺到键盘后面）；之后在 iPhone（iOS 18.5 和 26.4）、iPad（iPadOS 18.5、26.4 和 27.3）和 iPhone Duo（iOS 27.3）上重跑了和媒体库有关的测试。

UI 测试能确认改过的流程仍然走得通，截图能确认各语言、几档字号和各种屏幕上的排版，逐帧看的录屏能确认打开、切换和删除时有没有闪。没有测到的有：任何一台真机；真实 Wi-Fi 下的上传、快满的手机、从移动硬盘和 iCloud 导入；蓝牙耳机和 VoiceOver 的朗读；iOS 17.0～17.4、iOS 27.1、iPadOS 17；iOS 27.0 上第 13 条最后的写法，以及 iPad 上的 27.0（那个模拟器一再卡死，没有结果）；合上的 iPhone Duo 横着拿，以及它的分屏；AX1、AX3、AX4 三档字号。这些要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 0.3.13（Build 27）历史验证记录

基于 0.3.12（Build 26）。这次重新读了 App 的全部源码，修正了导入、文件名、文件夹搜索、外挂字幕名称、竖拍照片尺寸、iPad 上的文字、几处放不下的按钮、分类栏的选中状态、标题栏字体、末尾的帧号、空页面闪烁、可用空间的计算和上传网页的空间提示，并更正了隐私政策里一处和 App 不符的说明。第一次在 iOS 18.5、iOS 27 和 iPhone Duo 的模拟器上看了界面，修正了那里的显示问题（第 19～21 项）。解码和渲染没有改，播放控制只有启用和停用声音的系统调用移到了后台（第 22 项）。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 或 iPad 真机上测过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **怎么找的**　逐个文件读代码；能在本机重现的先重现再改。本机现在有 Swift 6.0.3 工具链，可以在 Linux 上运行 PlayitCore 和 PlayitTransferCore 的测试（App 仍由 GitHub Actions 编译）。`ios.yml` 新增一步，在 macOS 上运行同样的测试：文件名长度、锁定的文件、照片的旋转信息，苹果系统和 Linux 不一样。截图测试新增系统最大的一档字号（AX5）、首页空媒体库和子文件夹搜索。
2. **导入大文件时媒体库停住**　以前复制整个文件都占着媒体库的锁和 `LibraryWorker`，期间打开文件夹、改名、移动、删除都要排队，从移动硬盘或服务器复制几 GB 时会等几分钟。现在先在锁里检查类型、名称和剩余空间，再到锁外、单独的队列上复制成隐藏文件 `.playit-import-<UUID>`，完整后才在锁里移到目标位置。`testTheLibraryStaysUsableWhileAFileIsCopied` 用一个停在半途的复制确认：期间可以扫描、列出文件夹、改名和记录播放位置，扫描结果里没有半个文件。App 在复制途中被关掉时，隐藏文件在下次启动时删除（`testCopiesCutOffByClosingTheAppAreRemovedAtTheNextLaunch`）；以前会在媒体库里留下打不开的半个文件。导入期间屏幕保持常亮，因为锁屏会让 App 停下来。
3. **iCloud 和锁定的文件**　从 App 之外选的文件改为经 `NSFileCoordinator` 读取，还没下载的文件由系统先取回。锁定（uchg）的原件复制后仍带着锁，不能改名和删除；现在复制后去掉，macOS 上的 `testLockedOriginalsArriveUnlocked` 确认。
4. **文件名**　0.3.12 用 `CharacterSet.controlCharacters` 检查名称，它还包含零宽连接符（U+200D、U+200C 等格式字符），所以 晨跑🏃‍♂️.mp4、心动❤️‍🔥.mp4 和波斯语名称在导入时被拒绝，用 USB 拷进来也不显示；240 字节的上限又让超过 78 个汉字（加 .mp4）的名称被拒绝。以上都在本机用 0.3.12 的代码重现过。现在只拒绝真正的控制字符、斜杠和以点开头的名称，长度交给文件系统判断（`lstat` 返回 `ENAMETOOLONG`），太长时从名称末尾截短，保留编号和扩展名。macOS 上实测：上限是 255 个字符，“.MOV” 前面能放 251 个汉字；系统把 é 拆成 2 个字符、한 拆成 3 个，所以分别能放 125 和 83 个。上传网页的文件按同样规则保存，重名从 (2) 开始编号。
5. **文件夹搜索**　以前只在当前这一层的文件夹里找，而文件是在所有子文件夹里找的。现在文件夹也查找下面的每一层，不在当前文件夹里的结果多一行写明位置。搜索文字去掉首尾空格（键盘联想会自动加一个）。读完之前显示“正在读取文件夹…”，不再先说文件夹是空的。新的 UI 测试 `testFolderSearchFindsSubfoldersAndSaysWhereTheyAre` 覆盖这一流程。
6. **外挂字幕名称**　mpv 的 `sub-add` 不带标题时用文件名作标题，而 Prism 导入的副本用随机名称。用 mpv 0.37 试过：不带标题时列出随机名称，带标题时列出原名并选中。现在传入原文件名。复制移到后台，超过一天的旧副本会清理。
7. **照片尺寸**　`PixelWidth`、`PixelHeight` 不计旋转标记，竖拍照片显示成横的尺寸。`PhotoPixelSize` 按标记 5～8 交换宽高，macOS 上用系统写出的 JPEG 和 HEIC 确认。旧版本记录的尺寸在升级后重新读取一次。
8. **iPad 上的文字**　0.3.12 的记录里把 30 条写着“手机”或“iPhone”的文字留给你决定。无论是否保留 iPad 支持，让两种设备上的文字都准确不会有坏处，所以这次改了：这 30 条在字符串目录里按设备分开，iPad 上写 iPad，其他设备不变，17 种语言共 456 条 iPad 文字。`check-localizations.py` 检查 iPad 文字不出现 iPhone，并核对编译后的 App（Xcode 26.6 把通用文字放在 `Localizable.strings`，iPad 文字放在 stringsdict）。
9. **A–B 编辑条和倍速**　估算宽度（以相近字体代替，不是真机测量）：超过一小时的视频设好两点后，编辑条需要约 339 pt，375 pt 宽的手机只有 323 pt，时间会折成两行；倍速按钮从 AX1 起会截断数字。两处改用 `ViewThatFits`，放不下时分行。「清除」在没有内容可清时隐藏而不是移走，设 A 点时按钮不再移位。播放画面上的控制最多放大到 AX2。
10. **成对的按钮和手势说明**　传文件页 0.3.12 用的规则移到 `ButtonPair`：标题都能在一行内就并排，否则上下排列。首页空媒体库的两个链接估算宽度：法语 368、西班牙语 358、印地语 368 pt，402 pt 宽的手机只有 354 pt；保存原帧的两个按钮在多种语言里也放不下。「操作手势」的图标列原来固定 38 pt，大字号下图标压到文字上，现在随字号变宽，辅助功能字号下图标排在文字上方。AX5 的截图里，「保存到相册」的字几乎顶到按钮的上下边，「存储到文件」比「分享」矮 12 pt（两个图标高度不同）：按钮样式加了上下各 8 pt 的留白（默认字号下高度仍是 44 pt），并排的两个按钮取较高的一个的高度。上下排列时两个按钮原来也不一样高（AX5 下 60 和 73 pt，分享图标比文件夹高），现在由 `EqualRows` 排版，有底色的按钮都取较高的一个的高度。自绘的 `DesignIcon` 和文字并排时随文字放大，最多 1.75 倍，圆形按钮里的保持原大小。开启接收后，可用空间和剩余时间在同一行：估算意大利语要 352 pt、俄语要 334 pt，402 pt 宽的手机上卡片里只有 330 pt，改为放不下时上下排列。倒计时用的 D-DIN 数字不等宽（1 比 8 窄 36%），现在按最宽的数字留出位置。同一张卡片里要在电脑上输入的地址原来最多缩小到 60%：估算 402 pt 宽的手机上，“192.168.64.2:8080”从 AX3 起、“192.168.100.123:8080”从 AX2 起放不下，会以省略号结尾；现在辅助功能字号下地址单独占一行，最多可缩小到 30%，估算 320 pt 宽、AX5 下最长的地址也完整。
11. **分类栏和最大字号的媒体库**　这一轮的截图第一次拍到 AX5（最大一档），并放大看了颜色。分类栏选中的一格是 (42, 46, 51)，轨道是 (42, 44, 50)：系统会在控件底色上再叠一层半透明的灰，叠在 Surface 上正好和选中块一样亮，只剩文字粗细能分辨。现在底色透明、轨道 (34, 35, 40)，选中块 #4E5359，对比度 2.02:1；未选中的文字从 3.7:1 提高到 7.2:1。AX5 下标题显示成“所…”、上下被切：控件固定 32 pt 高、三格等宽，而 SwiftUI 的分段选择器直接使用给定的字号。新的 `SegmentedPicker` 仍是系统的 `UISegmentedControl`，按最长的标题和实际宽度决定字号，高度随之增加；俄语的“Изображения”等宽时只能放大到约 16 pt，这时改为按标题长短分配宽度。同一屏还改了：行里的格式和大小可以换行（在圆点后面断开，圆点不会落到行首），文件名最多三行，扩展名前面可以换行（以前“sample-rotated.mov”的最后一个字母单独占一行），时长标签最多放大到 XXXL，数量和排序在辅助功能字号下各占一行，多选底栏分成两行、最多放大到 AX2。「更多」里打开菜单的五行（播完后、长按倍速、音轨、字幕、字幕大小）原来由系统的选择器排版。先把图标移到选择器外面，值换行时能和标题对齐了，但 AX5 的截图里它把“停在末尾”折成两行，行高只够一行，上面的标题被切掉；值也一直是白色，给选择器设的灰色不起作用（截图上量得 #F1F3F7，旁边的行是 #ABB0B6）。现在这五行和其他行一样由 `ListValueRow` 排版，上面盖一个透明的 `UIButton` 打开系统菜单，菜单从值的位置弹出（值换到标题下面时也是，按值当时在屏幕上的位置计算），读屏读到标题和当前的值。按钮第一次在苹果芯片的模拟器上量到 39.4 pt 高，而行高 50.3 pt，行的上下边缘点了没有反应；现在按钮占满整行。
12. **标题、小字和末尾的帧号**　把 0.3.12 的截图放大到原尺寸逐张看，发现：标题栏的“About Prism”是系统字体，旁边的“Done”是 D-DIN。`AppAppearance` 用 `UINavigationBar.appearance()` 设了标题字体，但每个页面都用 `toolbarBackground` 设底色，SwiftUI 会因此换上自己的外观，标题字体回到默认。现在由 `appBar` 自己画标题，同时照常设置 `navigationTitle`（返回按钮的菜单和测试用它），标题栏的几项设置也集中在这一处；开源许可的页面以前漏了底色。iPad 的标签栏在标题栏中间，iPadOS 26 会省掉标题，文件夹页因此没有名称，现在放在返回按钮旁边，`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre` 检查名称在屏幕上，而且只出现一次。分组标题和说明跟着面板的 `foregroundStyle` 变成了白色，改用统一的 `sectionCaption()`（Muted）。俄语加入使用系统字体的语言。等宽数字（系统字体）只给时间、计数和地址用；「关于」的版本号和「已选」面板的文件大小也用了它，夹在 D-DIN 的行里，改用行里的字体。帧号：停在末尾时 mpv 报告的是结尾的时间，比最后一帧晚一个帧间隔，`estimatedNumber` 现在用总时长限制，新单元测试覆盖 30、29.97 帧/秒和时间戳有偏移的情况。
13. **媒体库里会移动的位置**　把同一页平时和选择时的截图放在一起量，有三处对不上，0.3.12 就是这样。点「选择」后导航栏少了两个按钮，iOS 26 把标题“Prism”从标志旁边移到屏幕中间；现在名称和标志是同一个按钮，字号固定，标题的位置放一个 1 pt 的透明占位（空着的话系统会自己画标题）。文字右移到 160 pt，分隔线仍从 128 pt 开始，改 `listRowInsets` 也不会让系统重画；现在分隔线画在行里（`LibraryRow`）。数量那一行在视频列表、视频网格和图片里分别在 240.3、242.0、236.3 pt，现在列表和网格用同样的边距，至少 44 pt 高，默认字号下四个页面都在 240.3 pt。XXXL 下列表里仍比网格低 3.6 pt，因为系统给列表行的最小高度随字号变大，现在固定为 44 pt。名称改过两次：第一次让它在按钮多时可以缩小，截图上却缩成了标志旁边的一条竖线——标题栏只给左端的项目它能接受的最小宽度，而可以缩小的文字几乎没有下限。现在名称按自己的宽度显示，页面不到 360 pt 宽时（小屏手机开启缩放显示，或 iPad 分屏）省略，把位置留给按钮。iPad 上返回按钮旁边的文件夹名称也能缩小，所以同样改为按文字的宽度要位置，最多到标签栏为止。另外，底部标签栏的文字从 XXXL（17 pt）起碰到图标，现在最多放大到 13 pt；iPad 顶部的标签栏用系统自己的字体，不受影响。
14. **断行和从右到左**　俄语「传文件」页的一句说明以“сети…”结尾，少了后面的“Wi-Fi”。从宽度推断，系统画文字时把只有一个字母的“и”移到下一行，算高度时没有移，所以少算了一行；没有查到 Apple 的说明。俄语排版本来就不把这类词留在行尾，所以 133 条俄语文字在单字母词后面和破折号前面用不换行空格（U+00A0），57 条法语文字在 ? ! : ; 和引号里面也用。数字和单位之间同样不再断开（“95.57 GB”）。俄语里有 10 条写了字母 ё，其余写 е，同一页上会同时出现“Еще”和“ещё”；Apple 的俄语支持页面（抽查两页，约 7,800 词）一个 ё 也没有，统一写 е。「文件信息」里的丢帧数和首帧时间也和前面的文字、后面的单位连在一起，俄语里的“0”曾单独落到下一行。阿拉伯语里，文件名下面的“MP4 · 1920 × 1080 · 12 MB”以拉丁字母开头，整行按从左到右排列；现在开头加从右到左标记，每一段单独隔离（`MediaFormatting.details`）。另有三处符号排错了边：滑动快进时的正负号在数字右边（“1+”），长按提示和手势说明里写成“×2”，而按钮上是“2×”；前两句加了方向标记（U+200E、U+200F），说明里调换了先后。许可证原文是英文，在阿拉伯语界面里也从左往右排。`THIRD-PARTY-NOTICES.txt` 的段落原来每 80 个字符断一次行，手机上一行长一行短；去掉了段内换行，除空白外内容逐字相同，LGPL 和字体许可证的原文没有动。
15. **空页面闪烁**　导入期间媒体库每 2 秒刷新一次，读取时长时更频繁；没有内容的页面每次都短暂切换到“正在检索…”。现在只有分类、搜索或文件夹改变后还没有结果时才显示加载圈。
16. **上传网页的空间提示**　手机拒收放不下的文件时会立即关闭连接，而浏览器还在发送，这个回答可能丢失（[RFC 9112 第 9.6 节](https://www.rfc-editor.org/rfc/rfc9112.html#section-9.6)），网页就显示成连接中断。现在网页在发送每个文件之前先带着文件大小问一次手机（`X-Prism-File-Size`，回答 `fits`），由手机判断放不放得下，和真正接收时用的是同一段代码；同一时间另一个网页正在传的文件也算在内。手机没有回答时整个队列暂停，什么都不发。取消放不下的那个文件后，后面的文件自动接着传；因为断线而暂停时不会自动重连。网页上的大小也和手机上写得一样：小数点还是逗号、末尾要不要写 0。`scripts/test-upload-page.cjs` 共 17 项，并用 Chromium 打开真实的上传网页、连一个空间不足的模拟接收端核对过（简体中文、阿拉伯语和手机宽度的德语）。
17. **可用空间**　导入、接收和传文件页以前都读 `systemFreeSize`，它不含系统可以清除的空间。Apple 的文档要求，保存用户主动要求的内容时查询 [`volumeAvailableCapacityForImportantUsageKey`](https://developer.apple.com/documentation/foundation/checking-volume-storage-capacity)；开发者论坛上有人遇到前者不到 10 GB、而「设置」里显示 116 GB 的情况（[826582](https://developer.apple.com/forums/thread/826582)）。现在三处都经过 PlayitCore 的 `StorageCapacity`，取两个值里较大的一个：系统在有些卷上不知道后一个值，会返回 0；删除文件后，前一个值立即变化。真正写入时如果系统没能及时腾出空间，仍会提示空间不足并清理没写完的文件。读取改到后台线程。网页原来按 1024 换算，手机按 1000，同一个数字两边看到的不一样，现在都按 1000。可用空间会发给打开网页的电脑，Apple 要求先得到用户允许（隐私清单理由 85F4.1），所以开关旁边写明这一点，隐私政策也补上。「传文件」页另外改了四处：电脑断网后数据不再到达，页面却一直显示最后的速度，直到 45 秒后判定超时，现在停 2 秒就不再显示；超过两行的文件名从末尾截掉，看不出是第几部分，现在和媒体库一样从中间省略；状态行写着正在接收或刚存好的文件名，名字长短不同，卡片就一会儿高一会儿矮，把下面的列表推上推下，现在这两种状态只占一行；速度的单位以前一律是“/s”，俄语里成了“МБ/s”，现在随语言（“МБ/с”“م.ب./ث”）。
18. **隐私政策和说明**　隐私政策和技术支持页写着离开「传文件」页就停止接收，实际上切换到媒体库时仍在接收，关闭开关、进入后台或满 1 小时才停止。已改正，生效日期改为 2026-12-23（中英文）。开始使用、上架说明和传输模块说明里相应的地方一并更正。
19. **iOS 26 以前的系统**　这一天 `macos-latest` 常常没有空闲的机器，改用 `macos-15`，它的模拟器是 iOS 18.5，第一次看到 App 在 iOS 26 以前的样子，找出五处问题。「＋」用的是给实心圆配的深色 #061925，而 iPadOS 18 的标题栏和 iOS 26 一样不画那个圆，深色图标就落在深色的栏上；现在所有系统都用强调色，`testCaptureMainScreens` 按截图的像素检查标题栏的三个按钮看得清。iPadOS 18 把打开的文件夹的标题放在标签栏下面另起一行，加上返回按钮旁边的名称就显示了两遍；现在只有 iPadOS 26 把名称放在返回按钮旁边。系统在标题栏底部画的线离分类栏只有 2 pt；媒体库首页不再画这条线，iOS 26 本来就没有。搜索框的高度不随字号变（iOS 18 是 36 pt，iOS 26 是 44 pt），AX5 下的文字上下被裁掉；字号现在最多 28 和 34 pt。「更多」里没有值的行，高度由图标决定，而各个符号高矮不同：AX2 下「锁定触控」44 pt、「分享视频」63 pt（iOS 26 上是 63 和 71 pt）；现在每个图标占同样的高度。Xcode 26.3 提示的一处并发警告（`TransferView` 在闭包里读主线程的属性）也改掉了。之后在 iPhone 16 Pro（iOS 18.5）上又看了 117 张截图，发现“标题加值”的行在两个系统上不一样，0.3.12 就有这个问题：这种行用的是系统的 `LabeledContent`，iOS 26 在一行放不下时把值换到标题下面；iOS 18 在「关于」里也换行，但行高仍按一行算（德、法、西、意、日、葡语的“反馈邮箱”是 44 pt，应该是 58 pt），在「更多」里则从不换行，AX5 下值被截断。现在由自己的 `TitleAndValue` 排版：两边都放得下时在同一行、首行基线对齐，否则或在辅助功能字号下，值在标题下面。第一版之后再量，默认字号下两行文字的行仍只有 44 pt 高（上下各剩 4 pt）：iOS 18 的列表只在内容超过约 40 pt 时才加上下留白，而这两行一共 36.7 pt；改为至少按 42 pt 计算。「更多」里能打开菜单的五行还有一个这一版自己带来的问题：行上盖着的 `UIButton` 在 iOS 18 上会吞掉停一下（约 0.1 秒）再开始的拖动，面板不滚动，AX5 的测试因此找不到下面的行；现在行本身是列表的按钮，松手时用 [`performPrimaryAction()`](https://developer.apple.com/documentation/uikit/uicontrol/performprimaryaction())（iOS 17.4 起）打开菜单，`testADragFromARowWithAMenuMovesTheList` 覆盖。iOS 17.0～17.3 仍用原来的按钮，没有测过。AX2 下，文件名占两行的行少了“格式 · 分辨率 · 大小”这一行：行高由文字算出，系统取整后差零点几 pt，`ViewThatFits` 就判为放不下；辅助功能字号下不再判断。
20. **左右两端对齐**　系统的页边距不是固定的：不到 414 pt 宽的 iPhone 上是 16 pt（横握时也是），更宽的 iPhone 和 iPad 上是 20 pt，iPhone Duo 外屏上有栏的一侧是 0。搜索框由系统排版，跟着这个边距走；分类栏、数量、列表、网格、多选底栏和传文件页的卡片写死 20 pt，所以在大多数 iPhone 上两边各比搜索框缩进 4 pt，在 Duo 上右边差 20 pt。现在 `readingPageMargins()` 向页面所在的 `UIViewController` 取 [`systemMinimumLayoutMargins`](https://developer.apple.com/documentation/uikit/uiviewcontroller/systemminimumlayoutmargins)，页面内容都用它。另外两种办法不行：[iOS 27.2 的发布说明](https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27_2-release-notes)写明，从 iOS 27.1 起普通 `UIView` 的 `layoutMargins` 是 0；SwiftUI 的 `scenePadding` 在 iOS 上只是固定的默认边距。`testCaptureMainScreens` 核对分类栏和第一行的两端与搜索框相差不超过 1 pt。播放页的两侧原来都按安全区较大的一侧留空，现在各按各的；从右到左的语言里左右对调，也一并处理。「操作手势」「保存原帧」、许可证全文和导入进度条原来各有固定的 16 或 20 pt，也改用同样的边距。排序后面的“↓”在俄、土、越、泰、印地、阿拉伯和韩语里超出边距 2～3 pt：D-DIN 没有箭头，代替它的字体两侧空白不一样；现在各语言都用系统字体画箭头。
21. **Xcode 27 和 iPhone Duo**　第一次用 Xcode 27.3 构建：App 的代码没有警告，界面在 iOS 27.0 和 27.3（iPhone 18 Pro）、27.2 和 27.3（iPhone Duo）的模拟器上看过。iPhone Duo 合着用外屏（466 × 678 pt）时，系统把图标按钮、标签、时间和信号排成右侧的一竖栏，文字按钮、标志和标题留在顶部。这里有两处不对：页面内容两边都留 20 pt，右边比搜索框多缩进 20 pt（第 20 项）；播放页给竖栏留的位置左右各留了一份，视频名称被缩短。iOS 27.3 的模拟器可以由程序设置铰链角度（[`XCUIHinge`](https://developer.apple.com/documentation/xcuiautomation/xcuihinge)，27.2 不行），`testCaptureFoldingPhone` 因此能依次展开、合上、半开、再展开，看到了内屏（951 × 669 pt）上的媒体库、选择、网格、传文件、关于、播放器和「更多」：排版正常，播放中开合时画面跟着变，控制按钮一直在屏幕上。展开后播放页右侧给时间留的竖栏是空的，因为横屏播放时状态栏总是隐藏；现在只在高度紧凑的横屏（普通 iPhone 横握）隐藏，展开的 Duo 和横放的 iPad 上，时间和电量跟着控制按钮一起出现和隐藏。第三处只在 iOS 27.3 的 Duo 上出现：首页的搜索框不见了，合着时从打开 App 起就没有，展开后切换一次标签也会消失；打开 App 时，同一台 Duo 在 iOS 27.2 上有，iPhone 在 iOS 27.0 上有；iPhone 和 iPad 在 iOS 18.5、26.4 上一直都有。后来在 iPad mini（iOS 27.0）上看到，切换一次标签后它同样消失，要把列表往下拉才出来。Apple 的发布说明里没有写到，也没有查到别人的报告；普通 iPhone 不改会不会这样，没有比对过。搜索框原来设为随列表收起（`.automatic`），现在从 iOS 27.0 起，列表停在顶部时改为固定显示（`.always`），手指开始拖动时换回来，搜索框照旧给列表让位，回到顶部停下后再固定。`testTheSearchFieldStandsAboveEveryList` 在打开 App，切换网格、列表、图片、文件夹和标签页，关闭面板和播放器之后逐一检查搜索框，`testTheSearchFieldMakesRoomWhileTheListScrolls` 检查滚动时让位、回到顶部时回来；两项都在 iOS 27.3 的 iPhone Duo 和 iPhone 18 Pro 上通过。已知的限制：播放 4K 视频时从外屏展开到内屏，画面仍按外屏需要的分辨率渲染，换一个视频才恢复，因为 MPVKit 的 MoltenVK 后端不会得知窗口大小变了，画面缓冲的大小在打开视频时就定下；1080p 及以下不受影响。展开后竖着拿（669 × 951 pt）时，图标按钮回到顶部、标签回到屏幕下方，媒体库和播放页也正常。合着横握没有看过。
22. **播放页和多选底栏**　播放页的时间行原来垫着一条 72% 的黑色，从屏幕一边到另一边：横屏或画面填满时，它是一条 26 pt 高、边缘很硬的带子，暂停看细节时正好挡住一截画面，0.3.12 的截图里也看得见。现在只衬在两端的文字后面。打开视频时 `AVAudioSession.setActive(true)`、关闭时 `setActive(false)` 都在主线程上调用，要等系统答复才返回，正好在播放器滑入滑出的时候；iOS 27 的模拟器为此给出警告（“This method can lead to UI unresponsiveness if called on the main thread”）。现在两个调用都在一个串行队列上，所有播放器共用，切换视频时先停用再启用的顺序不变；解码器等声音启用后才启动，和以前一样。来电等中断之后的恢复仍在主线程上，那时画面是停住的。多选底栏在 XXXL 下两行文字顶满整条栏，离上边线只有 2 pt，现在上下至少留 5 pt，默认字号下高度不变。「看清」按钮的宽度取决于屏幕：375 pt 宽时能用 112 pt，402 pt 时 125 pt，而中文在 AX2 下要 121 pt，俄语在默认字号下要 106 pt、AX2 下要 188 pt，放不下时只剩图标和“…”；现在先省掉图标，再略微缩小文字，词保持完整。竖拍视频的「保存原帧」，画面按页面的宽度排，在 402 × 874 pt 的手机上高 643 pt，「保存到相册」从 850 pt 处开始，只露出一条边；0.3.12 也是这样。现在画面最高为面板的 55%，`testRotatedVideoGivesUprightFrames` 顺带核对两行按钮不用滚动就能点。手指按住时才有的提示，这一版第一次拍到（`testCaptureUnderAFinger`：测试按着不放，另一个线程同时截屏），看出两处 0.3.12 就有的问题。在画面上左右滑动时，进度条跟着走，不透明度却只有 35%，像不能用一样；现在和直接拖它时一样亮、一样粗。提示里的秒数把滑过的距离四舍五入，下面的时间却舍去小数，从 0:00 滑到 0.77 秒就写着“快进 +1 秒”和“0:00”；现在是两个显示出来的时间之差（`ScreenSeekState.wholeSeconds`，有单元测试），不到一秒时写“0 秒”。
23. **搜索框的高度**　第 19 项给搜索框设了随字号变化的字体，带来一个 0.3.12 没有的问题，逐张看各语言的截图时才发现：俄、土、越、泰、印地和阿拉伯语的界面用系统字体，而用了“固定字号的系统字体”，系统排出的搜索框要高得多：iOS 26 上 62 pt，其他语言是 44 pt；iOS 18 上 51 pt，其他语言是 36 pt；iOS 27.0 上这么高的搜索框是空白的，看不到提示文字。现在这些语言用正文样式的系统字体，默认字号下各语言一样高。`testCaptureFirstScreen` 和 `testCaptureLanguages` 现在核对搜索框里看得见提示文字。
24. **iOS 17**　第一次在 iOS 17.5（iPhone 15 Pro）的模拟器上运行，看出两处 0.3.12 就有的问题。「操作手势」里“双指捏合”的图标 `hand.pinch` 从 iOS 18 才有，在 iOS 17 上是空的，换成两个方向相反的箭头。媒体库多选时右上角的「完成」在 iOS 26 以前离屏幕边缘 24.5 pt，下面的内容是 16 pt：它和「选择」是标题栏里的同一项，后面两个按钮离开后，系统仍留着和它们的间隔；现在分成两项。新增 `scripts/check-symbols.py`，把代码里的系统图标和 Mac 自带的清单（每个图标从哪个系统版本开始有）比对，GitHub Actions 编译前运行：69 个图标在 iOS 17.0 上都有。
25. **iPad 的窗口**　iPadOS 26 起，每个 App 都可以放在能调大小的窗口里，关闭、最小化和放大三个按钮在窗口的左上角。系统的标题栏会给它们让位，播放页的按钮是自己排的，返回按钮和锁定后的「解锁」正好在它们下面，露出来的部分点到的也是窗口的按钮；0.3.12 就有这个问题。现在从 [`containerCornerInsets`](https://developer.apple.com/documentation/swiftui/geometryproxy/containercornerinsets) 读出这块位置，播放页最上面一行排在窗口按钮的右边，间隔和系统标题栏一样是 16 pt。较窄的窗口里以前还会显示横屏按钮，点了没有用，因为 App 不能转动 iPad；现在 iPad 上不显示。`testCaptureSmallWindow` 把窗口拖成三种大小，逐一看媒体库、文件夹、传文件、图片、播放页和「更多」，在前两种里点播放页的返回按钮，在最小的窗口里锁定播放页，核对「解锁」在窗口按钮的右边。
26. **窄屏和多选底栏**　iPhone 12～15 Pro 把「缩放显示」设为“更大字体”后，页面只有 320 pt 宽。模拟器没有这个设置，Debug 版因此有一个启动参数 `-prism-narrow-window` 把窗口变窄，`testCaptureNarrowPage` 用它拍中文、德语、西班牙语和俄语的各个页面。看出两处：单独的棱镜标志比页边多缩进 6 pt（系统把窄于 44 pt 的内容居中，所以给它 44 pt 的宽度；起初写成最小宽度，有名字时标题栏也只给 44 pt，点“Prism”没有反应，完整测试查出后改正）；多选底栏把词折断，例如德语的“ausgewäh”和“lt”分在两行。按字体估算，法语的底栏在默认字号下就要 440 pt 以上，所有 iPhone 都放不下，0.3.12 就有这个问题；日语和泰语选得多时也超过 iPhone 17 Pro 的 402 pt。现在一行放得下才排成一行，否则按钮换到第二行；放不放得下按两种标题里较长的一个和全部选中时的数量来算，所以点选时不会在一行和两行之间来回变。「全选」能点的高度也从文字的高度增加到 44 pt。`testCaptureLanguages` 在 16 种语言下核对数量不折行、按钮的位置不变。
27. **测试**　UI 测试共 72 项，新增 28 项：`testCaptureFirstScreen`、`testCapturePlayerLanguages`（阿拉伯语、西班牙语、葡萄牙语、俄语和越南语下的播放器、「更多」和其中的菜单，以前播放器只有中文截图）、`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre`、`testRefusedPhotosAccessLeadsToSettings`（拒绝相册权限后能跳到系统设置）和 `testWiFiTransferSaysWhatFitsAndTakesAFile`。这一项第一次测到真正的接收端：在模拟器里打开 Wi-Fi 传输，测试程序按上传网页的方式连接它，核对跳转、网页、放不放得下的回答，同一个文件发两次只存一份，放不下的文件立即拒收，只传一半就断开的文件先显示进度、再说明中断，最后在媒体库里找到传完的文件。接着四项是 `testADragFromARowWithAMenuMovesTheList`（第 19 项）、`testCaptureFoldingPhone`（在 iPhone Duo 上开合，其他机型跳过）、`testTheSearchFieldStandsAboveEveryList` 和 `testTheSearchFieldMakesRoomWhileTheListScrolls`（第 21 项）。再有五项是 `testCaptureSmallWindow`（第 25 项，只在 iPadOS 26 以上的 iPad 上运行）、`testCaptureNarrowPage`（第 26 项）、`testCaptureSecondaryLanguages`（德语、法语、俄语、阿拉伯语和泰语下的其他面板：检查所选、移动、USB 说明、保存原帧、快进间隔、操作手势和播放列表，以前只有中文截图）、`testDamagedFilesSaySoAndLeadBack`（传入没有下载完的视频和图片，打开后要说明原因，并能回到媒体库）和 `testCaptureUnderAFinger`（第 22 项，中文、法语、俄语和阿拉伯语）。最后八项是三项无障碍审查 `testAccessibilityOfMainScreens`、`testAccessibilityOfSecondaryScreens` 和 `testAccessibilityOfPanels`（第 29 项）、`testALongerVideoGoesOnWhereItWasLeft`（传入一段 20 秒的视频，看到一半退出，再打开时要从那里继续，也能从头播放；自带的样片都只有 3 秒，不记位置，所以以前测不到）、第 30 项的两项 `testTheCurrentListOpensAtTheCurrentVideo` 和 `testLeavingTheAppSaysWhyReceivingStopped`，以及 `testCaptureLargeTextPanels`（AX2 和 AX5 字号下，前面的测试没有打开过的八个页面）和 `testPagesInsideSheetsStayOpenWhenTheDeviceTurns`。另外六项见第 32、33 和 35 条：`testATakenNameIsSaidOnceAndChangesNothing`、`testAMessageOfTheLibraryWaitsForWhatIsOpen`、`testWhatAnotherAppOpensIsAnsweredOverAnOpenPage`、`testAFilmFromAnotherAppPlaysOverAnOpenPictureAndCanBeKept`、`testPagesOfTheAboutSheetStayOpenWhenTheTextSizeChanges` 和 `testTheViewerKeepsItsPictureWhenTheTextSizeChanges`。`testCaptureLargeText` 增加 AX5 和 6 个画面，其中一个是开启接收后的「传文件」页。`testCaptureLanguages` 从 10 种语言增加到 16 种（补上意大利语、法语、西班牙语、葡萄牙语、韩语和印尼语），加上默认的简体中文，17 种语言的媒体库、传文件和关于页都有截图；意大利语、俄语和阿拉伯语下还拍开启接收后的「传文件」页。`testCaptureFirstScreen` 除了 7 种语言的默认字号，还拍俄语、阿拉伯语（分类栏标题最长的两种）和简体中文的 XXXL 或 AX5。文件夹页和一页开源许可也有截图。`testCaptureMainScreens` 顺带核对标题栏的按钮看得清、页面两端对齐，`testCaptureLanguages` 核对德语“反馈邮箱”一行的高度。保存原帧测试等面板关闭的时间从 5 秒改为 15 秒：0.3.12 的录像显示是模拟器慢，不是 App 的问题。
28. **iOS 27.0 的模拟器**　在 `xcode-27` 的机器上，iOS 27.2 和 27.3 的运行都正常结束，iOS 27.0 的前 12 次里只有 2 次留下了测试结果，其余停在测试中途，或者和 GitHub 失去联系。iOS 27.0 上可能真有用户，所以要弄清是不是 App 的问题。51082313043 留下了会话日志：xcodebuild 从 14:37:21 开始往模拟器里安装 App，14:37:23 整台机器停住，这时 App 还没有启动，它的代码一行也没有运行。当时模拟器刚启动完，有 400 多个进程在等 3 个处理器。更早的一次（50995040134）也一样：系统快照里 Prism 停在系统加载程序库的地方，占 2.5 MB。第 13 次（51099990095）全程监视内存，测试通过，App 从启动到播放最多占 76 MB。所以是这台机器和这一版模拟器的问题，不是 App 的。工作流改为：先等模拟器安静下来，再单独安装 App；`scripts/watch-simulator.c` 每 1/4 秒看一次内存，模拟器里的进程无限增长时先暂停、采样，再结束它；测试前关掉 Spotlight 索引；一项测试超过 25 分钟就结束；日志先于很大的测试结果上传。
29. **触摸范围和旁白**　三项新测试用 XCTest 自带的无障碍审查逐页检查：主要页面、次要页面，以及传文件（接收中）、语言、保存原帧、倍速、A–B 和锁定。审查指出网格/列表切换按钮只有中间 15×15 pt 的图标能点到：`.plain` 样式的按钮只在画出来的地方接收触摸，外面留的空框不算。照此查了 App 里的全部按钮，还有 5 个同类问题，44 pt 的外框加在了按钮外面，只有文字或图标能点到：A–B 面板的「清除」和「完成」、续播提示的「从头播放」、传文件页的复制按钮，以及这一版新加的「打开设置」（相册权限被拒时）。前面几个在 0.3.12 里就是这样。现在整个 44 pt 范围都能点，倍速和 A、B 按钮的范围也伸进彼此之间的空隙；测试改成点在图标旁边 19 pt 处。媒体库选择栏的「全选」两个字只有 30 pt 宽，也加到 44 pt，字的位置不变。三项审查测试现在遇到 App 自己的按钮小于 44 pt 就失败；导航栏里的按钮（34 至 36 pt 高）和分类的分段控件（32 pt 高）是系统的尺寸，不算在内；左上角的 Prism 也在导航栏里，文字和标志共 28 pt 高，没有加高，「设置」→「关于与开源许可」打开的是同一页。旁白方面：看图页的分享按钮有了自己的名称；播放页上短暂出现的提示和续播位置会读出来，「从头播放」在开着旁白时停留 20 秒而不是 5 秒；时长和位置读作“1 分钟 23 秒”，不再是“1:23”（中文里容易听成钟点），用的是系统自带的写法，17 种语言在本机逐条看过；播放页的文件名和时间不再算作可以点的东西。审查报告的其余问题没有改：对比度报错的地方实测都在 6.5:1 以上，只有停用状态的「下一个视频」较暗；“标签不像人话”指的是文件名；字号报错的是栏标题、角标等有意限制大小的文字。
30. **重读代码时又发现的问题**　前四处 0.3.12 里就有。App 进入后台时，有两处代码各停一次 Wi-Fi 接收，后一处把原因盖掉：回来只看到“Wi-Fi 传输已关闭”，从来没有开过接收的人切出去再回来，也会看到这一句。去掉多余的一处，原因改成回到 App 之后读得通的说法（17 种语言），`testLeavingTheAppSaysWhyReceivingStopped` 核对两种情况。媒体库扫描时，App 正好读出的时长、分辨率和刚记下的播放位置不在扫描结果里，扫描一结束就被盖掉，要到下一次有变化时才回来；连续传入几个视频时，前一个的时长就可能这样不见。现在合并进结果（`updated(with:)`，有单元测试）。「当前列表」总是从第一个视频开始显示，手机上半屏的面板只露出前三行，正在播放的那一行还因为停用而变灰；现在打开时停在它那里，而且不再变灰（`testTheCurrentListOpensAtTheCurrentVideo`，14 个视频）。第一版只滚动一次，在 iOS 27.3 的截图里不够：5 个视频放最后一个时，那一行只在面板底边露出一条。列表滚动时按估计的行高算位置，行要进入可见范围才量出真正的高度，所以现在在页面滑入的四分之一秒里再滚几次，以量过的高度为准；`testCaptureSecondaryScreens` 也核对那一行在屏幕内。前三个视频原先不滚，因为默认字号下本来就看得到；小屏或大字号时不一定，现在也滚，但只滚到整行露出为止，上面两个按钮尽量留在画面里（`testCaptureLargeTextPanels` 在 AX2 和 AX5 下核对第二个视频）。德语、法语、俄语等 9 种语言用逗号作小数点，倍速和帧率却写着“1.5×”“29.97 fps”，手势说明里一张卡片写“0,25×”、旁边一张写“1.5×”；现在一律用逗号。无障碍审查在 iOS 26.4 上还碰到打开着的许可证自己关掉，见第 35 条。另外，旁白用上下轻扫移动进度条，以前每次都是 1 秒，一部电影要扫几千次；现在从两分多钟的视频起按长度加大，最多 10 秒。旁白播报用的一行代码让编译器给出一条警告（Xcode 里没有文件名，容易漏看），换了写法；iOS 工作流现在把编译警告列在运行页面上。
31. **最后一轮截图里看到的问题**　六处都在 0.3.12 里就有。打不开的图片，说明文字是 UIKit 按钮的标题：D-DIN 没有中文字形，UIKit 按 D-DIN 自己的行距排中文，15 pt 的字行距也只有 15 pt，上下几乎碰到；现在和打不开的视频共用一张卡片（`FailureCard`），由 SwiftUI 排版。打不开的视频，卡片前面还弹出一个提示框，说的是同一句话；现在播放器把“视频打不开”和“某个操作没成功”分开记，前者只显示卡片，旁白会读出来，后者才弹提示框（`testDamagedFilesSaySoAndLeadBack`）。锁定触控的提示和「解锁」在同一行，中文里两者已经碰在一起，更长的语言会盖住按钮；现在提示在按钮下面。在 App 里切换到阿拉伯语后，搜索框没有放大镜图标，重开 App 才有。以前切换时给每个 UIKit 视图强制方向，现在改为给整个窗口场景设方向（[`UIWindowScene.traitOverrides`](https://developer.apple.com/documentation/uikit/uiwindowscene/traitoverrides-1klo1)，iOS 17 起），但图标仍然不见（51133955288）。把搜索框内部的状态写出来才看清：系统把放大镜挂成了搜索框末尾一侧的视图，又不显示那一侧；用阿拉伯语启动时它在开头一侧。先转方向再重建界面、重设图标、强制方向等七种做法都没有用（51146045833，iOS 26 上也一样，51146014852）。现在切换过方向的界面里，每个页面出现时把它放回开头一侧（`SearchFieldSymbol`），重开 App 后用不到这一步。iOS 17.5 和 18.5 上这样还不够，放大镜仍在左端（51177025104、51169977673）：iOS 26 以前，系统在页面出现约 0.8 秒之后才挪动它（51179172972），放回的那一步来得太早。现在页面出现后的 3 秒里每 0.1 秒看一次，挪动了就放回。两个系统上都通过了（51185495543、51185544243）。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 核对中文、英文和阿拉伯语之间来回切换后，标题栏、标签栏和放大镜都在正确的一侧，搜索时和搜索后也一样。文件夹页有自己的搜索框，iOS 27 以前要下拉列表才出现；页面打开 4 秒后再下拉，放大镜也在正确的一头（51198123787、51198053526）。同一项测试的截图里还看到，从阿拉伯语换成英语后，每个文件的大小仍写着“ك.ب.”：`ByteCountFormatter` 只用 App 打开时的语言，没有语言选项。现在换过语言之后，直到下次打开 App，改用能指定语言的 `ByteCountFormatStyle`（数字仍用 0～9，“kB”写成“KB”）；没换过语言时的写法不变。测试也核对这一点。
32. **操作失败的提示**　改名、移动和新建文件夹碰到同名的文件时会失败，提示框要在输入框或面板正在关闭时弹出；媒体库的每一层页面和「传文件」页又都能显示同一个错误。读代码看不出它会不会弹不出来、或者弹两次，所以新增 `testATakenNameIsSaidOnceAndChangesNothing`：在 iOS 27.3 上三种情况都只提示一次，文件和文件夹都没有变。iOS 17.5 上不通过（51146731235）：录像里提示弹出约半秒就自己消失，来不及看。推断是看不见的「传文件」页也要显示同一个错误，显示不出来，就把错误清掉了；下面一层的文件夹页面也一样。导入可能要几分钟，失败时用户可能正开着别的页面，于是又新增 `testAMessageOfTheLibraryWaitsForWhatIsOpen`，它在 iOS 27.3 上拍到更糟的情况（51152122547）：为了弹这个提示框，SwiftUI 把打开着的「关于」、图片，甚至正在播放的视频都关掉，视频关掉后，提示框不到一秒也自己消失。iOS 26 上「关于」和图片同样被关掉（51152750941）。现在各个页面不再自己显示错误，改由 App 最外层的一个提示框来说（`MessageAlert`）：等视频和打开着的页面都关掉之后才弹，一次只说一件事，只有点「好」才算看过；等待期间又出了别的错误，就接在后面。在 iOS 17.5、18.5、26.4 和 27.3 上，「关于」、图片和视频三种情况都通过（51177025104、51169977673、51181652703、51176032442）。按钮的文字也统一成「好」，原来有几处写的是「知道了」。写第一项测试时还发现键盘会自动更正输入的名称（例如把英文名改成别的词），现在两个输入框都关掉了自动更正。
33. **从其他 App 打开文件**　视频、图片和提示框都由 App 最外层显示，这时里面的页面可能正开着「关于」之类的面板。读代码时以为视频会因此出不来，就让页面先关掉自己打开的面板，并新增 `testWhatAnotherAppOpensIsAnsweredOverAnOpenPage` 和 `testAFilmFromAnotherAppPlaysOverAnOpenPictureAndCanBeKept`。后来做了对照实验，让 Prism 什么都不关：在 iOS 27.3 上，开着「关于」、图片、改名的输入框、菜单、视频或「更多」时，外来的视频和“无法打开文件”都照样出现（51156560994）；iOS 26 上只查了提示框，也一样（51141526427）。是系统自己先收起了里面的页面，所以 0.3.12 在这两个系统上并没有这个毛病；iOS 17 和 18 上没有查旧的写法，现在的写法两项都通过（51177025104、51169977673）。先关掉面板的做法仍然保留，因为第 32 条的提示框要等页面都关掉才弹。模拟器里 `XCUIApplication.open(_:)` 会重新启动 App，测不到“正开着面板”的情况，所以测试让 App 从后台回来时自己去取文件；真正从「文件」App 分享过来的一步要在真机上看。
34. **删除前的确认**　第 32 条的第一项测试最后删除自己建的文件夹，第一次拍到了确认框：iOS 27.3 上它是一个带箭头的气泡，箭头指着文件夹里的一个视频，问的却是要不要删除整个文件夹。从 iOS 26 起，`confirmationDialog` 在 iPhone 上也是气泡（iPad 一直是），箭头指向它所附着的视图，而媒体库的三处删除确认都附着在整个页面上。现在改成提示框（`alert`）：Apple 的[指南](https://developer.apple.com/design/human-interface-guidelines/alerts)说，不能撤销的删除适合用提示框，而且要有「取消」。多选时“N 项不在当前结果中”问的是处理哪些文件，仍然是确认框，它附着在底部的选择栏上。五项涉及删除的测试改为按标题找提示框，并留下截图。
35. **打开着的页面自己关掉**　无障碍审查在 iOS 26.4 上把字号放大时，「关于」里打开着的许可证自己退回了上一页。先推断是链接所在的那一行被列表回收，改成按值打开，但重复测试时四次都照样关掉（51136106627）。让每个页面写下自己的标识后才看清：iOS 26 上每改变一次字号，媒体库页面上打开的整个面板都会重做一遍，面板自己记住的东西全部丢失；iOS 27.3 上不会（51146014852 和 51146045833）。「关于」里打开到哪一页，现在由媒体库页面记住，四次都不再关掉（51136482275）。看图时也一样：会跳回最初打开的那一张，现在同样由媒体库页面记住（`PhotoPlace`），新增 `testTheViewerKeepsItsPictureWhenTheTextSizeChanges`。「移动到文件夹」只是把列表重新读一遍，没有改。播放页的面板不受影响：「当前列表」在 iOS 26.4 上审查完字号后还开着（51105036977）；`testAccessibilityOfPanels` 另外核对字号变化后画面还停在同一帧。
36. **iOS 17 上的新建文件夹和提示框**　第一次在 iOS 17.5 上运行涉及文件夹的测试，三项都停在新建文件夹（51170792006）。录像里输入名称、点「创建」，输入框关掉，文件夹没有建出来，也没有提示，0.3.12 里就是这样。名称为空时「创建」是停用的；在 iOS 17 上，提示框弹出时停用的按钮，后来变成可点也不执行动作，只会关掉提示框，开发者论坛上有同样的报告（[737964](https://developer.apple.com/forums/thread/737964)，只看到搜索结果里的内容）。现在在 iOS 17 上「创建」一直可点，没填名称时由媒体库说明原因；iOS 18 起仍然是填了名称才可点。同一批截图里还看到提示框、确认框和它们的键盘都是浅色的：模拟器用的是系统默认的浅色外观，而 iOS 17 的提示框跟随系统，不管页面上的 `.preferredColorScheme(.dark)`；App 的浅蓝色按钮文字因此几乎看不见，输入框里是白底白字。Info.plist 现在写明 `UIUserInterfaceStyle` 为 `Dark`，`validate-project.py` 检查这一项，新建文件夹的测试也量提示框的亮度。两处都在 iOS 17.5 上确认了（51181620254）。同一次运行里还看到，iOS 26 以前系统把面板的分组标题变成全大写，“Mac”写成“MAC”，德语、法语整行大写；现在按原样显示（`textCase(nil)`）。之后又在 iOS 17.5 上跑了 9 项截图测试（51194366003），最大字号下的两个面板和 iOS 26 不一样。「已选」里的「文件大小」折成两行，因为只有这一行还在用系统的 `LabeledContent`，现在和其他带值的行一样用 `ListValueRow`。「移动到文件夹」里第二行字从图标下面开始，这是系统 `Label` 在 iOS 26 以前的排法，现在和 App 的其他列表一样分成两列。两个面板里名称前面的图标，在辅助功能字号下不再占一列：最大一档时它只给名称留下每行五个字母的宽度，“sample-rotated.mov”显示成“sampl”“e-”“rot…ov”三行。
37. **留给你决定**　是否只支持 iPhone（`TARGETED_DEVICE_FAMILY`），以及上架用的 Bundle ID。这两项没有改。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 本机 Linux（Swift 6.0.3）262 项，0 失败，1 项跳过（只能在 macOS 上测的照片格式）；GitHub Actions 的 macOS 任务上 266 项，0 失败 |
| PlayitTransferCore | 本机 Linux 和 macOS 任务上各 21 项，0 失败 |
| 上传网页 | `node --test scripts/test-upload-page.cjs` 17 项通过；另用 Chromium 打开真实网页核对过（第 16 项） |
| Swift 语法 | tree-sitter 语法检查 95 个 Swift 文件，0 个错误 |
| 本地化 | 17 种语言各 400 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键通过检查；编译后的 App 里通用文字和 iPad 文字都与目录一致 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，App 和 UI 测试的版本都是 0.3.13（27） |
| iOS 构建与测试 | GitHub Actions，见下表 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [50934493905](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50934493905) | 75dce5e | iPhone：两个核心包在 Linux 和 macOS 上的测试、App 编译通过。检查编译后字符串的一步失败，没有运行 UI 测试：新的检查以为 stringsdict 里同时有通用文字和 iPad 文字，而 Xcode 26.6 只在里面放 iPad 文字。e030c19 改正了检查，字符串本身没有问题。 |
| [50936948218](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50936948218) | e030c19 | macOS 上 PlayitCore 2 项失败，没有往下运行：新测试以为每种文字都能放 251 个字符，而 macOS 把 é 算作 2 个、한 算作 3 个（第 4 项的数字就是这次量出来的）。改的是测试，不是 App。 |
| [50938291657](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50938291657) | b6f04a9 | iPhone，选了 7 项，6 项通过：`testABEditorSetsAnIntervalWithoutReopeningTheSheet`（60 秒）、`testCaptureFirstScreen`（156 秒）、`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`（43 秒）、`testCaptureSecondaryScreens`（144 秒）、`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre`（70 秒）、`testRateChipChangesSpeedInPlace`（22 秒）。`testCaptureLargeText` 失败：AX5 下屏幕只放得下三行，多选时第 5 行被底栏挡住，列表没有生成它。测试改为先滚动到这一行；第 11 项的几处排版问题也是从这次的截图里看到的。 |
| [50942706927](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50942706927) | 87a37ff | iPad Pro 13-inch (M5)，选了 7 项，全部通过：`testCaptureFirstScreen`（212 秒）、`testCaptureLandscape`（65 秒）、`testCaptureLargeText`（330 秒）、`testCaptureMainScreens`（58 秒）、`testCaptureSecondaryScreens`（102 秒）、`testRefusedPhotosAccessLeadsToSettings`（39 秒）、`testWiFiTransferSaysWhatFitsAndTakesAFile`（41 秒）。截图里的文字写的是 iPad；macOS 上 PlayitCore 263 项通过，包括由系统写出 HEIC 照片的那一项。AX5 的截图看出按钮上下没有留白、并排的两个按钮不一样高（第 10 项）。 |
| [50946678519](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50946678519) | eb9c00a | iPhone，选了 8 项，7 项通过：`testAccurateFrameStepAndScrubKeepsPausedState`（36 秒）、`testCaptureFirstScreen`（168 秒）、`testCaptureLanguages`（237 秒）、`testCaptureMainScreens`（66 秒）、`testCaptureSecondaryScreens`（91 秒）、`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre`（61 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（42 秒）。`testCaptureLargeText` 失败两处，都是测试的问题：AX2 下第 5 行在多选底栏后面，AX5 下列表还没有生成它。测试改为选最上面一行。第 11、13、14 项里的选项行、“Prism”、分隔线、标签栏文字、俄语断行和阿拉伯语方向，都是从这次的截图里看到的。macOS 上 PlayitCore 264 项、PlayitTransferCore 21 项，没有失败。 |
| [50954030763](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50954030763) | 3f93f31 | iOS 任务没有运行：GitHub 15 分钟内没有空闲的苹果芯片机器，任务被取消。Linux 上的两个核心包和本地化检查通过。 |
| [50974095944](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50974095944) | 5df5ac4 | 同上，苹果芯片机器仍没有空闲，iOS 任务没有运行。Linux 上的检查通过。 |
| [50976526339](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50976526339) | a2f4322 | 改用 `macos-26-intel` 的机器，iPhone，选了 7 项，3 项通过：`testCaptureFirstScreen`（343 秒）、`testCaptureLanguages`（500 秒）、`testWiFiTransferSaysWhatFitsAndTakesAFile`（61 秒）。另外 4 项都在打开视频的一刻失败：App 在模拟器的 Metal 驱动里崩溃（9 份崩溃报告都是 `MTLSimDriver` → `MVKPhysicalDevice::initMetalFeatures` → `vkCreateInstance`），和以前版本在 Intel 机器上的记录相同，与改动无关。截图里发现左上角的“Prism”缩成了一条竖线（第 13 项）、XXXL 下数量一行偏低、状态圆点偏低，都在 1602a27 和 d713212 里改了。网格里 sample-motion 的缩略图花屏，列表里的同一帧正常；苹果芯片机器上的多次运行里两处都正常，判断是 Intel 模拟器的解码问题。 |
| [50982905462](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50982905462) | a2f4322 | 同一提交，苹果芯片机器，iPhone，选了 7 项，6 项通过：`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`（36 秒）、`testCaptureLargeText`（390 秒）、`testCaptureMainScreens`（68 秒）、`testCaptureSecondaryScreens`（102 秒）、`testPlayingControlsAutoHideAndVideoTapRestoresThem`（40 秒）、`testVideoSelectionSurvivesGridToggle`（23 秒）。播放器正常打开，和上一行的崩溃只在 Intel 机器上出现相符。`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores` 失败：选项行上的按钮只有 39.4 pt 高，测试要求至少 40 pt，行的上下边缘点了没有反应。000b304 让按钮盖住整行（第 11 项）；AX5 截图里文件名的最后一个字母单独占一行、上下排列的按钮不一样高，也在 000b304 和 b75803d 里改了。 |
| [50987209856](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50987209856) | b75803d | 苹果芯片机器没有空闲，iOS 任务没有运行。Linux 上的检查通过。 |
| [50989900870](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50989900870) | 5cd43fb | 改用 `macos-15`（Xcode 26.3），iPad Pro 13-inch (M4)，**iPadOS 18.5**，第一次在 iOS 26 以前的系统上运行。选了 5 项，4 项通过：`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`（52 秒）、`testCaptureLargeText`（265 秒）、`testCaptureMainScreens`（62 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（53 秒）。`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre` 失败：文件夹名称在标题栏里出现了两次，是 App 的问题。这次和截图里的其他发现见第 19 项。 |
| [50993717495](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50993717495) | 87468ca | `macos-15`，iPad Pro 13-inch (M4)，iPadOS 18.5，选了 2 项。`testCaptureMainScreens` 通过（65 秒），第 19 项的几处改动在截图里都对。`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre` 失败：画面上文件夹名称只有一个，但 iPadOS 18 把标题栏的项目和里面的文字各列一次，测试数成了两个。b521418 改为按位置判断。 |
| [50994352749](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50994352749) | df614ec | `macos-15`，iPhone 16 Pro，**iOS 18.5**，第一次在 iOS 26 以前的 iPhone 上运行。选了 6 项，4 项通过：`testCaptureLanguages`（272 秒）、`testCaptureMainScreens`（47 秒）、`testCapturePlayerLanguages`（142 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（33 秒）。`testCaptureLargeText` 在 AX5 一档失败：「A–B 区间循环」一行在屏幕外，测试现在先滚动过去。`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre` 失败的原因同上一行。117 张截图逐张看过，发现「关于」和「更多」里的值被截断或挤压、分隔线比分类栏长 4 pt（第 19、20 项）。 |
| [50995040134](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50995040134) | 5d07a97 | 第一次用 Xcode 27.3 编译，在 `xcode-27` 的 iPhone 18 Pro（**iOS 27.0**）上运行。App 自己的代码没有编译警告；`testCaptureFirstScreen`（301 秒）和 `testCaptureMainScreens`（767 秒）通过。这台机器越来越慢：`testCaptureLargeText` 在点暂停后等不到系统的回答而失败，之后 App 有一次 165 秒没能启动。测试程序当时留下的 spindump 显示，App 停在系统加载框架的阶段（dyld），自己的代码还没有运行，951 个进程里有 148 个超过 100 秒没有分到处理器，所以是机器停住了，不是 App 的问题。我取消了剩下的测试。运行中 iOS 27 给出一条警告：在主线程上启用音频会话（第 22 项）。 |
| [50995516230](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50995516230) | 5d07a97 | `xcode-27`，iPad。运行 UI 测试的一步 40 分钟没有结束，也不理会取消，只能强制停止，没有留下日志和截图。 |
| [50996290339](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50996290339) | 45056d4 | `xcode-27`，**iPhone Duo**，iOS 27.2，合着用外屏。选了 4 项，`testCaptureLandscape` 通过（78 秒），另外 3 项失败，都是测试对标题栏的假设在 Duo 上不成立：返回按钮不在导航栏里而在侧边；多选底栏盖住最后一行，点到的是「全选」；文件夹名称的计数同 50993717495。截图看出右端没有对齐、播放页两侧各空出 84 pt（第 20、21 项）。 |
| [51001723295](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51001723295) | 3e0164f | `macos-15`，iPad Pro 13-inch (M4)，iPadOS 18.5，选了 3 项，全部通过：`testCaptureLandscape`（39 秒）、`testCaptureMainScreens`（51 秒）、`testCaptureSecondaryScreens`（73 秒）。第 20 项的对齐由测试核对。横屏的截图看出时间那一行后面有一条横贯画面的深色带（第 22 项）。 |
| [51001687223](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51001687223) | 3e0164f | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 7 项，6 项通过：`testCaptureLanguages`（292 秒）、`testCaptureMainScreens`（52 秒）、`testCapturePlayerLanguages`（150 秒）、`testCaptureSecondaryScreens`（73 秒）、`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre`（39 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（37 秒）。`testCaptureLargeText` 在 AX5 一档失败：手指停一下再拖带菜单的行，「更多」不滚动（第 19 项），fece46f 改正。126 张截图逐张看过，发现值换到标题下面的行只有 44 pt 高、AX2 下少一行文件信息（第 19 项），以及七种语言里排序箭头超出页边距 2～3 pt（第 20 项）。 |
| [51001705581](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51001705581) | 3e0164f | `xcode-27`，iPhone Duo，iOS 27.2，合着用外屏，选了 5 项，4 项通过：`testCaptureLargeText`（459 秒）、`testCaptureMainScreens`（85 秒）、`testCaptureSecondaryScreens`（176 秒）、`testFolderSearchFindsSubfoldersAndSaysWhereTheyAre`（91 秒），右端已对齐。`testCaptureFoldingPhone` 失败：iOS 27.2 的模拟器不支持由程序设置铰链角度，iOS 27.3 才支持。 |
| [51004619429](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51004619429) | 21af4d1 | `macos-15`，iPhone SE（第 3 代，375 pt 宽），iOS 18.5，选了 5 项，4 项通过：`testCaptureLandscape`（38 秒）、`testCaptureMainScreens`（57 秒）、`testCapturePlayerLanguages`（153 秒）、`testCaptureSecondaryScreens`（73 秒）。`testCaptureLargeText` 失败两处：分类栏在 AX5 下正好 36 pt 高，标题没有被切，是测试的下限定高了，改为 34；另一处和 51001687223 相同。截图里 AX2、AX5 下「看清」只剩“…”（第 22 项）。 |
| [51007880319](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51007880319) | fece46f | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 4 项，全部通过：`testADragFromARowWithAMenuMovesTheList`（46 秒）、`testCaptureLargeText`（290 秒）、`testCapturePlayerLanguages`（172 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（39 秒）。 |
| [51007883798](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51007883798) | fece46f | `xcode-27`，iPhone Duo，**iOS 27.3**（运行时下载），选了 2 项。`testCaptureFoldingPhone` 通过（100 秒），第一次看到展开的样子。`testADragFromARowWithAMenuMovesTheList` 失败：合着时首页没有搜索框（第 21 项）。 |
| [51009973854](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51009973854) | 2a04c07 | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 2 项，全部通过：`testCaptureLanguages`（309 秒）、`testCapturePlayerLanguages`（181 秒）。70 张截图里，值换到标题下面的行由 44 pt 变为 64 pt（德、法、西、意、日、葡语的“反馈邮箱”，葡语的“长按倍速”），没有别的行挤在一起。 |
| [51003225842](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51003225842) | edfc237 | `xcode-27`，iPad Pro 13-inch，iOS 27。测试跑到一半，机器和 GitHub 失去联系，没有留下日志和截图。 |
| [51003700272](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51003700272) | edfc237 | `xcode-27`，iPhone 18 Pro，iOS 27.0。测试跑到 75 分钟上限仍未结束，机器停止响应，没有留下日志和截图。 |
| [51013656648](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51013656648) | 3a18230 | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 3 项，全部通过：`testCaptureLargeText`（293 秒）、`testCaptureMainScreens`（62 秒）、`testTheSearchFieldStandsAboveEveryList`（46 秒）。AX2 下每个文件都有详情，「操作手势」和「保存原帧」的边距与首页一致。 |
| [51020902911](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51020902911) | 34f89f7 | `macos-15`，iPhone SE（第 3 代），iOS 18.5，选了 2 项，全部通过：`testCaptureLargeText`（250 秒）、`testTheSearchFieldStandsAboveEveryList`（37 秒）。「看清」在 AX2 和 AX5 下都完整。 |
| [51015214798](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51015214798) | 34f89f7 | `xcode-27`，iPhone Duo，iOS 27.3，选了 3 项，全部通过：`testCaptureFoldingPhone`（96 秒，包括展开后竖着拿）、`testTheSearchFieldMakesRoomWhileTheListScrolls`（106 秒）、`testTheSearchFieldStandsAboveEveryList`（50 秒）。第 21 项的三处问题都已解决。 |
| [51019834368](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51019834368) | 34f89f7 | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，选了 3 项，全部通过：`testCaptureMainScreens`（78 秒）、`testTheSearchFieldMakesRoomWhileTheListScrolls`（55 秒）、`testTheSearchFieldStandsAboveEveryList`（65 秒）。 |
| [51020933051](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51020933051) | 34f89f7 | `macos-latest`，iPhone 17 Pro，iOS 26.4，选了 10 项，9 项通过：`testCaptureFirstScreen`（247 秒）、`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`（41 秒）、`testCaptureLandscape`（52 秒）、`testCaptureLanguages`（425 秒）、`testCaptureLargeText`（377 秒）、`testCaptureMainScreens`（72 秒）、`testCapturePlayerLanguages`（234 秒）、`testCaptureSecondaryScreens`（104 秒）、`testShaderCacheFirstFrameTimes`（183 秒）；`testCaptureFoldingPhone` 只在能折叠的机型上运行，跳过。截图逐张看过，看出六种语言的搜索框是 62 pt 高（第 23 项）。 |
| [51022505690](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51022505690) | 34f89f7 | `xcode-27`，**iPad mini**，**iOS 27.0**，选了 2 项。`testCaptureMainScreens` 通过（123 秒），列表、网格、图片、文件夹、传文件、关于、播放页和「更多」的排版正常。`testTheSearchFieldStandsAboveEveryList` 失败：切换一次标签后首页没有搜索框，是 App 的问题（第 21 项），bba5fb6 改正。 |
| [51025501848](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51025501848) | 34f89f7 | `macos-15`，iPhone 15 Pro，**iOS 17.5**（运行时下载），第一次在 iOS 17 上运行。选了 6 项，全部通过：`testADragFromARowWithAMenuMovesTheList`（28 秒）、`testCaptureLargeText`（242 秒）、`testCaptureMainScreens`（45 秒）、`testCaptureSecondaryScreens`（65 秒）、`testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`（31 秒）、`testTheSearchFieldMakesRoomWhileTheListScrolls`（26 秒）。截图里看出第 24 项的两处。 |
| [51028699067](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51028699067) | 0c66e84 | `macos-latest`，iPad Pro 13-inch (M5)，iPadOS 26.4，`testCaptureSmallWindow`，用来和下一行比对。窗口的按钮盖在播放页的返回按钮上（第 25 项）。测试在锁定一步失败：它在窗口外面滑动，没有滚到「锁定触控」，737f2e3 改正。 |
| [51028816952](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51028816952) | d115acc | 同上，播放页改过之后：返回按钮在窗口按钮的右边。测试失败的原因同上一行。 |
| [51030436668](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51030436668) | 0e2ff1d | `macos-latest`，iPhone 17 Pro，iOS 26.4，选了 2 项，全部通过：`testCaptureLanguages`（486 秒）、`testCaptureNarrowPage`（237 秒）。各语言的搜索框都是 44 pt 高，里面看得见提示文字。320 pt 宽的页面上看出第 26 项的两处。 |
| [51032389970](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51032389970) | 737f2e3 | `macos-latest`，iPad Pro 13-inch (M5)，iPadOS 26.4，`testCaptureSmallWindow`。中等大小的窗口（637 pt 宽）七个画面都正常。测试在解锁一步失败：「解锁」轻点后显示 3 秒，模拟器查找这个按钮花的时间更长，1250123 改为记下它的位置直接点。编译前比对图标的一步第一次在 Mac 上运行，69 个图标在 iOS 17.0 上都有。 |
| [51033049430](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51033049430) | e630904 | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 3 项，全部通过：`testCaptureFirstScreen`（176 秒）、`testCaptureLanguages`（315 秒）、`testCaptureNarrowPage`（170 秒）。各语言的搜索框都是 36 pt 高，六种用系统字体的语言在大字号下随文字变高，文字完整；「完成」的右端和搜索框相差不到 1 pt。 |
| [51039150749](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51039150749) | 7d025e2 | `macos-15`，iPhone 15 Pro，iOS 17.5，选了 2 项，全部通过：`testCaptureNarrowPage`（159 秒）、`testCaptureSecondaryScreens`（67 秒）。第一次看到改过的多选底栏：320 pt 宽的页面上，德语、西班牙语和俄语分成两行，词都完整，中文仍是一行。「双指捏合」有了图标，「完成」和搜索框的右端对齐，单独的棱镜标志和搜索框的左端对齐。 |
| [51035697727](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51035697727) | fa79a2c | `macos-latest`，iPhone 17 Pro，iOS 26.4，截图用的一半，12 项：10 项通过，`testCaptureFoldingPhone` 和 `testCaptureSmallWindow` 在普通 iPhone 上按设计跳过。`testCaptureLanguages` 484 秒，`testCaptureLargeText` 327 秒，`testCaptureNarrowPage` 213 秒，`testCaptureFirstScreen` 206 秒，`testCapturePlayerLanguages` 189 秒，`testShaderCacheFirstFrameTimes` 125 秒，其余不到 90 秒。16 种语言的多选底栏里词都完整，法语、日语和泰语分成两行，其余一行。 |
| [51042102520](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51042102520) | ef08e1e | `macos-latest`，iPad Pro 13-inch (M5)，iPadOS 26.4，选了 2 项。`testTheSearchFieldStandsAboveEveryList` 通过（62 秒）。`testCaptureSmallWindow` 拍完中等大小的窗口后失败：锁定后的「解锁」在窗口按钮的右边，看得见，但测试把窗口在屏幕上的位置和按钮在 App 里的位置混在一起，点到了窗口外面；c1cf2db 改正。 |
| [51038381651](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51038381651) | 7d025e2 | `macos-15`，iPhone 16 Pro，iOS 18.5，选了 3 项：全部通过。`testCaptureSecondaryLanguages` 第一次拍下德语、法语、俄语、阿拉伯语和泰语的八种面板（已选列表、移动、USB 传输、保存原帧、A-B 区间、操作手势、当前列表）：文字完整，阿拉伯语整页从右往左。多选底栏、320 pt 窄页也正常。只发现一处要改：竖拍视频的「保存原帧」，画面占满一页，「保存到相册」被挤到屏幕外，已改。 |
| [51044871014](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51044871014) | 8876013 | `macos-15`，iPad Pro 13-inch (M4)，iPadOS 18.5，选了 3 项，全部通过：`testCaptureLandscape`（46 秒）、`testPlayingControlsAutoHideAndVideoTapRestoresThem`（118 秒）、`testTheSearchFieldStandsAboveEveryList`（45 秒）。横屏的媒体库、播放页、「更多」、图片和传文件页都正常，时间和电量跟着播放控件一起出现；切换列表、网格、分类和标签，关闭「关于」和播放器之后，搜索框都在。 |
| [51038334460](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51038334460) | 7d025e2 | `macos-latest`，iPhone 17 Pro，iOS 26.4，`testCaptureSecondaryLanguages`：通过（541 秒）。五种语言的八种面板文字都完整。竖拍视频的「保存原帧」和 iOS 18.5 上一样，三个按钮都在屏幕外，cb57733 改正。 |
| [51043491743](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51043491743) | 4a149f6 | `macos-latest`，iPhone 17 Pro，iOS 26.4，选了 3 项，全部通过：`testCaptureUnderAFinger`（275 秒，第一次运行）、`testADamagedVideoSaysSoAndLeadsBack`（49 秒）、`testWiFiTransferSaysWhatFitsAndTakesAFile`（39 秒）。四种手势的提示、正在接收和中断的文件、损坏的视频都拍到了。看出第 22 项的进度条变灰和“+1 秒”，以及第 17 项的卡片高度。 |
| [51042018699](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51042018699) | ef08e1e | `macos-15`，iPhone SE (3rd generation)，iOS 18.5，选了 2 项，全部通过：`testCaptureSecondaryLanguages`（411 秒）、`testWiFiTransferSaysWhatFitsAndTakesAFile`（29 秒）。375 pt 宽的屏幕上，五种语言的八种面板文字都完整；「保存原帧」还是 cb57733 之前的样子。 |
| [51033691989](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51033691989) | bba5fb6 | `xcode-27`，iPhone 18 Pro，iOS 27.0，选了 4 项，一项也没有运行：App 编译通过，测试启动后 71 分钟没有任何输出，到时限被取消。以后的提交重新运行。 |
| [51042665030](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51042665030) | ef08e1e | `macos-latest`，iPhone 17 Pro，iOS 26.4，完整 UI 测试的一半：43 项中 42 项通过。`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid` 失败：左上角按钮的宽度是 44 pt，名字“Prism”画在按钮外面，点名字没有反应。这是 fa79a2c 引入的（第 26 项），下一个提交改正。 |
| [51053604508](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51053604508) | ad0072c | `macos-latest`，iPad Pro 13-inch (M5)，iPadOS 26.4，选了 3 项，1 项通过：`testCaptureLandscape`（75 秒）。`testCaptureSmallWindow` 拍到了中、小两种窗口的全部页面，返回按钮和「解锁」都在窗口左上角的系统按钮旁边；失败是因为「解锁」只显示 3 秒，两次点击之间隔了 3.3 秒，测试已改写。`testCaptureSecondaryScreens` 在点「移动」后 5 秒内没有等到面板：录像里按钮有按下和松开的样子，App 的日志里没有错误，此前一分钟模拟器几乎没有响应。原因没有查明，重新运行。 |
| [51056657663](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51056657663) | e5fdedb | `macos-latest`，iPhone 17 Pro，iOS 26.4，完整 UI 测试的一半：43 项全部通过（1647 秒），包括上一次失败的 `testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`，它现在点的是名字的末端。竖拍视频的「保存原帧」，画面和三个按钮都在屏幕上；接收长名字的文件时，「传文件」页的状态只占一行。PlayitCore 在 macOS 上 265 项、PlayitTransferCore 21 项，0 失败。 |
| [51055946996](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51055946996) | ad0072c | `macos-latest`，iPhone 17 Pro，iOS 26.4，完整 UI 测试的另一半：15 项里 12 项通过；`testCaptureFoldingPhone`、`testCaptureSmallWindow` 只适用于 iPhone Duo 和 iPad，在 iPhone 上跳过；`testShaderCacheFirstFrameTimes` 失败：第三次打开「更多」后，测试程序查询界面 90 秒没有等到完整的回答。同一项里前两次同样的查询各用了 3～4 秒。App 的日志里，主线程一直在回答（每一步仍是 0.2 毫秒），只是在随机的位置停顿约半秒；录像里面板弹出后的 50 秒画面没有变化，App 没有在反复重绘。是那台机器当时变慢，这一项单独重跑，结果见下面。截图里，滑动画面时进度条是亮的，不到一秒写“0 秒”，阿拉伯语的“2×”和加减号方向正确；窄屏上四种语言的「保存原帧」，按钮都在屏幕上。 |
| [51062569047](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51062569047) | bd85028 | `macos-latest`，iPad Pro 13-inch (M5)，iPadOS 26.4：`testCaptureMainScreens`、`testCaptureSecondaryScreens`、`testCaptureSmallWindow`、`testRotatedVideoGivesUprightFrames`、`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid` 5 项全部通过。上一次没有弹出的「移动到文件夹」这次正常弹出；最小的窗口（375×485 pt）里，返回按钮和「解锁」都在窗口按钮的右边。 |
| [51053400768](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51053400768) | ad0072c | `xcode-27`，**iPad mini**，iOS 27.0，选了 3 项，没有结果：App 编译通过，测试开始后整台虚拟机停住，到 75 分钟的时限被取消，日志和截图都没有留下。其中两项重新运行。 |
| [51071323467](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51071323467) | 254ef79 | `macos-latest`，iPhone 17 Pro，iOS 26.4，单独重跑 `testShaderCacheFirstFrameTimes`：通过（220 秒）。没有着色器缓存时第一次打开 5.88 秒、第二次 0.97 秒，有缓存时 2.41 秒和 0.46 秒（模拟器上的数字，只能互相比较）。至此完整 UI 测试的 58 项在 iOS 26.4 的 iPhone 上，56 项通过，2 项按机型跳过，其中 `testCaptureSmallWindow` 在 iPad 上通过，`testCaptureFoldingPhone` 在 iPhone Duo 上通过。 |
| [51071803696](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51071803696) | a7b4987 | `macos-15`，iPhone 16 Pro，**iOS 18.5**：最后两次改动涉及的 5 项全部通过（`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`、`testCaptureMainScreens`、`testCaptureUnderAFinger`、`testRotatedVideoGivesUprightFrames`、`testTheSearchFieldStandsAboveEveryList`）。截图里“Prism”的名字、「保存原帧」的三个按钮、滑动时的提示和进度条都和 iOS 26 上一样。 |
| [51080726183](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51080726183) | 75c1b0c | `xcode-27`，iPhone 18 Pro，**iOS 27.3**：`testCaptureFirstScreen`（207 秒）、`testTheSearchFieldMakesRoomWhileTheListScrolls`（41 秒）、`testTheSearchFieldStandsAboveEveryList`（63 秒）全部通过。截图里俄语、印地语，以及 XXXL 和 AX5 字号的俄语、阿拉伯语，搜索框高度正常，提示文字看得见。 |
| [51062395372](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51062395372) | bd85028 | `xcode-27`，iPhone 18 Pro，iOS 27.0，选了 4 项，没有结果：到 75 分钟的时限被取消，日志来不及上传。以后的运行加了监视内存和 CPU 的脚本，并先上传日志。 |
| [51070059284](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51070059284) | 254ef79 | `xcode-27`，iPad mini，iOS 27.0，选了 2 项，没有结果：到步骤的 60 分钟时限被结束，上传到一半又到了任务的时限。 |
| [51073696228](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51073696228) | a7b4987 | `xcode-27`，iPhone 18 Pro，iOS 27.0，只选 `testCaptureFirstScreen`，没有结果：51 分钟后机器和 GitHub 失去联系，GitHub 给出的原因是 CPU 或内存被耗尽。 |
| [51087724539](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51087724539) | a4561a4 | `xcode-27`，iPhone 18 Pro，iOS 27.3，选了 6 项，5 项通过（主要页面、次要页面、手指按着时的四种语言、竖拍视频的帧、标志和看图）。`testCaptureLanguages` 在德语停下：iOS 27.3 把「关于」里的邮箱地址归类为“链接”，不再是“按钮”，测试按按钮找不到它；页面本身正常。测试改为两种都能找到，之后重跑。媒体库、播放页、各个面板和英语、繁体中文、日语、德语的截图都已看过。 |
| [51082313043](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51082313043) | f0d9ecb | `xcode-27`，iPhone 18 Pro，iOS 27.0，只选 `testTheSearchFieldStandsAboveEveryList`，没有结果：安装 App 时整台机器停住，App 还没有启动（第 28 项）。 |
| [51099990095](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51099990095) | 4df6dde | `xcode-27`，iPhone 18 Pro，**iOS 27.0**：`testTheSearchFieldStandsAboveEveryList` 通过（66 秒）。App 正常启动，切换标签、关闭「关于」和关闭播放器之后，搜索框都在列表上方。监视程序记录到 App 最多占 76 MB。 |
| [51098951068](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51098951068) | c44c87e | `macos-15`，iPhone 16 Pro，**iOS 18.5**：两项无障碍审查和 `testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`，3 项通过。审查在 17 个页面上报告了 149 条，其中网格/列表切换按钮的触摸范围只有 15×15 pt，是真问题，由此查出另外几个同类按钮（第 29 项）；其余为误报或有意为之。 |
| [51102623889](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51102623889) | 9b3fc1c | `xcode-27`，iPad mini，**iOS 27.3**：`testTheSearchFieldStandsAboveEveryList`、`testCaptureMainScreens`、`testCaptureLandscape`、`testCaptureSecondaryScreens` 4 项通过，第一次在这个系统的 iPad 上看了竖屏、横屏和两种小窗口的画面，切换标签后搜索框都在。`testCaptureSmallWindow` 1 处失败：测试里“中等”窗口的宽度 820 pt 比这台 iPad 的屏幕（756 pt）还宽，窗口当然没有变小；测试已改为跳过放不下的尺寸，其余步骤都走完了。 |
| [51105036977](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51105036977) | 9b3fc1c | `macos-latest`，iPhone 17 Pro，iOS 26.4：无障碍审查第一次在 iOS 26 上运行，选了 3 项，2 项通过（`testAccessibilityOfSecondaryScreens`，242 秒；`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`，24 秒）。`testAccessibilityOfMainScreens` 失败，是 App 的问题：审查把字号放大时，「关于」里打开着的许可证自己退回了上一页（第 30 项），f696049 改正。审查列出的 88 条和 iOS 18.5 上是同一类。 |
| [51113544078](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51113544078) | 75fffc9 | 苹果芯片机器一直没有空闲，先用 `macos-26-intel` 确认新代码：Xcode 26 编译通过；PlayitCore 266 项、PlayitTransferCore 21 项在 macOS 上通过。选了 4 项不打开播放器的测试，2 项通过：`testVideoSelectionSurvivesGridToggle`（68 秒，点在网格切换按钮旁边 19 pt 处有反应）、`testWiFiTransferSaysWhatFitsAndTakesAFile`（139 秒，点在复制按钮旁边有反应）。`testLeavingTheAppSaysWhyReceivingStopped` 失败是测试太急：录像里 App 从主屏幕返回的动画还没放完，点开关的那一下没有生效，测试改为先等 App 回到前台。`testAccessibilityOfMainScreens` 在查询界面时超时，这种机器太慢。 |
| [51113935754](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51113935754) | 84c19dc | `macos-26-intel`，iPhone，选了 3 项，1 项通过：`testMatroskaAndAVIRowsShowDurations`（51 秒）。`testCaptureLargeTextPanels` 拍完 AX2 字号下的九个画面（已选列表、移动、USB 说明两张、语言、关于页末尾、许可证、看图页、没有搜索结果），都正常，审查说 USB 说明的文字会被截断是误报；随后停在打开播放器这一步，这种机器上的模拟器不能播放。`testAccessibilityOfSecondaryScreens` 查完 4 页后超时。 |
| [51114991362](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51114991362) | 84c19dc | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，选了 3 项，全部通过：`testCaptureLanguages`（490 秒）、`testAccessibilityOfMainScreens`（230 秒）、`testAccessibilityOfSecondaryScreens`（219 秒）。审查把字号放大时，「关于」里的许可证留在原处，不再退回上一页（第 30 项）。审查在 17 个页面上报告 118 条，和以前是同一类；另外列出小于 44 pt 的控件，App 自己的只有选择栏的「全选」（30 pt 宽，8e814d6 改正）。16 种语言的选择栏都没有断行。截图里「当前列表」的最后一个视频只露出一条，7c0f34c 改正（第 30 项）。 |
| [51117118048](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51117118048) | 84c19dc | `macos-latest`，iPhone 17 Pro，iOS 26.4，完整 UI 测试的前一半（43 项）：42 项通过（1659 秒）。`testRefusedPhotosAccessLeadsToSettings` 失败是测试太急：录像里系统的询问刚出现，点“不允许”的那一下没有生效，询问一直开着；测试改为没关掉就再点一次（2e7b676）。截图里，在 App 里切换到阿拉伯语后搜索框没有放大镜图标，0.3.12 就是这样，3831fbc 改正（第 31 项）。 |
| [51125453350](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51125453350) | 7c0f34c | `macos-15`，iPhone 16 Pro，**iOS 18.5**，选了 13 项，11 项通过。「当前列表」打开时，5 个视频的最后一个和 14 个视频里的都整行可见（第 30 项）。`testAccessibilityOfPanels` 按新加的下限失败：A–B 编辑条的「清除」和「完成」报给旁白的高度是 36 pt，能点的范围其实是 44 pt（同一次运行里点在外缘有反应），按钮样式改成和旁边的 A、B 一样后两者一致。`testPagesInsideSheetsStayOpenWhenTheDeviceTurns` 失败是测试点在了屏幕最底边的主屏幕横条上，改为先滚上来。截图里看出三处问题：打不开的图片，提示的几行字挤在一起；打不开的视频，同样的话说了两遍；锁定触控的提示紧贴「解锁」按钮（第 31 项）。 |
| [51128058351](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51128058351) | 749976d | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，选了 6 项，5 项通过：`testTheCurrentListOpensAtTheCurrentVideo`（65 秒）、`testCaptureSecondaryScreens`（96 秒）、`testDamagedFilesSaySoAndLeadBack`、`testLeavingTheAppSaysWhyReceivingStopped`、`testPagesInsideSheetsStayOpenWhenTheDeviceTurns`。转动屏幕时「关于」和「更多」里打开的页面留在原处；「当前列表」里正在播放的视频整行可见，5 个和 14 个视频都一样。`testAccessibilityOfPanels` 失败的原因和 iOS 18.5 上相同，只有「清除」「完成」报出的高度（2e7b676 改正）。Xcode 27.3 没有给出编译警告。 |
| [51124810674](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51124810674) | 42c1677 | `macos-26-intel`，iPhone，iOS 26，选了 5 项，1 项通过：`testHiddenSelectionRequiresScopeBeforeDeleting`（103 秒）。其余 4 项都不是 App 的问题：`testCaptureLargeTextPanels` 和 `testSelectionModeSelectsFoldersAndSelectAllDeletesThem` 是慢机器查询界面元素超时；`testLeavingTheAppSaysWhyReceivingStopped` 里开关过了十秒才有反应，测试以为没点到又点了一次，把它关掉了（95c331e 改了测试）；`testPagesInsideSheetsStayOpenWhenTheDeviceTurns` 的「关于」部分通过，打开播放器后是已知的 Intel 模拟器渲染崩溃。留下的 9 张 AX2 截图正确。 |
| [51125794808](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51125794808) | 17ba02f | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，选了 8 项，6 项通过：`testALongerVideoGoesOnWhereItWasLeft`、`testTheCurrentListOpensAtTheCurrentVideo`、`testPagesInsideSheetsStayOpenWhenTheDeviceTurns`、`testLeavingTheAppSaysWhyReceivingStopped`、`testCaptureLargeTextPanels`、`testAccessibilityOfSecondaryScreens`。`testAccessibilityOfPanels` 失败的原因同上（2e7b676 改正）。`testAccessibilityOfMainScreens` 失败：审查一改变字号，「关于」里打开的许可证页就自己关掉（见第 35 条）。44 张截图都看过：最大字号（AX5）下「已选」面板里的文件名和位置被截得只剩头尾（511f03d 改正），其余正确。 |
| [51131310744](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51131310744) | 2e7b676 | `macos-15`，iPhone 16 Pro，**iOS 18.5**，5 项全部通过：`testDamagedFilesSaySoAndLeadBack`、`testAccessibilityOfPanels`、`testPagesInsideSheetsStayOpenWhenTheDeviceTurns`、`testRefusedPhotosAccessLeadsToSettings`、`testABEditorSetsAnIntervalWithoutReopeningTheSheet`。截图里打不开的视频和图片用同一种卡片，视频打不开时没有再弹出提示框；锁定触控的提示在「解锁」下面；A–B 的「清除」和「完成」报出的高度是 44 pt。 |
| [51134610395](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51134610395) | fe5d72d | `macos-26-intel`，iPhone，iOS 26：`testWhatAnotherAppOpensIsAnsweredOverAnOpenPage` 在改动之前的代码上也通过。原因是测试本身：`app.open(_:)` 会先重新启动 App，这时没有任何面板开着。测试改为把文件交给正在运行的 App（第 33 条） |
| [51136106627](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51136106627) | 95c331e | `macos-26-intel`，iPhone，iOS 26，改动之前的写法：`testPagesOfTheAboutSheetStayOpenWhenTheTextSizeChanges` 不通过，「语言」和「第三方组件说明」在字号变化时四次都自己关掉（第 35 条） |
| [51136482275](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51136482275) | 8da0ace | `macos-26-intel`，iPhone，iOS 26，路径保存在面板外面：同一项测试通过，四次都没有关掉（第 35 条） |
| [51133132854](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51133132854) | ecbb5d8 | `macos-26-intel`，iPhone，iOS 26，两项都没有结论：`testATakenNameIsSaidOnceAndChangesNothing` 从「…」菜单点「重命名」后，Intel 模拟器停住了（从菜单打开面板时它会这样，测试里早有记录），后面的 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 因此没能重新启动 App。两项都要看苹果芯片上的结果。 |
| [51133955288](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51133955288) | de2d8b6 | `xcode-27`，iPhone 18 Pro，iOS 27.3，4 项中 3 项通过：`testATakenNameIsSaidOnceAndChangesNothing`（第 32 条）、`testDamagedFilesSaySoAndLeadBack` 和 `testAccessibilityOfPanels`。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 不通过：在 App 里切换到阿拉伯语后，方向都对，搜索框的放大镜仍然不见（第 31 条）。删除文件夹的截图里，确认框的箭头指着文件夹里的一个视频（第 34 条） |
| [51146731235](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51146731235) | 219dfbc | `macos-15`，iPhone 15 Pro，iOS 17.5，6 项中 4 项通过：`testAccessibilityOfPanels`、`testDamagedFilesSaySoAndLeadBack`、`testPagesInsideSheetsStayOpenWhenTheDeviceTurns` 和 `testTheCurrentListOpensAtTheCurrentVideo`。`testATakenNameIsSaidOnceAndChangesNothing` 不通过：提示弹出约半秒就自己消失（第 32 条）。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 不通过：选中阿拉伯语后每一行变高，刚选的那一行滑出了屏幕；现在列表会把它带回来 |
| [51146045833](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51146045833) | 219dfbc | `xcode-27`，iPhone 18 Pro，iOS 27.3，临时加入的两项实验，写出搜索框内部的状态和每个页面的标识：切换到阿拉伯语后，系统把放大镜挂在搜索框末尾一侧，又不显示，七种做法都没有用（第 31 条）；改变字号时，打开着的面板没有重做（第 35 条）。实验代码随后删去 |
| [51146014852](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51146014852) | 219dfbc | `macos-26-intel`，iPhone，iOS 26，同样两项实验：放大镜的情况和 iOS 27.3 一样；每改变一次字号，「关于」、看图和「移动到文件夹」整个面板都重做一遍（第 35 条） |
| [51136220099](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51136220099) | 95c331e | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，后半套 15 项，13 项通过，2 项因设备不适用跳过（iPhone Duo 和 iPad 小窗口）。291 张截图里的 17 种语言、AX2 和 AX5 字号、320 点宽的窄页面和拖动中的画面都没有发现新的问题 |
| [51141526427](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51141526427) | da037a1 | `macos-26-intel`，iPhone 17 Pro，iOS 26，只选 `testWhatAnotherAppOpensIsAnsweredOverAnOpenPage`，这一版不让 Prism 自己关掉任何页面，用来确认测试真的会失败。第一次机器没有响应，重跑通过（257 秒）：打开着「关于」时，“无法打开文件”照样出现，「关于」由系统收起。所以原先的说法在 iOS 26 上不成立（第 33 条）。 |
| [51152750941](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51152750941) | 0a673e9 | `macos-26-intel`，iPhone 17 Pro，iOS 26，选了 3 项。`testTheViewerKeepsItsPictureWhenTheTextSizeChanges` 通过（141 秒）：字号变化后看图页停在原来那一张。`testAMessageOfTheLibraryWaitsForWhatIsOpen` 走完「关于」和图片，两处都被提示框关掉（第 32 条），最后一步要打开播放器，在英特尔机器上必然崩溃。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 从阿拉伯语换到英语后停住：点「返回」用了 5 秒，页面没有动，也看不到按下的反应；同一项测试在 iOS 27.3 上通过，在苹果芯片的 iOS 26.4 上再查。 |
| [51152122547](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51152122547) | 9bf95db | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，选了 9 项，8 项通过：切换到阿拉伯语再切回后，搜索框的放大镜一直在正确的一侧，搜索时也在（`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`，第 31 条）；五项涉及删除和重名的测试都看到新的提示框（第 34 条）；从其他 App 打开文件的两项通过。`testAMessageOfTheLibraryWaitsForWhatIsOpen` 在视频上失败，录像里是真问题：后台导入失败的提示框把正在播放的视频关掉，自己不到一秒也消失（第 32 条）。 |
| [51156560994](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51156560994) | d2ce505 | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，三项全部通过。两项是临时的对照实验，让 Prism 不关任何页面：开着「关于」、图片、改名的输入框、菜单、视频和「更多」时收到一个视频，或开着其中四种时收到一个 .txt 文件，十种情况都照样出现，原来的页面由系统收起（第 33 条）。`testTheViewerKeepsItsPictureWhenTheTextSizeChanges` 通过（51 秒）。 |
| [51155335434](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51155335434) | a1b83d9 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，整套测试的前半部分，47 项**全部通过**，用时 35 分钟。其中 `testATakenNameIsSaidOnceAndChangesNothing`（214 秒）、从其他 App 打开文件的两项、另外四项涉及删除的测试、`testPagesOfTheAboutSheetStayOpenWhenTheTextSizeChanges`（80 秒）和 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`（136 秒，在英特尔机器上停住的那一项）都是第一次在这个系统上用最新的写法通过。46 张截图都看过：删除的提示框写明名称或数量，阿拉伯语下搜索框的放大镜在右侧。 |
| [51162657046](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51162657046) | fa0a5dc | `macos-15`，iPhone 15 Pro，iOS 17.5，没有结果：Xcode 26.3 在限定时间内推断不出 `MessageAlert.swift` 里一段连写的类型，编译停下；Xcode 26.6 能编译同一份代码。改成普通的循环后重跑。 |
| [51165490873](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51165490873) | d02977e | `xcode-27`，iPad mini，iOS 27.0，选了 5 项，没有结果：第七次才等到机器，安装 App 时整台机器停住（第 28 条），34 分钟后取消。iPad 的 iOS 27.0 因此仍然没有测过，iOS 27.3 的 iPad 通过（51102623889）。 |
| [51169443702](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51169443702) | 0415b52 | `macos-26-intel`，iPhone 17 Pro，iOS 26，第一次用上全 App 共用的提示框，选了 2 项。`testWhatAnotherAppOpensIsAnsweredOverAnOpenPage` 通过（153 秒），“无法打开文件”的按钮写着「好」，和其他提示框一样是强调色。`testAMessageOfTheLibraryWaitsForWhatIsOpen` 没有开始：打开 App 时机器没有响应。前一次（51162964231）测试框架没有启动，也没有结果。 |
| [51169977673](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51169977673) | 0415b52 | `macos-15`，iPhone 16 Pro，**iOS 18.5**，11 项中 10 项通过，也包括 `testAMessageOfTheLibraryWaitsForWhatIsOpen` 的视频那一段、改变字号的两项和四项删除。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 不通过：切换到阿拉伯语后，放大镜仍在搜索框左端，第 31 条的做法在 iOS 18.5 上没有起作用。 |
| [51170760488](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51170760488) | 0415b52 | `macos-15-intel`，iPhone 16 Pro，**iOS 18.5**，提示框、删除和改变字号的 8 项里 7 项通过。`testAMessageOfTheLibraryWaitsForWhatIsOpen` 的关于页和图片两段通过，第三段要播放视频，这类机器的模拟器一打开播放器就退出，只能由苹果芯片的机器来测（51169977673 通过）。 |
| [51170792006](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51170792006) | 0415b52 | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，和 iOS 18.5 那次同样的 8 项，4 项通过。`testAMessageOfTheLibraryWaitsForWhatIsOpen` 的「关于」和图片两段通过，视频那一段这类机器测不了。三项建不出文件夹，截图里所有提示框都是浅色的（第 36 条）。 |
| [51176032442](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51176032442) | 0415b52 | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，全 App 共用的提示框，4 项**全部通过**：`testAMessageOfTheLibraryWaitsForWhatIsOpen`（90 秒）打开着「关于」、从搜索结果打开图片和视频时，都没有被关掉，关闭之后才提示，提示一直留到点「好」；`testATakenNameIsSaidOnceAndChangesNothing`（136 秒）、`testWhatAnotherAppOpensIsAnsweredOverAnOpenPage` 和 `testAFilmFromAnotherAppPlaysOverAnOpenPictureAndCanBeKept`。 |
| [51177025104](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51177025104) | 0415b52 | `macos-15`，iPhone 15 Pro，**iOS 17.5**，同样的 11 项，6 项通过：`testAMessageOfTheLibraryWaitsForWhatIsOpen`（67 秒）第一次在这个系统上走完「关于」、图片和视频三段；从其他 App 打开文件的两项、改变字号的两项和 `testHiddenSelectionRequiresScopeBeforeDeleting` 也通过。四项停在新建文件夹（第 36 条），`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 看到放大镜仍在左端（第 31 条）。 |
| [51179172972](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51179172972) | feddb0f | `macos-15-intel`，iPhone 15 Pro，iOS 17.5，临时加入的实验，每隔一会儿写出搜索框内部的状态：页面出现时放大镜还在开头一侧，约 0.8 秒后系统才把它挪到末尾一侧，所以放回的那一步来得太早（第 31 条）。iOS 18.5 上同样的实验（51179124204）因为机器太慢没有结果。实验代码随后删去。 |
| [51181620254](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51181620254) | ed0b130 | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，不打开播放器的 17 项，16 项通过。第 36 条的两处修正都确认了：文件夹第一次就建得出来，不填名称时说明原因；提示框、确认框和键盘都是深色（亮度中位数 0.02～0.17，修正前 0.78）。`testATakenNameIsSaidOnceAndChangesNothing`（249 秒）和涉及删除的各项第一次在这个系统上走完。`testUSBTransferInstructionsAreReachable` 不通过：iOS 26 以前系统把分组标题变成全大写，“Mac”显示成了“MAC”（第 36 条）。 |
| [51185495543](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51185495543) | 1ba8e6b | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 第一次在这个系统上走完（212 秒）：切换到阿拉伯语后，放大镜在搜索框右端，搜索时和取消搜索后也是（第 31 条）；语言列表里刚选的那一行留在屏幕上。 |
| [51185544243](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51185544243) | 1ba8e6b | `macos-15`，iPhone 16 Pro，**iOS 18.5**，两项都通过：`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`（99 秒），放大镜在正确的一侧；`testEmptyFolderDeletionCanBeCancelledAndConfirmed`（120 秒），没填名称时「创建」点了没有反应，填了之后能建。 |
| [51181652703](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51181652703) | ed0b130 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，整套测试的第三部分加三项涉及提示框的测试，13 项**全部通过**，用时 26 分钟。`testAMessageOfTheLibraryWaitsForWhatIsOpen`（80 秒）第一次在这个系统上走完「关于」、图片和视频三段。`testAccessibilityOfMainScreens`（408 秒）上次因为许可证自己关掉而中断（51105036977），这次走完了；三项无障碍审查列出的都是已经逐条核对过的几类（第 29 条）。56 张截图都看过，没有发现新的问题。 |
| [51185595426](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51185595426) | 1ba8e6b | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，第一次在这个系统上拍全部 17 种语言，5 项中 3 项通过：`testCaptureLanguages`（436 秒）、`testCaptureFirstScreen` 和 `testPrismMarkFollowsTilt`。`testAccessibilityOfMainScreens` 和 `testAccessibilityOfSecondaryScreens` 在打开播放器时中断（这类机器的模拟器一打开播放器就退出），之前的 13 个页面都通过。96 张截图都看过，除了全大写的分组标题（第 36 条，随后改掉），没有发现别的问题。 |
| [51186994864](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51186994864) | 1ba8e6b | `macos-15`，iPhone 15 Pro，**iOS 17.5**，播放器的 28 项测试加首页搜索框一项，29 项**全部通过**，用时 13 分钟：逐帧、拖动、长按倍速、捏合放大、横竖屏、A–B 区间、当前列表、续播、看清、保存原帧和着色器缓存。以前这个系统上只跑过其中几项。 |
| [51192551965](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51192551965) | 7104fcc | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，2 项中 1 项通过。`testUSBTransferInstructionsAreReachable` 通过：分组标题按原样写成 “Mac”“Windows”（第 36 条）。`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 新加的一步没有通过，是测试写得不对：iOS 27 以前，刚打开的文件夹页要下拉列表才出现搜索框，测试没有下拉就去找放大镜。之前的步骤都通过；测试改为先等 4 秒再下拉（3ae699b）。 |
| [51194366003](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51194366003) | 9dc7a08 | `macos-15`，iPhone 15 Pro，**iOS 17.5**，9 项截图测试**全部通过**，用时 25 分钟：主要页面、次级页面、横屏、三档大字号、320 点宽的页面、播放页和次级页面的多种语言，以及手指按住时才出现的提示。226 张截图都看过，分组标题已按原样显示。最大字号下发现两处：「已选」面板里「文件大小」折成两行、文件名断成 “sampl / e- / rot…ov”；「移动到文件夹」里第二行字绕到图标下面。随后改掉。 |
| [51195163410](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51195163410) | b989f5f | `macos-15-intel`，iPhone 16 Pro，**iOS 18.5**，不打开播放器的 19 项**全部通过**，用时 20 分钟：新建、删除和搜索文件夹，重名提示，多选，提示框，传文件，首页空状态的多种语言和两档大字号。以前这个系统上只跑过其中一部分。35 张截图都看过。 |
| [51198123787](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51198123787) | 3ae699b | `macos-15-intel`，iPhone 16 Pro，**iOS 18.5**，只跑加长后的 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`，没有走完。新加的一步得到了结论：在 App 里换成阿拉伯语后打开文件夹，等 4 秒再下拉，搜索框的放大镜在正确的一头。之后测试没有认出删除文件夹的提示框：系统在阿拉伯语里给文件夹名前后加了方向隔离符，测试按字面比对。随后改了测试，App 没有问题。 |
| [51195118621](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51195118621) | b989f5f | `macos-15`，iPhone 16 Pro，**iOS 18.5**，播放器的 28 项测试加首页搜索框一项，29 项**全部通过**，用时 17 分钟，内容和 51186994864 相同。15 张截图都看过。 |
| [51198053526](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51198053526) | 3ae699b | `macos-15-intel`，iPhone 15 Pro，**iOS 17.5**，和 51198123787 同一项测试，结论也相同：在 App 里换成阿拉伯语后打开文件夹，等 4 秒再下拉，放大镜在正确的一头；之后停在测试没有认出的提示框（370159c 已改测试）。 |
| [51202520903](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51202520903) | 370159c | `macos-15-intel`，iPhone 16 Pro，**iOS 18.5**，加长后的 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` **通过**，用时 3 分钟。10 张截图都看过；从阿拉伯语换回英语后，文件大小的单位仍是阿拉伯语，随后改正（d8a0814）。 |
| [51201963616](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51201963616) | fb2479b | `macos-15`，iPhone 15 Pro，**iOS 17.5**，改过的两个面板：`testCaptureLargeTextPanels`、`testCaptureSecondaryScreens`、`testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent` 3 项**全部通过**。28 张截图都看过，和 51194366003 对比：最大字号下「文件大小」和“本地媒体库”各在一行里，“sample-rotated.mov”只在连字符和扩展名处换行。 |
| [51202023395](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51202023395) | fb2479b | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，改过的两个面板：51201963616 的 3 项加 `testCaptureSecondaryLanguages`，4 项**全部通过**。68 张截图都看过：最大字号下和 iOS 17.5 一样完整；默认字号下，简体中文、德语、法语、俄语、泰语和阿拉伯语的「已选」「移动到文件夹」没有变化。 |
| [51198095298](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51198095298) | 3ae699b | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的前一半（47 项），46 项通过，用时 38 分钟。唯一失败的是 `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`，和 51198123787 一样停在测试没有认出的阿拉伯语提示框，前面的步骤都通过，放大镜在正确的一头。45 张截图都看过。 |
| [51206603760](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51206603760) | d8a0814 | `macos-15-intel`，iPhone 16 Pro，**iOS 18.5**，`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` **通过**，用时 6 分钟，这次也核对文件大小的单位：中文换成阿拉伯语后不再是“KB”，阿拉伯语换成英语后是“KB”。10 张截图都看过，传文件页的可用空间也跟着换。 |
| [51198174345](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51198174345) | 3ae699b | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，完整 UI 测试的后一半（15 项）：13 项通过，2 项因机型跳过（`testCaptureFoldingPhone`、`testCaptureSmallWindow`），用时 47 分钟。292 张截图和 51136220099（95c331e）逐张比对：289 张同名的截图里 260 张几乎逐像素相同，其余的差别来自滚动位置、局域网地址、倒计时和手势停在哪一帧。 |
| [51204418279](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51204418279) | bb04739 | `macos-15`，iPhone 15 Pro，**iOS 17.5**，还没有在这个系统上跑过的 6 项加语言测试，7 项**全部通过**，用时 10 分钟：三项无障碍审查、`testDamagedFilesSaySoAndLeadBack`、`testPagesInsideSheetsStayOpenWhenTheDeviceTurns`、`testTheCurrentListOpensAtTheCurrentVideo`、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`。37 张截图都看过。审查在 23 个页面上列出 289 条，类型和 iOS 27.3 那次（51114991362）相同：系统控件的外框、文件名和网址“不可读”、半透明底色上的对比度，没有新的真问题。这个系统上能跑的 UI 测试到这里都通过过一次。 |
| [51206662143](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51206662143) | d8a0814 | `macos-26-intel`，**iOS 26**，`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 没有走到换语言：从「＋」菜单点「新建文件夹」后，模拟器两分多钟没有响应。Intel 机器上的 iOS 26 模拟器从菜单弹出内容都会这样（测试代码里已有说明），iOS 17.5、18.5 和 Apple 芯片的机器上不会。 |
| [51209779370](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51209779370) | e1d46d2 | `xcode-27`，iPhone 18 Pro，**iOS 27.3**，最新的 App 代码，4 项**全部通过**：`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`（含单位的核对）、`testCaptureLargeTextPanels`、`testCaptureSecondaryScreens`、`testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent`。38 张截图都看过。Xcode 27.3 编译 App 的代码没有警告。 |
| [51213221338](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51213221338) | 6b6db22 | `macos-latest`，iPhone 17 Pro，**iOS 26.4**，`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` **通过**，用时 5 分钟，也核对单位。10 张截图都看过。到这里，前一半里没走完的那一项（51198095298）也通过了。 |
| [51215378633](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51215378633) | 754271f | **本版的安装包。** 推送 `main` 后自动触发的构建（[51212582392](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51212582392)）等了 16 分钟没有分到 macOS 机器，被取消，与代码无关。改用 `macos-26-intel` 手动构建：Xcode 26.6（17F113）Release 构建成功，生成 `Prism-0.3.13-27-unsigned.ipa`（16 MB，在运行页面 Artifacts 的 Prism-unsigned-ipa 里，未签名）。构建后检查：17 种语言的 400 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 230 个中文键都在目录中，App 包内 6800 条编译后的字符串与目录一致；包里的 Info.plist 是 0.3.13（27）、最低 iOS 17.0、深色外观，隐私清单也在。同次推送的 [51212582255](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51212582255) 中本地化检查和两个核心包的测试通过，隐私政策和技术支持网页已更新。 |
| [51213163650](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/51213163650) | 6b6db22 | `macos-15`，iPhone 16 Pro，**iOS 18.5**，最新的 App 代码，9 项截图测试**全部通过**：主要页面、次要页面、横屏、窄屏（320 点）、三档大字号的页面和面板、播放页和次要页面的多种语言、手指按住时的画面。228 张截图都看过：大字号下没有截断，窄屏和横屏排得下，阿拉伯语从右往左。前两次（51202450423、51207736307）没有分到机器。 |

另有十多次运行在 15 分钟内没有等到空闲的苹果芯片机器，被 GitHub 取消，没有逐一列出。

72 项 UI 测试在各系统上通过的情况（每一项都是在表里某个提交上通过的，不都是最后一个提交）：iPhone，iOS 26.4、18.5 和 17.5 上各 70 项，iOS 27.3 上 27 项；iPad 上 iPadOS 26.4 有 17 项、18.5 有 8 项、27.3 有 4 项。iPhone 上缺的两项要用别的设备：`testCaptureSmallWindow` 在 iPad 上通过，`testCaptureFoldingPhone` 在 iPhone Duo 上通过。

UI 测试能确认改过的流程仍然走得通，模拟器截图能确认 17 种语言和几档字号，以及 iPhone、iPhone SE、iPhone Duo 和 iPad 上的排版，系统是 iOS 17.5、18.5、26.4、27.0、27.2 和 27.3。Wi-Fi 接收端由测试程序在模拟器里连接过。真机的手感和字体渲染、真实 Wi-Fi 下的上传、快满的手机、从移动硬盘和 iCloud 导入、AX1、AX3、AX4 三档字号，以及 iPad 实机，都要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 0.3.12（Build 26）历史验证记录

基于 0.3.11（Build 25）。改了界面布局和文档：列表行的图标列和取值随字号排版；传文件页的两个按钮放不下时上下排列，在 iPad 和横握的 iPhone 上限宽居中；技术支持页和说明文档里的菜单名称和 App 对齐。另外消除了 0.3.8 起一直有的 Swift 警告。播放、文件处理和传输没有改。下表是 Linux 和 GitHub Actions 上的实际结果。新的样子只在模拟器截图上核对过，没有在 iPhone 或 iPad 真机上看过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **怎么找的**　0.3.11 只截了默认字号、竖屏的 iPhone。新增两项截图测试：`testCaptureLargeText` 用启动参数 `-UIPreferredContentSizeCategoryName` 在 XXXL（不含辅助功能字号的最大一档）和 AX2（`UICTContentSizeCategoryAccessibilityL`）下截媒体库、所有图片、传文件、关于、播放器和「更多」；`testCaptureLandscape` 横屏截媒体库、播放器、「更多」、所有图片和传文件。`ios.yml` 新增 `device` 输入，填 `iPad` 时在 iPad 模拟器上运行（优先 13 英寸，这次是 iPad Pro 13-inch (M5)，iOS 26.4.1）。7576edd 上的两次运行（iPhone [50695934445](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50695934445)，iPad [50695936331](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50695936331)）看出四处问题：大字号下行首图标碰到标题；「关于」里「版本」「反馈邮箱」这类行的值换行时排在图标下面；传文件页的「从文件导入」折成两行；iPad 上传文件页的卡片横跨整个屏幕。（这两次运行的截图把 AX2 误标为 ax3，7bdc20c 改正。）
2. **图标列随字号变宽**　新增 `Playit/Design/ListRowLabel.swift`，内含 `ListRowLabel`、`ListValueRow`、`ListRowIcon`。图标列宽用 `@ScaledMetric(relativeTo: .body)`，默认 28 pt，随正文字号缩放；标题上的 `alignmentGuide(.listRowSeparatorLeading)` 让分隔线仍从标题开始。「更多」面板、「关于」和「当前列表」改用这些行；多选时「已选」列表的图标改用 `ListRowIcon`，勾改用 `.title3`，也随字号缩放。
3. **值的位置，以及一次没有进安装包的回退**　`LabeledContent` 放不下时把值排到标签下一行；以前图标在标签里，值就排在了图标下面。3b21153 改为用 `ViewThatFits` 选择“标题和值在同一行”或“值在标题下”。之后两台模拟器上，XXXL 下点「更多」都打不开面板：iPhone（[50698311064](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50698311064)）点了以后播放器没有变化，面板没有出现，找不到 `player.settingsDone`；iPad（[50698312993](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50698312993)）上 App 不再响应，截图请求约 80 秒后超时。同一提交上，默认字号下的「更多」和 XXXL 下的「关于」都正常。本机没有 Xcode 和模拟器，原因没有查到；Apple 开发者论坛上有 `ViewThatFits` 运行时崩溃（已在 Xcode 16.3 修复）和 iOS 26 上开着辅助功能时界面卡死的报告，但都不是这种组合。cfcc3cc 不再用 `ViewThatFits`，改为把图标放到 `LabeledContent` 外面，由它决定是否换行，换行的值就排在标题下面。之后 iPhone 和 iPad 在 XXXL 和 AX2 下「更多」都能打开（[50701250649](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50701250649)、[50701253374](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50701253374)）。这个问题只在开发分支上出现过，没有进过任何安装包。
4. **邮箱换行**　AX2 下邮箱地址折成 “s7anleyzn@gmail.co” 和 “m” 两行。显示的文字在 “@” 后加一个零宽空格（U+200B），需要换行时从这里断开；复制和 mailto 链接仍用原地址。
5. **传文件页的按钮**　两个按钮放进 `ViewThatFits`（这里在 `ScrollView` 里，不在列表里）：并排放得下就并排，否则上下排列。第一版在 AX2 下仍然并排，「从文件导入」折行（[50701250649](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50701250649)）：`ViewThatFits` 比较的是两个按钮的理想宽度之和，刚好放得下，并排后每个按钮却只分到一半宽度。7bdc20c 让并排时的标题保持一行（`fixedSize(horizontal: true)`），这样放不下时就改为上下排列；[50703776276](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50703776276) 中 AX2 下两个标题都在一行内。页面内容加了 `frame(maxWidth: 680)` 并居中，iPad 和横握的 iPhone 上不再拉满整个屏幕。
6. **横屏截图**　在 iOS 26 模拟器上，`app.screenshot()` 截横屏得到横向尺寸的图，但画面转了 90° 并被裁掉一部分；`XCUIScreen.main.screenshot()` 得到完整画面，图片是竖向尺寸，画面转了 90°，看的时候转回来即可。横屏测试改用后者。iPhone 横握时列表只显示两行，测试里四次上滑都没有让第 5 行出现（[50698311064](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50698311064)），改为从最上面一行打开播放器。
7. **文档**　技术支持页中英文两部分的菜单路径（版本号在「设置」→「关于与开源许可」，「＋」→「从文件导入」，「Wi-Fi 传输」开关，「更多」→「导入字幕文件」），LGPL 清单里关于页的位置，README、操作手势说明、开始使用和隐私政策里的“保存当前帧”改为 App 里的“保存原帧”，README 里删除当前文件夹的入口（在「…」菜单，不在「＋」菜单）。隐私政策的内容和生效日期不变。网页由 GitHub Pages 从 `main` 发布。
8. **Swift 警告**　`LanguageOverrideBundle` 补写继承自 `Bundle` 的 `@unchecked Sendable`，消除 0.3.8 起每次构建都有的警告。这个类没有自己的状态，语言由 `Localizer` 加锁保存，运行时行为不变。
9. **测试**　新增 `testCaptureLargeText`、`testCaptureLandscape`，UI 测试共 44 项。大字号测试里某一档的面板打不开时，只记这一档失败，并继续截下一档。没有新增或删除界面字符串。
10. **留给你决定**　工程是通用 App（`TARGETED_DEVICE_FAMILY = "1,2"`），iPad 上排版正常，但 30 条界面文字写着“手机”或“iPhone”（例如“电脑和手机连同一个 Wi-Fi”、传文件网页上的提示），在 iPad 上不准确。可以把这些改为通用说法（17 种语言都要改），也可以改为只支持 iPhone。Bundle ID `com.playit.app` 可能已被占用，上架前需要换成你自己的（见 [docs/APP-STORE.md](docs/APP-STORE.md)）。这两项都没有改。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 未改动；GitHub Actions 的 Linux 任务（ubuntu-latest）中通过 |
| PlayitTransferCore | 未改动；GitHub Actions 的 Linux 任务中通过 |
| Swift 语法 | tree-sitter 语法检查 82 个 Swift 文件，0 个错误。本机没有 Swift 工具链，编译由 GitHub Actions 完成 |
| 本地化 | 没有新增或删除界面字符串；17 种语言的 394 个界面键和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致（新文件 `ListRowLabel.swift` 已加入）。`validate-project.py` 通过，App 和 UI 测试的版本都是 0.3.12（26） |
| iOS 构建与测试 | Xcode 26.6 在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上编译通过；e45713b 起没有 Swift 警告。iPhone 17 Pro 模拟器（iOS 26.4.1）上 44 项 UI 测试的完整运行 43 项通过，未通过的一项在同一提交上单独重跑通过；iPad Pro 13-inch (M5) 模拟器上跑了 4 项截图测试，全部通过。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [50695934445](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50695934445) | 7576edd | iPhone：`testCaptureLargeText` 通过（121 秒）。`testCaptureLandscape` 失败：横屏切换分页后回到媒体库，第 5 行不存在。截图看出上面第 1 项列出的问题，以及横屏的 `app.screenshot()` 画面被转向和裁切。 |
| [50695936331](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50695936331) | 7576edd | iPad Pro 13-inch (M5)：`testCaptureMainScreens`、`testCaptureSecondaryScreens`、`testCaptureLargeText`、`testCaptureLandscape` 通过（83、132、214、76 秒）。iPad 上的分页在顶部，「关于」「更多」是居中的卡片式面板；传文件页的卡片横跨整个屏幕。 |
| [50698311064](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50698311064) | 3b21153 | iPhone，选了 6 项：`testCaptureMainScreens`、`testCaptureSecondaryScreens`、`testCurrentListSwitchesVideosAndKeepsSearch`、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 通过。`testCaptureLargeText` 失败：XXXL 下点「更多」后面板没有出现（第 3 项）。`testCaptureLandscape` 失败：四次上滑后第 5 行仍不存在（第 6 项）。 |
| [50698312993](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50698312993) | 3b21153 | iPad，选了 4 项：`testCaptureMainScreens`、`testCaptureSecondaryScreens`、`testCaptureLandscape` 通过。`testCaptureLargeText` 失败：XXXL 下点「更多」后 App 不再响应，截图请求约 80 秒后超时（第 3 项）。 |
| [50701250649](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50701250649) | cfcc3cc | iPhone，选了 6 项，全部通过：`testCaptureLandscape`（73 秒）、`testCaptureLargeText`（114 秒）、`testCaptureMainScreens`（59 秒）、`testCaptureSecondaryScreens`（112 秒）、`testCurrentListSwitchesVideosAndKeepsSearch`（36 秒）、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`（68 秒）。XXXL 和 AX2 下「更多」都能打开；值换行时排在标题下面；图标不碰标题；横屏截图完整。仍有两处：AX2 下传文件页的「从文件导入」折行，邮箱地址把最后一个字母折到下一行。 |
| [50701253374](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50701253374) | cfcc3cc | iPad，选了 4 项，全部通过：`testCaptureLandscape`（84 秒）、`testCaptureLargeText`（117 秒）、`testCaptureMainScreens`（62 秒）、`testCaptureSecondaryScreens`（126 秒）。传文件页内容居中、限宽；XXXL 和 AX2 下「更多」能打开。 |
| [50703776276](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50703776276) | 7bdc20c | iPhone，选了 3 项，全部通过：`testCaptureLargeText`（169 秒）、`testCaptureMainScreens`、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`。AX2 下传文件页两个按钮的标题都在一行内；邮箱在 “@” 后换行。 |
| [50705675720](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50705675720) | 07f91bf（0.3.12） | 完整 UI 测试：44 项中 43 项通过（1949 秒）。iOS 任务在 macos-latest（macos-26-arm64）上用 Xcode 26.6 编译，在 iPhone 17 Pro 模拟器（iOS 26.4.1）上运行；Swift 警告只有 `LanguageOverrideBundle`。未通过的是 `testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`：点「保存原帧」面板的「完成」后，XCUITest 等 App 空闲用了 19 秒，随后 5 秒内没有读到播放键显示“播放”；当时的界面信息里找不到播放键，面板很可能还没关上。这一流程本版没有改动，0.3.10 的记录里这项测试也曾因模拟器慢而失败。同次运行中本地化检查、PlayitCore、PlayitTransferCore 通过。语言截图中阿拉伯语的行正确镜像，德语和日语的邮箱排在标题下面。 |
| [50710379747](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50710379747) | 07f91bf | 同一提交上单独重跑三项打开面板再回到暂停画面的测试，全部通过：`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`（75 秒）、`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo`（40 秒）、`testPausedQuickCaptureOpensFrameSheet`（27 秒）。所以 44 项 UI 测试在 0.3.12 的代码上都通过过。 |
| [50710493268](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50710493268) | e45713b | 补写 `@unchecked Sendable` 之后：编译没有 Swift 警告。`testCaptureLanguages`（285 秒）、`testCaptureMainScreens`（57 秒）、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`（76 秒）通过，界面语言仍能切换、跟随系统；本地化检查、PlayitCore、PlayitTransferCore 通过。e45713b 相对 07f91bf 只改了这一行声明。 |
| [50712709818](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50712709818) | abc166b | 推送 `main` 后自动触发，在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上用 Xcode 26.6（17F113）Release 构建成功，没有编译警告，生成 `Prism-0.3.12-26-unsigned.ipa`（16 MB）。构建后检查：17 种语言的 394 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 242 个中文键都在目录中，App 包内 6698 条编译后的字符串与目录一致。这是本版的安装包（该运行页面 Artifacts 中的 Prism-unsigned-ipa，未签名）。同次推送的 [50712709838](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50712709838) 中本地化检查、PlayitCore、PlayitTransferCore 通过；GitHub Pages 随之更新，线上技术支持页和隐私政策已是新的菜单名称 |

模拟器截图能确认大字号、横屏和 iPad 下的排版，UI 测试能确认改过的行和面板仍能打开和点按。真机上的字体渲染、更大的辅助功能字号（AX3～AX5）、iPad 实机和手指操作，要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 0.3.11（Build 25）历史验证记录

基于 0.3.10（Build 24）。只改了界面：行对齐、面板配色、图片网格、强调色的用法和换行文字的行距，播放、文件处理和传输都没有改。下表是 Linux 和 GitHub Actions 上的实际结果。新的样子只在模拟器截图上核对过，没有在 iPhone 上看过，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **怎么找的**　先在 iPhone 17 Pro 模拟器（iOS 26）上截取媒体库、传文件、关于、播放器和「更多」面板，以及 10 种语言的三个主页面（运行 [50647381740](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50647381740)，38 张），逐张按 [Design/color-system.md](Design/color-system.md) 的规则看颜色、对齐和间距。以前没有截图的页面（多选栏、已选列表、移动到文件夹、USB 说明、「操作手势」、「当前列表」、看图、搜索没有结果）由新增的 `testCaptureSecondaryScreens` 截取，其余页面读代码核对。每改一轮都重新截图对照。
2. **行对齐**　「更多」面板的标题参差不齐：`Label` 把标题放在各自的图标后面，SF Symbols 宽窄不一。第一轮把图标固定为 28 pt 宽，截图显示选择器的行（「播完后」「长按倍速」）和按钮的行（「A–B 区间循环」「保存原帧」）的标题仍差约 4 pt（3 倍图上 11 px）：`Label` 在 `Picker` 的标签里和在 `Button` 里间距不同。现在改为明确的 `HStack(spacing: 12)`，28 pt 的图标列加标题，两种行用同一套尺寸；「关于」和「当前列表」用同样的行。标题上的 `alignmentGuide(.listRowSeparatorLeading)` 让分隔线从标题开始，原来「关于」里打开网页的两行（`Link`）分隔线从图标处开始，和其他行不同。
3. **关于页**　以前只有「语言」有图标。现在每行都有灰色图标；「技术支持」和「隐私政策」会在 Safari 打开，行尾加 `arrow.up.right`（从右到左的语言里翻转，对读屏隐藏）。
4. **面板配色**　USB 说明、已选列表和移动到文件夹以前是系统分组列表的灰色，和 Prism 其他面板的 Background 底、Surface 行不同。三个面板改为隐藏列表背景，用 `Theme.bg` 和 `surfaceRow()`，导航栏同为 Background。已选列表每行写名称和所在文件夹（根目录写“本地媒体库”），轻点取消选择，读屏读作已选；移动到文件夹的文件夹名改为白色、图标为灰色；USB 说明的 Mac 和 Windows 小标题前加电脑图标。「语言」页自己设导航栏背景，从「关于」进入和从菜单打开时一样。
5. **图片网格**　格子改为方形、贴边、间隔 2 pt。`MediaThumbnail` 新增 `cornerRadius`（默认 10）：图片网格传 0，这时也不画细边线；「当前列表」64×40 的缩略图用 6，和媒体库的比例相当。
6. **强调色的用法**　规则是强调色只给主要操作、选中、进度、开关和「＋」。截图和代码里有四处不符：媒体库的设置齿轮、看图的关闭和分享、「当前列表」的「上一个视频」「下一个视频」都继承了 tint，画成强调色；多选栏的删除图标是 `role: .destructive` 带出的系统红，不是 Danger（#EF9D93）。前三处改为 TextPrimary；删除图标用 Danger，没选中文件时降到 35% 不透明度。
7. **行距**　用 fonttools 读 App 里的 D-DIN.otf 和 D-DIN-Bold.otf：每 1000 单位 ascender 831、descender 169、line gap 86，行与行相距 1.086 em。系统文字样式的行距约 1.3 em（[Apple HIG 的 Dynamic Type 字号表](https://developer.apple.com/design/human-interface-guidelines/typography#Specifications)，默认大小：Body 17/22 pt，Subhead 15/20 pt，Footnote 13/18 pt，Caption 1 12/16 pt）。中文和日文由系统回退字体按 D-DIN 的行距排，换行的两行几乎贴住，英文段落也显得挤。`appTextStyle()` 把正文字体和 3 pt 的 `lineSpacing` 一起设在每个页面和面板的根部（全屏覆盖不继承这些环境值），12～17 pt 的文字因此约为 1.3 em。用系统字体的 5 种语言（阿拉伯语、印地语、泰语、土耳其语、越南语）不加。`lineSpacing` 只影响换行的文字；媒体库的列表行设回 0，保持 0.3.10 量好的 64 pt 行高。
8. **其他**　「操作手势」的卡片和打开文件时的提示框改用 `surfaceCard`（顶部微光和细边线）；保存原帧的预览加 0.5 pt 细边线；多选、导入和删除时的底部栏用 Surface 底，顶部加 0.5 pt 细边线。搜索没有结果时的放大镜原来是 34 pt 粗体、Muted，空文件夹页的图标是 40 pt 常规、Subtle，现在都用后者；两行文字居中，较长的名称最多三行。
9. **测试**　新增 UI 测试 `testCaptureSecondaryScreens`，保留 08～15 号截图：多选栏、已选列表、移动到文件夹、USB 说明、「操作手势」、「当前列表」、看图和搜索没有结果。UI 测试只用标识符和导航栏标题找这些行，改行的结构不影响原有测试。没有新增或删除界面字符串。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 未改动；GitHub Actions 的 Linux 任务（ubuntu-latest）中通过 |
| PlayitTransferCore | 未改动；GitHub Actions 的 Linux 任务中通过 |
| Swift 语法 | tree-sitter 语法检查 81 个 Swift 文件，0 个错误。本机没有 Swift 工具链，编译由 GitHub Actions 完成 |
| 本地化 | 没有新增或删除界面字符串；17 种语言的 394 个界面键和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过（含 D-DIN 两个字体文件的检查），版本为 0.3.11（25） |
| iOS 构建与测试 | Xcode 26.6 在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上编译通过，Swift 警告只有 0.3.8 就有的 `LanguageOverrideBundle`。iPhone 17 Pro 模拟器（iOS 26.4.1）上 42 项 UI 测试的完整运行全部通过；之后改的几处由单独的运行覆盖，其中一次 `testCaptureMainScreens` 等播放器超时，下一次运行中通过。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [50647381740](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50647381740) | 533feef（0.3.10） | 改动前的截图：`testCaptureMainScreens` 和 `testCaptureLanguages` 通过，38 张截图。看出的问题：「更多」面板五行标题的左端从 193 px 到 238 px 不等（3 倍图）；「关于」只有「语言」有图标；设置齿轮是强调色；图片网格的圆角贴着屏幕边缘；换行的中文上下几乎贴住。 |
| [50649889657](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50649889657) | 135820e | 第一轮改动：主页面、新增的 `testCaptureSecondaryScreens` 和多语言三项截图测试通过（66.4、81.5、314.9 秒），43 张截图。确认了方形贴边的图片网格、白色齿轮、「关于」的图标和 ↗（从右到左的语言里也正确）、三个改了配色的面板、行距和「操作手势」的卡片。仍有三处：「更多」面板选择器行的标题左端在 222～223 px，按钮行在 233～238 px（3 倍图），差约 4 pt；「关于」里打开网页的两行分隔线从图标处开始；多选栏的删除图标是系统红。 |
| [50652131529](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50652131529) | 9f760db | 修正这三处之后的完整 UI 测试：42 项全部通过（1738 秒）。iOS 任务在 macos-latest（macos-26-arm64）上用 Xcode 26.6 编译，在 iPhone 17 Pro 模拟器（iOS 26.4.1）上运行；Swift 警告只有 `LanguageOverrideBundle`。截图中「更多」面板五行标题的左端都在 233～238 px（相差不到 2 pt，来自字形本身的留白），选择器的行不再偏左。同次运行中本地化检查、PlayitCore、PlayitTransferCore 通过。 |
| [50652493036](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50652493036) | d659c46 | 「当前列表」改样式后的运行，有了下一个提交后取消，不计入结果。 |
| [50652673984](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50652673984) | 4824b81 | 「当前列表」、看图和「语言」页改动后，选了 5 项：`testCaptureSecondaryScreens`、`testCurrentListSwitchesVideosAndKeepsSearch`、`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain` 通过，截图确认「当前列表」是白字灰图标、看图的关闭和分享是白色、从「关于」进入的「语言」页导航栏是深色底、多选栏的删除图标是珊瑚红。`testCaptureMainScreens` 失败：打开视频后下一帧按钮出现，但 20 秒内既没有变为可用、控制条也没有隐藏，其间一次读取界面用了约 18 秒，失败后收集界面信息用了 57 秒。同次运行的其他测试也比上一次慢约一倍（如 `testCurrentListSwitchesVideosAndKeepsSearch` 59.5 秒，下一次运行 30.8 秒）。9f760db 之后的改动不涉及打开播放器的流程，这项测试在 9f760db 的完整运行和下一次运行中都通过。 |
| [50654781118](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50654781118) | 5dc1eb2 | 搜索无结果页改动后，选了 5 项，全部通过：`testCaptureMainScreens`（109 秒）、`testCaptureSecondaryScreens`（108 秒）、`testCurrentListSwitchesVideosAndKeepsSearch`、`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`、`testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent`。截图确认搜索无结果页的放大镜和空页面一致、文字居中。9f760db 到这个提交之间改过的 App 文件（「当前列表」、看图、「语言」页、媒体库的无结果页），都由这次或上一次运行中通过的测试覆盖；`AppLanguage.swift` 在上一次运行之后没有再改。 |
| [50658824486](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50658824486) | f51b4af | 推送 `main` 后自动触发，在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上用 Xcode 26.6（17F113）Release 构建成功，生成 `Prism-0.3.11-25-unsigned.ipa`（16 MB）。构建后检查：17 种语言的 394 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 242 个中文键都在目录中，App 包内 6698 条编译后的字符串与目录一致。这是本版的安装包（该运行页面 Artifacts 中的 Prism-unsigned-ipa，未签名）。同次推送的 [50658824405](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/50658824405) 中本地化检查、PlayitCore、PlayitTransferCore 通过 |

模拟器截图能确认颜色、对齐、间距和行距的样子，UI 测试能确认改过的行和面板仍能点开、选择和切换。真机上的字体渲染、更大字体下的列表行，以及手指点按的感觉，要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

## 0.3.10（Build 24）历史验证记录

基于 0.3.9（Build 23）。做了 0.3.9 记录中留给你决定的两项：逐帧前进时完全不出声；长按倍速可以选择。顺带修正了逐帧过程中按播放不起作用的问题。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 上听过逐帧时的声音，也没有试过 3× 的流畅度，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **逐帧前进为什么出声**　mpv 0.41 的 `frame-step` 默认用 `play` 方式：`add_step_frame`（player/playloop.c）把 `step_frames` 加 1 并取消暂停，下一帧交给画面后（player/video.c）减到 0 再暂停。这段时间音频照常输出，长度约为一帧，加上已经交给系统的音频缓冲。
2. **mpv 的静音方式**　`frame-step 1 mute`（player/command.c 的 `cmd_frame_step`，参数值 2）先调用 `step_frame_mute(true)`，即 `ao_set_gain(ao, 0)`，再取消暂停。这一步走完时，video.c 先 `set_pause_state(true)`，再 `step_frame_mute(false)`，把增益恢复为 `audio_get_gain` 的值（按音量和静音设置计算，audio.c）。增益在音频输出读取数据时才乘上（audio/out/buffer.c 的 `read_buffer` 最后调用 `ao_post_process_data`）；暂停后 `read_buffer` 不再取数据（`p->paused`）。所以取消暂停之前增益已是 0，恢复增益之前已经停止读取，这一步的两端都不漏声音。iOS 用的 audiounit 输出由系统回调拉取数据，暂停时 mpv 调用 `AudioOutputUnitStop`（ao_audiounit.m 的 `stop`）。
3. **被打断时的补救**　mpv 只在这一步正常走完时恢复增益。这一步被打断时，`step_frames` 被清零，增益停在 0：暂停时 `set_pause_state` 清零，定位时 `reset_playback_state` 清零，到结尾时 `handle_sstep` 暂停。直到音量被重新计算才恢复，也就是 `volume`、`mute` 等带 `UPDATE_VOL` 的选项改变时调用 `audio_update_volume`，或者音频链重建时。这就是 0.3.9 没有使用这种方式的原因。把 `mute` 设成它现在的值不会触发重新计算：`m_config_cache_write_opt`（options/m_config_core.c）比较新旧值，相同就不通知。所以引擎记下发过静音逐帧，在下次真正开始播放之前把 `mute` 翻转一次再设回原值。两次都是真正的改动，mpv 都会重新计算增益；这时 mpv 处于暂停，听不到这次切换。开始播放只有两条路：`setPaused(false)`（播放键、耳机和控制中心、长按快放、打断结束后继续都经过它）和拖动松手后继续播放（`finishCommit`）。引擎的命令按发出顺序进入 mpv 的同一个队列（`mp_dispatch`），先发出的逐帧命令一定先执行。正常走完的逐帧之后也会切换一次，同样在暂停中，没有影响。
4. **逐帧时按播放**　前进一帧还没走完时，mpv 处于播放状态，`step_frames` 仍为 1，再设 `pause=no` 不起作用，mpv 照样停在下一帧，这次播放等于没按。现在 `setPaused(false)` 发现逐帧还在进行，先设 `pause=yes` 结束这一步，再恢复增益和播放。
5. **长按倍速**　`HoldPlaybackSpeed`（PlayitCore）提供 1.5×、2×、3×，默认 2×，存在 UserDefaults 的 `player.holdSpeed`。存的值不在选项里时（从未设置时读到 0，或者其他版本存的值）按 2×。`TemporaryPlaybackState.begin` 增加倍速参数，不可用的值也按 2×。按住开始时读取设置，所以改动在下一次按住时生效。「更多」→「长按倍速」用菜单选择，数字写法与左下角的倍速按钮相同（`%g×`）；按住时的提示从固定的“2× 倍速播放”改为“%@ 倍速播放”，显示实际倍速。mpv 0.41 的 scaletempo2 最高支持 8×（af_scaletempo2.c 的 `max_playback_rate`），3× 时声音保持原来的音高。`FrameDropTally` 本来就不计 1× 以外的丢帧，3× 不会触发轻量渲染。
6. **文字**　新增 5 个界面字符串（「长按倍速」行名、按住时的提示、「操作手势」里的标题和说明、视频画面的旁白提示），删除 4 个旧字符串，17 种语言都已翻译。「操作手势」、README、docs/GESTURES.md 和支持页面都改为说明倍速可选。支持页面里写的“最多 4 倍”放大也改成了 8 倍（0.3.6 起就是 8 倍）。
7. **测试**　PlayitCore 新增 3 项单元测试：所选倍速及恢复、不可用的倍速、存储值的校验。UI 测试新增 `testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`：选 3× 后重新打开「更多」仍是 3×，按住后松手仍恢复 1× 和暂停。按住期间的倍速在 UI 测试里读不到（按住的调用要等手指抬起才返回），3 秒的示例视频也分不出 2× 和 3×，所以倍速本身由单元测试检查。以示例媒体启动时（只有 UI 测试这样启动），「长按倍速」和「播完后」一样恢复默认，一项测试的选择不会带到下一项。逐帧时有没有声音无法自动检查：mpv 没有可以读取输出增益的属性，只能在真机上听。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Linux Swift 6.1.2 下执行 243 项，含新增的 3 项长按倍速测试：242 项通过，1 项跳过（与以前相同），没有失败。GitHub Actions 的 macOS 任务中也通过 |
| PlayitTransferCore | 未改动；GitHub Actions 的 macOS 任务中通过 |
| Swift 语法 | tree-sitter 语法检查 81 个 Swift 文件，0 个错误；Swift 6.1.2 的 `swiftc -parse` 解析本版改动的 7 个 App 文件和 UI 测试文件，无错误 |
| 本地化 | 17 种语言的 394 个界面键和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，版本为 0.3.10（24） |
| iOS 构建与测试 | Xcode 26.6 在 Apple 芯片的 macos-latest 机器上编译通过，没有新的警告。iPhone 17 Pro 模拟器（iOS 26.4.1）上 41 项 UI 测试都通过过：完整运行中 40 项通过，另 1 项在首页读取界面时超时，单独重跑通过。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [47596006873](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47596006873) | ea968f0 | 完整 UI 测试：41 项中 40 项通过，包括新增的 `testLongPressSpeedChoiceIsKeptAndTheHoldStillRestores`、原有的长按测试和用到逐帧的各项播放器测试（逐帧暂停、A–B、看清、帧号与步长）。iOS 任务在 macos-latest（macos-26-arm64）上用 Xcode 26.6 编译，在 iPhone 17 Pro 模拟器（iOS 26.4.1）上运行；Swift 警告只有 0.3.8 就有的 `LanguageOverrideBundle`。失败的 1 项是 `testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`：还在首页往搜索框输入文件名时，XCUITest 三次读取界面都超时（每次约 30 秒），没有走到播放器。同次运行中本地化检查、PlayitCore、PlayitTransferCore 通过。 |
| [47600723249](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47600723249) | daedd00 | 单独重跑 `testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`：通过（95 秒）。daedd00 相对 ea968f0 只改了本文件，所以 41 项 UI 测试在本版的 App 代码上都通过过。 |
| [47602201663](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47602201663) | 390014a | 推送 `main` 后自动触发，在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上用 Xcode 26.6（17F113）Release 构建成功，生成 `Prism-0.3.10-24-unsigned.ipa`（15 MB）。构建后检查：17 种语言的 394 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 242 个中文键都在目录中，App 包内 6698 条编译后的字符串与目录一致。这是本版的安装包（该运行页面 Artifacts 中的 Prism-unsigned-ipa，未签名）。同次推送的 [47602201645](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47602201645) 中本地化检查、PlayitCore、PlayitTransferCore 通过 |

模拟器的运行能确认：选择长按倍速、选项保留、松手后恢复原倍速和暂停；改过的逐帧和播放路径没有让原有的播放器测试失败。逐帧时是否听不到声音、逐帧之后的声音是否正常、按住时的实际倍速和 3× 的流畅度，都要在真机上确认。

## 0.3.9（Build 23）历史验证记录

基于 0.3.8（Build 22）。本轮复查播放器时找到两处要在真机上才会表现出来的问题，以前的检查发现不了：mpv 的着色器缓存从未生效；mpv 的音频输出让音频会话可以混音，Prism 因此当不了 iOS 的「正在播放」App，AirPods 和控制中心控制不到它（第 1～5 项）。UI 测试在模拟器上还暴露了 0.3.8 就有的两个退出：关闭播放器时，以及保存原帧和打开「看清」时（第 6～9 项）。排查测试失败时又查明，循环播放并没有停住，问题在控制条隐藏时测试读到的状态，因此改了控制条隐藏的计时和测试的点法（第 10～12 项）。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 上测量首帧耗时，也没有试过 AirPods、控制中心、来电打断和真机上的保存原帧，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **着色器缓存为什么没生效**　按 mpv 0.41 源码核对：`gpu-shader-cache` 默认开启，但没设 `gpu-shader-cache-dir` 时，`vo_gpu_next.c` 的 `cache_init` 用 `mp_find_user_file(…, "cache", "")` 找目录。`config=no` 时 `options/path.c` 不给任何平台目录，找不到目录 `cache_init` 就直接返回，不创建缓存。libplacebo 7.360 的 Vulkan 后端用这个缓存保存 GLSL 编译出的 SPIR-V（键包含 shaderc 的版本签名和 GLSL 的哈希）和管线缓存（键包含驱动的 `pipelineCacheUUID`）。没有缓存时，每个新播放器（新的 mpv 实例和 GPU 上下文）都要在第一帧之前重新编译。
2. **怎么改**　把 `gpu-shader-cache-dir` 设为 Caches/MPVShaderCache 的绝对路径（`M_OPT_FILE` 类型，绝对路径由 `mp_get_user_path` 原样使用）。mpv 写入时先写临时文件再改名（`misc/io_utils.c` 的 `mp_save_to_file`：`mp_mkostemps` 后 `rename`），所以关闭中的旧播放器和打开中的新播放器同时写，也不会留下写了一半的文件；已存在且大小相同的条目不重写。超过 128 MB 时，关闭播放器会按最近使用排序，删掉超出部分里一天以上没用过的条目（`cache_uninit`）。目录建不起来时不设这个选项，行为与 0.3.8 相同。启动参数 `-prism-no-shader-cache`、`-prism-fresh-shader-cache` 只供 UI 测试关掉缓存或清空后开始。
3. **为什么控制不到 Prism**　Apple 在 WWDC22「Explore media metadata publishing and playback interactions」中说明，App 要成为「正在播放」App，除了注册远程命令，AVAudioSession 还必须使用不可混音的类别和选项。mpv 0.41 的 iOS 音频输出（`audio/out/ao_audiounit.m`；MPVKit 的 iOS 构建启用 audiounit，它的补丁不改这个文件）出声时调用 `setCategory:AVAudioSessionCategoryPlayback withOptions:`，只要没设 `audio-exclusive`，选项就带 `MixWithOthers`。Prism 在 `load()` 里设的是不混音的 `.playback`，但 mpv 出声后被改成可混音，所以 0.3.8 及以前注册的远程命令很可能没起作用。[真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 里“确认不会唤起「音乐」App”这一项，正是这种情况下会失败的检查。
4. **怎么改**　设 `audio-exclusive=yes`。在 mpv 0.41 里它只决定 `AO_INIT_EXCLUSIVE`（`audio.c`），ao_audiounit 据此不加 `MixWithOthers`，类别和 `moviePlayback` 模式不变。随之改变的行为：视频播放时其他 App 开始出声，会打断 Prism，而不是两边同时出声。打开视频时其他 App 的声音本来就会停（`load()` 激活的是不混音的会话），这一点不变。
5. **被打断后**　Apple 的「Handling audio interruptions」说明，旧的打断通知依赖打断方发出结束信号，信号可能不来（iOS 27 起有新的通知替代）。`PlaybackController` 以前在收到结束通知之前拒绝播放、长按 2×、拖动进度条、画面横拖和 A–B 标记；改为不混音后，被「音乐」打断就会常常卡在这个状态。现在播放键和远程播放命令、长按 2× 先调用 `setActive(true)` 取回声音，成功才继续，失败（如通话中）保持暂停。拖动、横拖、逐帧和 A–B 标记不需要声音，打断期间可用，用过之后打断结束时不再自动继续。收到结束通知时的处理不变。

6. **关闭播放器时 App 退出**　在 iPhone 17 Pro 模拟器（iOS 26.4）上，`testCurrentListSwitchesVideosAndKeepsSearch` 和新增的首帧对比测试在点「返回」时 App 退出（SIGABRT）。崩溃报告的调用栈：`PlaybackSurface.dismantleUIView` → `Coordinator.detach()` → `PlaybackController.pause()` → `@Published` 发出变化 → SwiftUI `GraphHost.asyncTransaction` 中的 Swift 独占访问冲突，当时 SwiftUI 正在拆除 `_UIHostingView`。这段代码 0.3.8 就有，0.3.8 的对照运行恰好没碰上。现在 `detach()` 把暂停推迟到主线程的下一轮，`pause()` 在播放器已停止时直接返回；关闭播放器时先 `stop()`，所以推迟的暂停什么也不做。播放画面在一个播放器里只创建一次，切换视频会连同控制器一起重建，推迟的暂停只会作用于将要离开的那个控制器。
7. **模拟器上「看清」和「保存原帧」让 App 退出**　`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo` 在 0.3.8 和本版的模拟器运行中都失败：点「保存原帧」后 App 以 SIGTRAP 退出，没有崩溃报告。临时加的信号处理程序打印出调用栈：mpv `vo_thread` → vo_gpu_next 截图（`control`）→ libplacebo `pl_tex_download` → `pl_tex_download_pbo` → `pl_buf_create` → `vk_buf_create` → `vkAllocateMemory` → MoltenVK `MVKDeviceMemory::ensureMTLBuffer` → `-[MTLSimDevice newBufferWithLength:options:pointer:copyBytes:deallocator:]` → `xpc_shmem_create_readonly` → `_xpc_api_misuse`。libplacebo 把 mpv 的截图内存当作主机内存导入（VK_EXT_external_memory_host），先扩到整 16 KB 页（日志：“Imported host pointer is not page-aligned”），MoltenVK 用 `newBufferWithBytesNoCopy` 包装；模拟器的 Metal 要通过 XPC 把这块内存交给 Mac，内存不是独立的一块时就报错退出。「看清」暂停时的清晰画面走同一条路，同样退出。以前没发现，是因为 Intel 模拟器在创建 Vulkan 实例时就崩溃，而 Apple 芯片上的运行没有选这几项测试。
8. **第一种修法引出的关闭崩溃**　先试的是只在模拟器里让 MoltenVK 只提供窗口和可移植性扩展（`MVK_CONFIG_ADVERTISE_EXTENSIONS=6`）。保存原帧不再退出（运行 47498149352 中这项测试通过），但关闭播放器时 App 以 SIGABRT 退出，崩溃报告的调用栈：MoltenVK `MVKQueuePresentSurfaceSubmission::finish` → 已销毁设备上的 `getMVKConfig` → `__cxa_pure_virtual`。原因：这样也去掉了 VK_KHR_swapchain_maintenance1。libplacebo 7.360.1 没有它时，销毁 swapchain 前只调用 `vkQueueWaitIdle`（vulkan/swapchain.c 的 `swapchain_destroy`），不等每次呈现的 fence；MoltenVK 1.4.2 的 `MVKQueue::waitIdle` 只提交一个空命令缓冲区并等它完成，不保证之前呈现的完成回调已经运行，于是回调在 `vkDestroyDevice` 之后才运行。MoltenVK 没有只隐藏单个扩展的设置，所以放弃了这种修法。
9. **现在的做法**　模拟器里设 mpv 的 `screenshot-sw=yes`。按 mpv 0.41 的 screenshot.c，这时不让 vo_gpu_next 画截图，而是取当前显示的解码帧（`vo_get_current_frame`，VideoToolbox 帧先下载到内存），用 swscale 转成 RGB，完全不经过 GPU 读回。这条路按像素宽高比缩放，但不旋转（旋转由渲染器在画面上做），也不做 HDR 色调映射，所以 `MPVRawFrame` 按 `video-out-params/rotate` 把画面顺时针转正，用精确的矩阵，像素不重新采样。转正的方向用 `sample-rotated.mov` 核对过：mpv 把它的显示矩阵读成 270°（demux_lavf.c），在 Linux 上按 Core Graphics 的坐标模拟这段变换，结果与 ffmpeg 自动旋转后的画面逐像素相同，按 90° 转则不同。仍有三处与真机不同，都只在模拟器里：HDR 视频取出的画面颜色偏淡；「看清」静帧没有播放时那组画面调整（gamma、对比度、去色带由渲染器做）；旋转视频的「看清」静帧上，字幕跟着画面一起转（mpv 先画字幕再由我们转正）。真机仍从 GPU 读回，iPhone 的 Metal 直接映射这些内存页，不经过 XPC，但没有在真机上验证过，已列入[真机验收步骤](docs/DEVICE-ACCEPTANCE.md)。
10. **循环后并没有停住**　开了单条循环的 `testScreenSwipeRestoresPlayingStateWithHiddenControls` 在 0.3.9 和 0.3.8 上（47492782206、47494491879）都失败在“等控制条隐藏”这一步。起初怀疑视频循环一次后停住了，因为测试读到的播放时间不再变化。临时日志排除了这个可能：47498149352 中有声和无声的循环测试都正常循环；47517280351 的 App 日志里，控制条隐藏后时间仍从 2 秒回到 0 秒继续走。时间显示不动是有意的：控制条隐藏时不再刷新时间（`clockIsLive`，0.3.6 起），播放中整个界面因此几乎不重算。原因在测试一侧。同一次运行的临时测试每 0.4 秒读一次：控制条隐藏后，XCUITest 仍列出这些对 VoiceOver 隐藏的按钮，报告它们“可点”，进度条的值停在隐藏那一刻；点下去其实落在画面上，只让控制条重新出现。所以用“不可点”判断控制条已隐藏的两项测试永远等不到；几项先点「更多」或播放键的测试，在模拟器慢时会点在控制条刚隐藏的那一刻（47517280351 中 `testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo` 和首帧对比测试就是这样失败的）。
11. **改动**　隐藏的控制条同时停用（`.disabled`），测试据此判断控制条是否显示，停用的按钮也不会获得键盘焦点。3 秒自动隐藏改为从第一帧出现开始计时：47517280351 的日志里，有一次打开在就绪（12:13:00.889）后约 3.1 秒控制条就隐藏了，第一帧到 12:13:05.287 才出现，控制条比画面早 1.3 秒消失；另一次第一帧出现后只停留了 2.4 秒。UI 测试新增三个辅助方法：点控件前先确认控制条显示（停用时轻点画面），点击没有生效就重试；逐帧暂停也同样重试。等待播放器就绪时，“能逐帧”或“控制条已隐藏”都算就绪，不会错过控制条显示的 3 秒。以示例媒体启动（只有 UI 测试这样启动）时，「播完后」恢复为默认的“停止”，否则一项测试选的单条循环会带到下一项。旋转视频的临时测试改为常规测试 `testRotatedVideoGivesUprightFrames`，检查保存的画面是竖的。临时诊断代码已全部删除。
12. **完整运行中的另外 5 项**　改动后的完整 UI 测试（47520570414）中 40 项有 35 项通过，另外 5 项都是测试本身的问题。3 项播放器测试：新的辅助方法在点下一帧之前要多确认一次控制条，暂停得更晚，3 秒的示例视频已经播完，于是没有向前拖动的余地，也无法把 B 点设在 A 点之后；改为暂停后先把进度拖回开头，长按测试早就这样做。`testHiddenSelectionRequiresScopeBeforeDeleting`：iOS 26 把「仅当前结果」按钮列出两次（嵌套），改为点第一个。`testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent`：「所有视频」包含各文件夹里的文件，移动后的文件仍在搜索结果里，测试等的「清除搜索」按钮只在没有结果时出现，所以等不到；改为直接清空搜索框。0.3.5 时的一次完整运行（47138399106）中它也是这样失败的。「看清」测试切到下一个视频后，先等它开始播放再暂停。

需要你决定，本版未改（两项都在 0.3.10 中做了）：

- 逐帧前进时，mpv 会短暂放出这一帧的声音。mpv 的 `frame-step` 有静音选项，但这一步中途被打断（例如连按）时不会恢复音量，所以没用；如果希望逐帧时完全无声，可以另做。
- 长按倍速固定为 2×。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Linux Swift 6.1.2 下 240 项通过，1 项跳过，与 0.3.8 相同（本版未改 PlayitCore） |
| PlayitTransferCore | 20 项通过（未改动） |
| Swift 语法 | tree-sitter 语法检查 81 个 Swift 文件，0 个错误；Swift 6.1.2 的 `swiftc -parse` 解析本版改动的 6 个 App 文件和 UI 测试文件，无错误 |
| 本地化 | 本版没有新增界面字符串；17 种语言的 393 个界面键和 3 个 Info.plist 键通过检查 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，版本为 0.3.9（23） |
| iOS 构建与测试 | Xcode 26.6 在 Apple 芯片的 macos-latest 机器上编译通过，没有新的警告，构建后的字符串检查通过。iPhone 17 Pro 模拟器（iOS 26.4.1）上 40 项 UI 测试都通过过：改动后的完整运行中 35 项通过，其余 5 项修正测试后在单独的运行中通过。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [47492782206](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47492782206) | 62e08b9 | 着色器缓存和音频改动后的第一次运行，选了 11 项播放器测试，6 项通过。5 项失败：关闭播放器时 App 退出（`testCurrentListSwitchesVideosAndKeepsSearch`、`testShaderCacheFirstFrameTimes`，第 6 项）；点「保存原帧」后 App 退出（`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`，第 7 项）；3 秒的示例视频在长按前已经播完（`testLongPressTemporarilyPlaysThenRestoresPauseAndRate`，8ec8d68 改为先拖回开头）；等不到控制条隐藏（`testScreenSwipeRestoresPlayingStateWithHiddenControls`，第 10 项）。 |
| [47494491879](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47494491879) | 8db992e（0.3.8） | 对照：在 0.3.8 上跑其中 4 项。`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`（点「保存原帧」后保存面板没有出现）、`testLongPressTemporarilyPlaysThenRestoresPauseAndRate` 和 `testScreenSwipeRestoresPlayingStateWithHiddenControls` 同样失败，都不是本版引入的；`testCurrentListSwitchesVideosAndKeepsSearch` 这次通过，关闭时的崩溃并非每次都出现。 |
| [47495980097](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47495980097) | 6145c6b | 临时诊断：信号处理程序在点「保存原帧」和打开「看清」时打印出第 7 项的调用栈。6 项中 5 项失败，都是诊断测试本身或测试点击的问题，不计入结果。 |
| [47498149352](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47498149352) | 3fa35af | 第 8 项的第一种修法：`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo` 通过，但 `testCurrentListSwitchesVideosAndKeepsSearch` 关闭播放器时以 SIGABRT 退出（`__cxa_pure_virtual`），因此放弃。同次运行中有声和无声的两项循环诊断都正常循环（第 10 项）。另有 4 项失败在测试的点击步骤上，App 没有退出：结果包中只有这一次关闭崩溃的报告。 |
| [47517280351](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47517280351) | 7b4861e | 第 9 项的做法：10 项中 6 项通过。关闭播放器不再退出（`testCurrentListSwitchesVideosAndKeepsSearch` 通过，结果包中没有崩溃报告）；`testPausedQuickCaptureOpensFrameSheet`、`testClearViewStaysOnUntilTurnedOff` 通过，模拟器上保存原帧和「看清」不再退出；旋转视频取出的画面转正后为 360×640。4 项失败都在测试一侧（第 10 项）：`testScreenSwipeRestoresPlayingStateWithHiddenControls` 等不到控制条“不可点”，另外 3 项点「更多」时控制条刚好隐藏，面板没有打开。 |
| [47520570414](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47520570414) | a8f6889 | 改动后的完整 UI 测试：40 项中 35 项通过。iOS 任务在 macos-latest 上用 Xcode 26.6 编译，在 iPhone 17 Pro 模拟器（iOS 26.4.1）上运行；Swift 警告除了 0.3.8 就有的 `LanguageOverrideBundle`，只有 UI 测试里两个没用到的变量（dc1e648 已删）。以前失败的播放器测试都通过了：关闭播放器（`testCurrentListSwitchesVideosAndKeepsSearch`、`testShaderCacheFirstFrameTimes`）、保存原帧和「看清」（`testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`、`testPausedQuickCaptureOpensFrameSheet`、`testClearViewStaysOnUntilTurnedOff`）、控制条自动隐藏（`testPlayingControlsAutoHideAndVideoTapRestoresThem`、`testScreenSwipeRestoresPlayingStateWithHiddenControls`）；新的 `testRotatedVideoGivesUprightFrames` 确认保存的画面是竖的。首帧对比（模拟器在 Mac 的 GPU 上编译，只能参考）：不用缓存时第一个、第二个播放器分别为 2.21 秒、0.73 秒，用缓存（从空开始）时为 2.16 秒、0.47 秒。另外 5 项失败见第 12 项。 |
| [47524475873](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47524475873) | dc1e648 | 第 12 项修正后的 7 项测试全部通过：完整运行中失败的 5 项，以及改过的 `testClearViewStaysOnUntilTurnedOff` 和 `testPausedControlsRemainVisibleBeyondAutoHideDelay`。编译没有新的警告。与完整运行合起来，40 项 UI 测试在当前的 App 代码上都通过过：a8f6889 之后只改了测试和文档。 |
| [47526140390](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47526140390) | 022cba2 | 推送 `main` 后自动触发，在 Apple 芯片的 macos-latest 机器（macos-26-arm64）上用 Xcode 26.6（17F113）Release 构建成功，生成 `Prism-0.3.9-23-unsigned.ipa`（16 MB）。构建后检查：17 种语言的 393 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 243 个中文键都在目录中，App 包内 6681 条编译后的字符串与目录一致，没有列出 Xcode 会自动加入目录的新键。这是本版的安装包（该运行页面 Artifacts 中的 Prism-unsigned-ipa，未签名）。同次推送的 [47526140441](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47526140441) 中本地化检查、PlayitCore、PlayitTransferCore 通过 |

模拟器的运行能确认：关闭播放器不再退出；模拟器上保存原帧和「看清」不再退出，旋转视频的画面方向正确；控制条在画面出现后才开始计时，隐藏时停用。着色器缓存让 iPhone 打开视频快多少、AirPods 和控制中心、被「音乐」和来电打断、iPhone 上从 GPU 取回的画面，都只能在真机上确认。上表的首帧对比只有一次运行的数据，只说明缓存起了作用（第二个播放器用缓存时首帧少 0.26 秒）；模拟器在 Mac 的 GPU 上编译着色器，iPhone 上的差别要实测。

## 0.3.8（Build 22）历史验证记录

基于 0.3.7（Build 21）。本轮做了 0.3.7 记录中留待真机数据的两项：掉帧时自动改用轻量渲染；打开视频慢时先显示缩略图，并在「文件信息」里显示首帧耗时，方便在手机上核对。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 上测量丢帧、首帧耗时或缩略图的对齐，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 改动与依据

1. **何时改用轻量渲染**　`LightRenderingPolicy`（PlayitCore）：10 秒内有 3 个不同时刻出现计入的丢帧（`FrameDropTally` 只计 1× 正常播放、开始或继续 1 秒后、帧率不超过屏幕刷新率的丢帧），每个时刻至少相隔 0.5 秒。mpv 每显示一帧检查一次 `frame-drop-count`（command.c 中随 `MPV_EVENT_TICK` 通知），一次卡顿会在连续几帧里各报一次，所以按时刻而不是按帧数计算：一次 0.4 秒的卡顿只算一个时刻。按此规则，每 0.2 秒丢一帧的手机约 1.2 秒后改用；丢帧间隔超过 5 秒的不会触发。8 项单元测试覆盖这些情况和时钟回退。
2. **轻量渲染改什么**　效果等同 mpv 0.41 自带的 fast 配置（etc/builtin.conf）：`scale`、`dscale` 改为 bilinear，`dither`、`correct-downscaling`、`linear-downscaling`、`sigmoid-upscaling`、`hdr-compute-peak` 改为 no（fast 配置里的 `allow-delayed-peak-detect` 只在测峰时起作用，略去）。实现上不逐个改这 7 个 mpv 选项，而是只改一个 `libplacebo-opts`，写成 vo_gpu_next 把这些选项映射到的 libplacebo 7.360 参数：`upscaler=bilinear,downscaler=bilinear,plane_upscaler=bilinear,dither=no,skip_anti_aliasing=yes,disable_linear_scaling=yes,sigmoid=no,peak_detect=no`（键名和取值已对照 libplacebo 7.360.1 的 src/options.c、src/filters.c 和 mpv 0.41 的 vo_gpu_next.c）。mpv 的 `cscale` 未设置时沿用 `scale`（gpu-video.c 默认 `SCALER_INHERIT`），所以 fast 配置也会把色度缩放改成 bilinear，对应 `plane_upscaler`。原因，按 mpv 0.41 源码核对：程序每改一个选项，mpv 都立即运行它的回调（只有 `--input-commands` 会合并，command.c），每个回调都要等渲染线程处理 `VOCTRL_UPDATE_RENDER_OPTS` 并重画当前帧；逐个改 7 个选项，渲染线程会在中间画出 6 种过渡组合，还要为它们编译着色器。改一个选项只等一次、重画一次，不会重新定位，也不重建解码器和 swapchain。这个设置用 `mpv_set_property_async` 发出，引擎的队列不必等待；mpv 按顺序执行排队的请求，之后的截帧（`screenshot-raw`）一定用到新设置。恢复时写回启动时读到的 `libplacebo-opts` 原值（通常为空），读不到就不启用轻量渲染。运行中不改渲染画布尺寸，因为 MoltenVK 后端不处理尺寸变化（见 Playit/Playback/README.md）。
3. **暂停和逐帧仍是高质量**　mpv 的逐帧前进会先取消暂停、显示一帧再暂停（playloop.c 的 `add_step_frame`），从播放状态点逐帧还会先暂停。若每次暂停状态变化都切换，被逐帧的那一帧可能先按轻量画、再按高质量重画。所以暂停时立即恢复高质量，继续播放 0.3 秒后才改回轻量。暂停事件先通知界面，再发出切换。保存原帧前也先恢复高质量。改用后「文件信息」显示“掉帧后已改用轻量渲染，暂停的画面仍为高质量”。
4. **首帧耗时**　从 `PlaybackController` 创建（即播放器打开）算到第一次 `PLAYBACK_RESTART`。mpv 在第一帧显示后才发出这个事件（video.c 在画面就绪时调用 `vo_wait_frame`）。引擎要等视图进入窗口才启动，所以系统日志里引擎记录的 “Initial frame ready” 会比界面上的数字小。
5. **打开时的缩略图**　打开 0.3 秒后仍没有画面才显示，与“正在打开视频…”提示的门槛相同。0.3 秒内出画面时不显示，不会闪。只用已经生成的缩略图：先找内存里的网格图和列表图，再找磁盘缓存，不为此解码，以免与播放器抢解码器。位置由 `VideoSurfaceLayout` 计算，与视频画面相同；mpv 报告画面尺寸之前，用缩略图自己的比例。调暗到 70%，第一帧出现后 0.2 秒淡出；打开失败时直接移除，错误提示显示在黑底上。

需要真机数据或由你决定，本版未改：

- 轻量渲染的门槛（10 秒内 3 个时刻）、缩略图的 0.3 秒门槛和 70% 亮度是按经验定的，需要用真机上的丢帧数和首帧耗时调整。
- 改用轻量渲染后仍然丢帧时，还可以降低渲染画布尺寸。这需要在播放中重建 swapchain，风险较高，本版未做。
- 长按倍速固定为 2×，以及外部文件的画布大小（见下方 0.3.6 记录）。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Linux Swift 6.1.2 下 240 项通过，含新增的 8 项轻量渲染测试。另有 1 项跳过，与 0.3.7 相同 |
| PlayitTransferCore | 20 项通过（未改动） |
| Swift 语法 | tree-sitter 语法检查 81 个 Swift 文件，0 个错误；`swiftc -parse` 解析本版改动的 5 个 App 文件和 UI 测试文件，无错误 |
| 本地化 | 17 种语言，393 个界面键（新增“首帧 %@ 秒”和轻量渲染提示 2 个）和 3 个 Info.plist 键通过检查；按原样显示、不翻译的键从 5 个增加到 6 个（逐帧步长角标“≈%lld”，见下节） |
| 上传网页 | 未改动 |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，版本为 0.3.8（22） |
| iOS 构建与测试 | Xcode 26.6 在 Apple 芯片的 macos-latest 机器上编译通过，没有新的警告，构建后的字符串检查通过。iPhone 17 Pro 模拟器（iOS 26.4）上 7 项 UI 测试通过，其中 6 项会打开播放器：以前的 Intel 机器一打开播放器 App 就退出，这些测试这次第一次在 CI 上跑通。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [47464228866](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47464228866) | 115c5ec | 本地化检查、PlayitCore、PlayitTransferCore 通过。iOS 任务第一次分到 Apple 芯片的 macos-latest 机器，编译 App 和 UI 测试通过，构建后的字符串检查通过。模拟器上播放器能正常打开和播放，5 项 UI 测试中 3 项通过；`testAccurateFrameStepAndScrubKeepsPausedState` 和新增的 `testFileInfoShowsFirstFrameTime` 失败，原因是测试与控件自动隐藏抢时间，不是 App 的问题（见下方说明） |
| [47467811371](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47467811371) | 5cd2e23 | 全部通过。iOS 任务在 macos-latest 上用 Xcode 26.6（17F113）和 iPhoneSimulator 26.5 SDK 编译，唯一的 Swift 警告仍是 `LanguageOverrideBundle`，与 0.3.7 相同。iPhone 17 Pro 模拟器上 7 项 UI 测试全部通过：`testFileInfoShowsFirstFrameTime`、`testAccurateFrameStepAndScrubKeepsPausedState`、`testGestureGuideOpensFromOptionsAndReturnsToPausedVideo`、`testVariableFrameRateUsesEstimatedNumberFromFirstPause`、`testCaptureMainScreens`（含播放器暂停和「更多」面板截图）、`testVerticalSwipeSwitchesVideosInTheCurrentList`、`testUSBTransferInstructionsAreReachable`。模拟器上「文件信息」显示“软件解码 · 丢帧 1 · 首帧 1.84 秒”：模拟器没有硬件解码，也比手机慢，这个数字不代表真机，只说明首帧耗时能从打开一直算到画面出现并显示出来；1 次丢帧没有触发轻量渲染 |
| [47469492375](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47469492375) | 9e6165a | 推送 `main` 后自动触发，分到 Apple 芯片的 macos-latest 机器，用 Xcode 26.6（17F113）Release 构建成功，生成 `Prism-0.3.8-22-unsigned.ipa`（15 MB）。构建后检查本地化：17 种语言的 393 个界面键和 3 个 Info.plist 键齐全，Xcode 提取的 243 个中文键都在目录中，App 包内 6681 条编译后的字符串与目录一致。安装包在该运行页面的 Artifacts 中（Prism-unsigned-ipa）。同次推送的 [47469492309](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47469492309) 中本地化检查、PlayitCore、PlayitTransferCore 通过（推送时不运行模拟器测试，把 macOS 机器留给 IPA 构建） |
| [47469913830](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47469913830) | 8db992e | 推送 `main` 后再次自动触发（与上一次相比只在字符串目录中多了“≈%lld”这一条），在 Apple 芯片的 macos-latest 机器上用 Xcode 26.6 Release 构建成功，生成 `Prism-0.3.8-22-unsigned.ipa`（15 MB）。构建后检查：17 种语言的 393 个界面键（另有 6 个按原样显示）和 3 个 Info.plist 键齐全，Xcode 提取的 243 个中文键都在目录中，App 包内 6681 条编译后的字符串与目录一致；上一次日志中的“Other keys Xcode extracted, which it adds to the catalog when building in Xcode: ["≈%lld"]”不再出现。这是本版最新的安装包（该运行页面 Artifacts 中的 Prism-unsigned-ipa）。同次推送的 [47469913760](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47469913760) 中本地化检查、PlayitCore、PlayitTransferCore 通过 |

第一次运行失败的原因：播放时控件在 3 秒后自动隐藏。模拟器很慢，测试先找到按钮，过了约 0.5～0.9 秒才发出点击，恰好在这段时间里控件隐藏了，点击于是落在画面上，只把控件叫了出来（这是正常的轻点行为）。失败时的界面结构显示，「更多」面板确实没有打开，视频已播放到最后一帧。这与本版的改动无关：这些播放器测试以前在 Intel 机器上根本跑不起来，所以没暴露出来。

修正方法：新增测试辅助方法 `pausePlayback()`，按按钮在屏幕上的位置点击（这种点击不会因元素暂时消失而报错），直到按钮本身显示“播放”为止；暂停后控件不再自动隐藏。五项需要先暂停的播放器测试改用它。逐帧测试如果遇到模拟器已播放到最后一帧，就先后退一帧，而不是前进。

排查时顺带改进了轻量渲染的切换方式（见上方第 2、3 项）：从逐个设置 7 个 mpv 选项改为设置一个 `libplacebo-opts`，发出时不等待，暂停事件先通知界面。第二次运行已包含这些改动。之后的提交 1509907 在这个设置里补上了色度缩放 `plane_upscaler=bilinear`（只改了一个字符串常量），d11d48d 只改文档。

IPA 构建后的检查还列出一个 Xcode 会自动加入字符串目录的键“≈%lld”：逐帧步长不是 1 帧时，上一帧、下一帧按钮角上的“≈5”。它是符号加数字，不需要翻译；0.3.6 加入这个角标后就有，0.3.7 的 IPA 日志里同样列出，不是本版引入的。但用 Xcode 打开工程构建时，Xcode 会把它当作新条目加进 Localizable.xcstrings，17 种语言都显示待翻译。现在按工程里“%lld / %lld”等键的做法，把它加入目录并标为不翻译（`shouldTranslate: false`），显示效果不变（数字仍按所选语言的格式显示）。这一改动在 IPA 构建之后提交（8db992e），推送后再次自动触发的 IPA 构建 47469913830 确认：日志中不再列出这个键，Xcode 提取的键都已在目录中，用 Xcode 打开工程构建时不会再新增待翻译条目。

## 0.3.7（Build 21）历史验证记录

基于 0.3.6（Build 20）。本轮改了网格缩略图的解码尺寸和回到前台时的重新扫描。下表是 Linux、桌面版 libmpv 和 GitHub Actions 上的实际结果。没有在 iPhone 上测量内存、缩略图首次生成的耗时或滚动帧率，需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 审查结论

发现并已修改：

1. **网格缩略图被拉大**　网格用 `scaledToFill` 裁切铺满格子，所以要看图片的**短边**能否盖住格子。以前所有缩略图都按长边 320 像素解码。按 3 倍屏计算：照片网格每行 3～4 格，格子 318～398 像素见方，4:3 照片只有 240 像素高，放大 1.3～1.7 倍；视频网格每行 2 格、比例 1.6:1，格子 524×327～594×371 像素，16:9 画面只有 180 像素高，放大 1.8～2.1 倍；9:16 竖拍视频只有 180 像素宽，放大约 3 倍，录屏更多。现在网格单独使用一档尺寸：按图片比例算出刚好盖住格子的长边（照片格按 420 像素、视频格按 600×375 像素计算），最长 1120 像素，小图不放大（`ThumbnailSizing`，PlayitCore 中有单元测试）。照片的尺寸取自已读到的元数据，没有时读文件头；视频没有元数据时读取轨道尺寸和旋转。列表行和播放队列仍用 320 像素，缓存键不变。
2. **MKV、AVI 缩略图**　mpv 探针以前把画面缩到 320 像素以内。现在用 `scale=w='min(iw,1120)':h='min(ih,1120)':force_original_aspect_ratio=decrease:force_divisible_by=2`：最长 1120 像素、不放大、宽高为偶数。每个文件缓存一张网格尺寸的画面，列表再从中缩小。探针缓存从 24 MB 提高到 64 MB，可存约 60 个 16:9 文件的画面。
3. **回到前台时整页刷新**　`scenePhase` 每次变为 active 都会重新扫描，扫描结果无论是否变化都会替换 `items` 并增加 `revision` 和 `queryRevision`，导致重新检索、重新加载文件夹和核对多选。现在扫描结果在后台与当前列表和上次发布的文件夹统计比较，都相同时不发布。比较文件夹时用的是上次**发布**的统计，而不是上次扫描的：一次扫描被后续请求取代时，它看到的变化仍会由下一次扫描发布。`isLoading` 只在首次扫描时设置，之后的扫描不再先后发布两次加载状态。
4. **奇数尺寸画面**　在桌面版 libmpv 0.37 上测试新参数时，2.39:1 影片缩放后高 469 像素，mpv 用 zimg 把 4:2:0 画面转成截图时读越界，6 次中有 4 次崩溃。旧参数在 1920×800 影片上得到 320×133，valgrind 同样报告越界读取。本工程固定的 MPVKit 版本（98c3453e）构建 mpv 时关闭了 zimg（构建脚本中的 `-Dzimg=disabled`），iOS 走 swscale，用 swscale 重测新旧参数都没有越界，所以 0.3.6 在 iPhone 上应不受影响。新参数要求宽高为偶数，两条路径都不会出现奇数尺寸。

检查过、未改动：

- 隐私清单已声明 UserDefaults、文件时间戳、磁盘空间和系统启动时间四类 API 的使用理由。
- 首页棱镜标志的倾斜效果只在可见时读取运动传感器，并遵循“减弱动态效果”。
- 媒体库后台补读时长和尺寸时已按批合并更新，不会逐个文件刷新列表。

需要真机数据或由你决定，本版未改：

- 长按倍速固定为 2×，以及播放时的渲染负载和外部文件的画布大小（见下方 0.3.6 记录）。
- 打开视频、解码器尚未出第一帧时，可以先显示缩略图，减少黑屏的感觉。需要在真机上比较首帧时间后再决定是否值得做。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Linux Swift 6.1.2 下 232 项通过，含新增的 6 项缩略图尺寸测试和 1 项重扫比较测试。另有 1 项跳过，与 0.3.6 相同 |
| PlayitTransferCore | 20 项通过（未改动） |
| mpv 探针 | 用 C 程序按 `MPVMediaProbe` 的设置调用系统的 libmpv 0.37，加 `sws-allow-zimg=no` 模拟 iOS 的 swscale 路径，在 valgrind 下截图。1920×1080 → 1120×630，640×360 → 640×360（不放大），1080×1920 → 630×1120，1920×804 → 1122×470，1920×800 → 1120×466，642×362 → 642×362，720×480（像素比 32:27）→ 853×480，3840×2160 → 1120×630，1920×1080 旋转 90° → 630×1120。均无越界读取。1122 和 853 是 mpv 按显示比例修正后的宽度，App 随后再按网格尺寸缩小 |
| Swift 语法 | `swiftc -parse` 解析本版改动的 6 个 App 文件和 UI 测试文件，无语法错误。tree-sitter 语法检查器本机未安装，本次未运行 |
| 本地化 | 17 种语言，391 个界面键和 3 个 Info.plist 键通过检查。本版没有新增界面文字 |
| 上传网页 | 8 项通过（未改动） |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，版本为 0.3.7（21） |
| iOS 构建与测试 | Xcode 26.6 编译通过，没有新的警告。模拟器上 4 项 UI 测试通过，截图测试在打开播放器前完成全部媒体库截图。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [47453474355](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47453474355) | 4683f3e | 本地化检查、PlayitCore、PlayitTransferCore 通过。iOS 任务在 macos-26-intel 上用 Xcode 26.6（17F113）和 iPhoneSimulator 26.5 SDK 编译 App 和 UI 测试，编译通过；唯一的 Swift 警告仍是 `LanguageOverrideBundle`，与 0.3.6 相同。在 iPhone 17 Pro 模拟器上运行 5 项 UI 测试：`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`（含从照片网格打开照片，用到新的占位图逻辑）、`testPhotoGridStaysVisibleWhileSelecting`、`testUSBTransferInstructionsAreReachable`、`testVideoSelectionSurvivesGridToggle` 通过。`testCaptureMainScreens` 拍下视频列表、视频网格、图片、文件夹、传文件和关于页 6 张截图后，打开播放器时 App 退出（Lost connection to the application），与之前各版本在 Intel 模拟器上的情况相同 |
| [47457151228](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47457151228) | a45a728 | 推送 `main` 后自动触发的 IPA 构建（[47457147474](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47457147474)）被随后手动触发的同组构建取消（工作流设置为同一分支只保留最新一次）。手动构建在 macos-26-intel 上用 Xcode 26.6 Release 构建成功，生成 `Prism-0.3.7-21-unsigned.ipa`（15 MB）。构建后检查本地化：17 种语言的 391 个界面键和 3 个 Info.plist 键齐全，App 包内 6647 条编译后的字符串与目录一致。安装包在该运行页面的 Artifacts 中（Prism-unsigned-ipa） |

截图核对（iPhone 17 Pro 模拟器，3 倍屏）：

- **照片网格**　格子 398×398 像素。与此前一次 CI 在同型号模拟器上的截图（当时的缩略图规则与 0.3.6 相同）比较同一张测试图（640×360）：以前的缩略图是 320×180，被放大约 2.2 倍，色条边缘的过渡（亮度 10%～90%）宽 3 像素；现在解码出整张 640×360，边缘过渡 1 像素，棋盘格里的噪点也能看清。
- **视频网格**　5 个测试视频都有缩略图，包括旋转、竖拍、变帧率的 MKV 和 AVI。其中 AVI 和 MKV 由 mpv 探针生成，说明新的缩放参数能被 MPVKit 自带的 libmpv 正常解析（参数无效时不会有缩略图）。这两个测试文件只有 320×180，按规则不放大，所以在网格里和以前一样偏软。
- **视频列表**　缩略图、时长和分辨率显示正常，与 0.3.6 一致。

## 0.3.6（Build 20）历史验证记录

基于 0.3.5（Build 19）完整源码，审查播放和拖动快进的流畅度并修改。下表是 Linux 和 GitHub Actions 上的实际结果。没有在 iPhone 上测量帧率、卡顿或功耗，流畅度改善需要按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 确认。

### 审查结论

已经合理、未改动的部分：

- 解码、定位、截图都在 mpv 的专用队列执行，主线程只接收事件。
- 播放时间由独立的 `PlaybackClock` 发布，只有时间、进度条和拖动预览随之刷新。控件隐藏后停止发布，播放中整个界面基本不刷新。
- 拖动定位由 `PlaybackSeekCoordinator` 管理：同一时间只解码一个定位，最多排队一个最新目标，不会因手指事件堆积。精确定位平均超过 0.2 秒的文件自动改用关键帧预览，手指停 0.12 秒后补精确帧。松手时总是精确定位。
- 硬件解码优先使用 `videotoolbox`，失败时退回 `videotoolbox-copy`。

发现并已修改：

1. **画面上左右拖动**　`screenSeekDelta` 原是控制器的 `@Published` 属性，每次手指移动（每秒 60～120 次）都会让整个 `VideoPlayerScreen` 重新计算，包括全部控件和 `PlaybackSurface.updateUIView`。这和 `PlaybackClock` 的设计初衷相悖。现在改由 `PlaybackClock` 发布，只有预览框重新计算。
2. **重复赋值**　`@Published` 属性即使被赋相同的值也会触发整页刷新。解码器在每次逐帧时都会再确认一次暂停，解码器重新配置时也会重复报告时长、尺寸等信息。现在只在值变化时赋值（`PlaybackController.update(_:to:)`）。
3. **ProMotion**　Info.plist 缺少 `CADisableMinimumFrameDurationOnPhone`，120Hz iPhone 上的 App 画面最高 60Hz。
4. **可核对的指标**　新增「更多」→「文件信息」中的“硬件解码 · 丢帧 N”。mpv 的 `frame-drop-count` 每帧随播放进度一起通知（已对照 mpv 0.41 `player/command.c`）。统计逻辑 `FrameDropTally` 在 PlayitCore，有单元测试。

需要真机数据后再决定，本版未改：

- **渲染负载**　MPVKit 所用的 mpv 0.41 默认使用高质量缩放（已对照 mpv 源码 `video/out/gpu/video.c`）：lanczos 放大、hermite 缩小、线性光缩小和 sigmoid 放大。画面固定渲染到正方形画布，边长约为屏幕长边的 1.25 倍，并参考视频尺寸，较新机型最大约 3584。4K 或 HDR 视频在较旧 iPhone 上可能因此掉帧。如果 1× 播放时丢帧数持续增加，下一步可以在播放时改用轻量缩放（类似 mpv 的 `profile=fast`），暂停时恢复高质量，或者缩小画布。
- **外部文件的画布**　从「文件」打开的视频没有预先读取尺寸，画布按屏幕取上限。720p 视频也会渲染到约 3328×3328（iPhone 15 Pro）。
- **长按 2×**　长按固定为 2 倍速。已设 2× 时长按不会更快，设 3× 或 4× 时长按反而变慢。
- **长 GOP 文件**　关键帧间隔长的文件在播放中拖动时，预览停在目标之前的关键帧，手指停下后才补精确帧。这是 mpv 关键帧定位的固有行为。

### 检查结果

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Linux Swift 6.1.2 下 225 项通过，含新增的 6 项丢帧统计测试。另有 1 项跳过，与 0.3.5 相同 |
| PlayitTransferCore | 20 项通过（未改动） |
| Swift 语法 | 语法检查器解析 77 个 Swift 文件，无语法错误 |
| 本地化 | 17 种语言，391 个界面键和 3 个 Info.plist 键通过检查。新增 4 个键：硬件解码、硬件解码（拷贝）、软件解码、丢帧 %lld |
| 工程 | 用 `scripts/generate-project.py` 重新生成的工程与提交内容一致。`validate-project.py` 通过，版本为 0.3.6（20） |
| iOS 构建与测试 | Xcode 26.6 编译 App 和 UI 测试通过，模拟器运行 1 项 UI 测试通过。详见下节 |

### GitHub Actions 结果

| 运行 | 提交 | 结果 |
| --- | --- | --- |
| [47331600593](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47331600593) | 372f03e | 失败。iOS 编译报错 `PhotoLayout.swift:6:105: error: type 'CGSize' has no member 'zero'`。该文件来自上传的 0.3.5 源码，此前的提交都没有改动它。也就是说，0.3.5 源码本身无法在 Xcode 中编译。0.3.4、0.3.5 只在 Linux 上检查过，而 Linux 的 Foundation 自带 `CGSize` 等几何类型，所以当时没有发现 |
| [47332387329](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47332387329) | 1906374 | 给 `PhotoLayout.swift` 补上 `import CoreGraphics` 后重跑。本地化检查、PlayitCore、PlayitTransferCore 通过。iOS 任务在 macos-26-intel 上用 Xcode 26.6（17F113）和 iPhoneSimulator 26.5 SDK 编译 App 和 UI 测试，编译通过。唯一的 Swift 警告来自加入多语言时的 `LanguageOverrideBundle`（Sendable 声明），本版没有改动该文件。在 iPhone 17 Pro 模拟器上运行 `testUSBTransferInstructionsAreReachable`，通过（108 秒） |
| [47337564654](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47337564654) | 8937534 | 推送 `main` 后自动触发的 IPA 构建（[47335100958](https://github.com/stanleyusingclaude2-max/Prism/actions/runs/47335100958)）等了 15 分钟没有分到 Apple 芯片的 macOS 机器（GitHub 提示容量不足），被取消，与代码无关。改用 macos-26-intel 手动重跑：Xcode 26.6 Release 构建成功，生成 `Prism-0.3.6-20-unsigned.ipa`（15 MB）。构建后检查本地化：17 种语言的 391 个界面键和 3 个 Info.plist 键齐全，App 包内 6647 条编译后的字符串与目录一致。安装包在该运行页面的 Artifacts 中（Prism-unsigned-ipa） |

编译通过说明 0.3.4、0.3.5 新增的界面代码（媒体库多选、视频网格、照片查看、Wi-Fi 传输会话、步长菜单等）和本版改动都通过了 iOS SDK 的类型检查。CI 的 Intel 模拟器一打开播放器就崩溃（之前的版本也是这样，与本版改动无关），所以播放相关的 UI 测试没有在 CI 上运行，需要在 Mac 的 Apple 芯片模拟器或 iPhone 上运行。

## 0.3.5（Build 19）历史验证记录

基于 0.3.4 完整源码。Linux 环境已完成下列检查。没有运行 Xcode、iOS 模拟器或 iPhone，无法据此确认 iOS SDK 类型检查、签名、设备内存、手势表现或真实 Wi-Fi 传输。

| 检查 | 结果 |
| --- | --- |
| PlayitCore | Swift 6.0.3 下 219 项通过。覆盖文件替换、旧索引升级、最近播放排序、选择大小去重、图片适配及旋转焦点 |
| PlayitTransferCore | 20 项通过。覆盖上传任务标识在请求头中的传递、独立会话和重复提交记录 |
| 上传网页 | Node.js 执行实际队列脚本，8 项通过。可运行 `node --test scripts/test-upload-page.cjs` |
| Chromium | 实际 Swift 模板配合模拟接收端。1280 像素宽度下模拟第一次保存后回执丢失，2 个文件仅发送 2 次 POST。390 像素下模拟空间不足，768 像素下模拟首次断线，重试后均完成 2 个文件。三组均无水平溢出 |
| 接收逻辑 | 在临时目录中运行接收端请求处理和文件提交方法，模拟连接和可用空间。并发重复任务暂停，重试返回已保存文件名，用户再次选取同名文件可独立保存 |
| 工程与语法 | 检查生成工程、资源、字体、样片、依赖版本与脚本。Swift 前端解析 App 和 UI 测试源码，另用语法检查器解析 75 个 Swift 文件 |
| 本地化 | 17 种语言，387 个界面键和 3 个 Info.plist 键通过覆盖和格式检查 |
| 待执行 | 已添加切换视频网格时保留选择的 XCUITest。请参阅 [iPhone 验收步骤](docs/DEVICE-ACCEPTANCE.md) |

## 0.3.4（Build 18）历史验证记录

本轮基于 0.3.3 修订版。在 Linux 运行 Swift 6.0.3、Node.js 和 Chromium。没有 Xcode、iOS SDK、模拟器或 iPhone。下面是本轮的实际结果，文末的历史构建不代表本版本已通过 iOS 编译。

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 213 项通过。新增选择范围、批量索引、写入失败及重启恢复等 6 个用例 |
| PlayitTransferCore | 18 项通过 |
| 上传网页 | 使用页面实际 JavaScript，5 项离线队列测试通过。运行 `node --test scripts/test-upload-page.cjs` |
| Chromium | 用真实上传页和模拟响应测试 8 个文件。首次中断后只发 1 次请求，其余 7 个等待。重连后重试首项，共 9 次请求完成 8 个文件。批量重试仅重发失败项，过期地址停止上传 |
| 网页布局 | 在宽度 320、390、760、1280 像素下检查无水平溢出，断线时容量仍可见 |
| 工程与资源 | 重新生成 Xcode 工程，校验版本、工程引用、资源、字体、样片、MPVKit 锁定版本、上传脚本及 Shell 脚本 |
| 本地化 | 17 种语言，382 个界面键和 3 个 Info.plist 字符串通过格式与覆盖检查。未逐语言真机排版 |
| Swift 源码 | Swift 前端语法解析和树结构语法检查。已补充三项 XCUITest，需在 Xcode 运行 |

### 导入开销对照

在临时文件夹预置 1,000 个一字节文件，每轮再复制 100 个一字节文件，使用 Release 优化编译仓库代码。对照组每次入库写索引，批量组每 32 个文件写入，最后各扫描一次。两轮对照耗时 0.767 和 0.773 秒，两轮批量耗时 0.277 和 0.322 秒。按保存后索引文件大小累加，约从 9.7 MB 降至 0.40 MB。该数值不包含实际视频解码和相册提供程序耗时，也不等同于硬件写入量。

### 后续验收

见 [设备验收](docs/DEVICE-ACCEPTANCE.md)。尤其需要检查 SwiftUI 类型检查、横竖屏与大字、字幕刷新、连续拖动、真机相册和局域网传输。多帧依据标称帧率换算，不能保证变帧率视频每次精确跳过指定帧数。单帧仍使用解码器逐帧命令。

---

## 以下为 0.3.3（Build 17）及更早版本的历史记录


## 193284a 源码修订版

本次验证在 Linux x86_64 使用 Swift 6.0.3 完成。项目版本仍为 0.3.3（Build 17）。

| 检查 | 结果 |
| --- | --- |
| PlayitCore | 207 项通过，0 失败 |
| PlayitTransferCore | 18 项通过，0 失败 |
| 文件夹索引 | 临时目录包含 100 个文件夹和 1,000 个媒体文件。复用同一份快照生成 100 次移动列表，每个文件夹计数均正确，索引内容不变 |
| 工程与资源 | 140 个 PBX 对象、36 个 Swift 文件目标归属、6 个样片和 MPVKit 版本锁定检查通过 |
| 本地化 | 17 种语言、375 个界面键和 3 个 Info.plist 字符串通过静态检查 |
| 语法 | 69 个 Swift 文件通过语法解析，上传页面 JavaScript 与 Shell 脚本通过检查 |

新增回归测试覆盖变帧率时间戳、删除中断后的文件和播放记录恢复、同名冲突、已提交删除清理、目录快照、库内外路径识别及传输到期。删除恢复测试通过构造各中断阶段的真实文件和索引状态验证。

本次未编译或签名 iOS App。新增的 `testVariableFrameRateUsesEstimatedNumberFromFirstPause` 需要 Xcode 模拟器。设备上的解码、系统文件打开、Wi-Fi 传输以及屏幕自动锁定仍需按 [真机验收步骤](docs/DEVICE-ACCEPTANCE.md) 检查。

## 以下为修订前的历史验证记录

历史记录中的工程数量、测试数量和帧号显示条件对应当时的源码。


本次交付为 Xcode 源码工程。已重新生成并检查工程，包括 128 个 PBX 对象、32 个 App/UI 测试 Swift 源文件归属、字体、颜色、图标、6 个测试素材和 MPVKit 依赖锁定。工程检查使用系统 libplist 解析 OpenStep；网页 JavaScript 与 shell 脚本也通过语法检查。

本环境未运行 Xcode、Swift 单元测试、模拟器或真机测试。新回归用例覆盖相册临时文件的命名和重名、图片在网格中的多选，以及暂停后直接打开截帧面板。

在 iPhone 上请重点验收空库导入、取消相册选择、批量选择本地与 iCloud 素材、从子目录导入，以及横屏暂停时「保存此帧」的位置。

## Prism 0.3.2（Build 16）历史验证记录

本版本在没有 Xcode、iOS SDK 和 Swift 工具链的 Linux 环境中修改，**未经编译**。首次在 Mac 上构建时如有编译错误，请把第一条红色错误的完整内容发回。

已完成的检查：

- 工程：`scripts/generate-project.py` 先对 0.3.1 源码重新生成，结果与原工程逐字节一致；再加入新文件 `PrismBrandMark.swift` 并升到 0.3.2（Build 16）重新生成，App 与 UI 测试目标版本一致。
- `scripts/validate-project.py` 完整通过。它需要的 openstep-parser 在本环境无法安装，因此用一个只解析 pbxproj 文本格式的本地替代品运行（未放进工程）；其余检查照常执行，包括 Swift 文件归属、资源引用、`Image("PrismMark")` 能在资源目录中找到、AppIcon 为 1024×1024 无透明通道的 RGB PNG、矢量源改为 `Design/AppIcon-B.svg`、字体、测试素材（ffprobe）和上传网页 JavaScript（node）。
- 图标：`Design/AppIcon-B.svg` 用 Chrome 渲染后与 `AppIcon-1024.png` 逐像素比对，差异为 0。标志 `PrismMark` 的 1x/2x/3x 为同一矢量源按 28／56／84 像素高直接渲染，并在深色背景上检查了小尺寸效果。
- 源码结构：改动的 8 个 Swift 文件做了词法与括号配对检查。`scripts/validate-swift-syntax.py` 需要的 tree-sitter-swift 无法安装，没有运行。
- 核心逻辑：新增 `MediaLibraryRepository.setMetadata(_:)` 批量写入，并在 `MediaLibraryRepositoryTests` 中加了覆盖“成功写入、文件已被替换、文件已被删除”三种情况的测试。需在 Mac 上用 `swift test --package-path Packages/PlayitCore` 运行。
- UI 测试：新增 `testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`（点标志打开“关于”、从网格打开看图页并关闭）。

需要在 Mac／iPhone 上确认：

1. iOS 编译。可能出问题的地方：
   - `PrismBrandMark.swift` 里 iOS 26 才有的 `sharedBackgroundVisibility`，已用 `#if compiler(>=6.2)` 和 `#available(iOS 26.0, *)` 隔开，Xcode 16 编译时不会用到它。
   - `MediaThumbnail.swift` 里的 `ImageWorkLimiter` actor（取消与续体）。
   - `PhotoViewer.swift` 里的 `UIPageViewController` 封装。
2. PlayitCore、PlayitTransferCore 单元测试和全部 UI 测试。
3. [真机验收](docs/DEVICE-ACCEPTANCE.md) 中“0.3.2 图标、标志与图片性能”的 7 项，重点是上千张图片时网格滑动和看图翻页的流畅度，以及与 0.3.1 的 Instruments 对比。滑动卡顿的原因是根据代码分析定位的，本环境无法实测，修复效果以真机为准。

## 0.3.2 之后：宽屏横屏按钮

- 宽度为 regular 的屏幕（iPad、展开的 iPhone Duo 内屏）竖着拿时不再显示“横屏播放”按钮；普通 iPhone 不受影响。
- 系统拒绝强制转屏时，不再弹出“无法调整屏幕方向”，而是安静地回到常规布局。
- `assertLandscapeRotation` 在 regular 宽度下改为确认按钮不出现。
- 同样未经编译。需在 Mac 上确认：iPhone 模拟器横屏按钮照常可用；iPad 模拟器竖屏不显示按钮；有 Xcode 27.1 后在 iPhone Duo 模拟器里验证折叠／展开时的播放。

## 上架准备与改进（0.3.2 之后）

本轮在 Linux 上安装了 Swift 6.1.2，第一次真正编译并运行了两个核心包的测试；也装齐了 `openstep-parser`、FontTools、Node.js 和 ffprobe，完整运行了工程检查。

已完成的检查：

- `swift test --package-path Packages/PlayitCore`：147 个测试，146 个通过，1 个跳过（目录权限测试在 root 用户下无法生效，属预期）。包括 0.3.2 新增的 `MediaLibraryRepository.setMetadata(_:)` 批量写入测试。
- `swift test --package-path Packages/PlayitTransferCore`：17 个测试全部通过。
- `python3 scripts/validate-project.py` 完整通过（使用真正的 openstep-parser）。
- `scripts/generate-project.py` 重新生成的工程与仓库一致；本轮唯一的工程改动是 App 的 Release 配置加入 `EXCLUDED_SOURCE_FILE_NAMES = Fixtures`。
- 隐私清单和 Info.plist 用 plistlib 解析通过。
- 导入排队、缩略图 key、缩略图缓存清理和分辨率显示这几段代码，抽出到单独的 Swift 文件里用 `-swift-version 5 -strict-concurrency=targeted` 编译（无警告）并运行：三批重叠的导入全部按顺序完成、没有丢失；同一文件在 App 容器路径变化后 key 不变，外部文件仍按完整路径区分；缓存超出预算时从最旧的文件开始删到预算的 3/4。

iOS 部分（SwiftUI、UIKit、MPVKit）仍未编译。需要在 Mac／iPhone 上确认：

1. iOS 编译通过。
2. 中文系统界面：搜索栏“取消”、分享面板、导入文件的选择器、长按文字的菜单都显示中文；把 iPhone 语言切到英文时，这些系统界面也显示中文（与 App 文字一致）。
3. 导入排队：从“+”导入一批较大的视频，拷贝过程中切到“传文件”页再“从文件导入”一批，两批都应入库，底部提示显示“另有 1 批等待”。
4. 缩略图：覆盖安装新版本后，已有的缩略图第一次启动会重新生成一次（key 格式变化），之后再更新 App 不应再全部重新生成。
5. 上传临时文件：Wi-Fi 上传一个大文件的过程中从 Xcode 停止 App，再次启动后，“文件”App 或 Xcode 的容器下载中 `Documents/.playit-incoming` 不再存在。
6. Archive 后检查 `.app` 包内没有 `Fixtures` 目录，且 `PrivacyInfo.xcprivacy` 在包内。

## 文件夹分类中的选择与全选删除

问题：在“文件夹”分类点“选择”后，轻点文件夹仍会进入文件夹而不是勾选；“全选”只选文件；删除只处理文件；只有文件夹的页面，“选择”按钮不可用。

修复：
- `MediaLibraryRepository.delete(folders:items:)`：一次删除所选文件夹和文件。先校验整个选择，再把所有条目移入暂存目录，索引写入失败时全部恢复；嵌套在所选文件夹里的文件夹和文件随上级一起删除；删除后清理变空的上级目录，与现有删除行为一致。
- `LibraryStore.deleteSelection(folders:files:)`：调用上面的操作，只重新扫描一次，并上报被删除和被清理的目录，让正在浏览的页面退回上一级。
- `LibraryView`：选择模式下文件夹行显示勾选圈，轻点切换勾选；“全选／取消全选”包含文件夹；计数包含文件夹；有文件夹时删除改为“删除 N 个文件夹和 M 个文件？”确认；选中文件夹时移动按钮不可用；文件夹的“更多”菜单和长按菜单加入“多选”；选择栏优先于导入进度显示；勾选状态报告给 VoiceOver。

已验证：
- `PlayitCore` 新增 4 个测试并全部通过（共 151 个，1 个跳过）：混合删除、嵌套与重复选择、任何一项无效时什么都不删、索引写入失败时全部恢复、变空的上级被清理、空选择不做任何事。另外故意去掉“回滚”和“跳过所选文件夹内的文件”两段实现各一次，对应测试都能失败。
- `LibraryStore.deleteSelection` 及其后台调用原样抽出，与真实的 PlayitCore 一起编译（Swift 5 模式、并发检查 targeted），在临时媒体库上运行：全选并删除一个文件夹里的两个子文件夹和一个文件后，该文件夹被清理并上报；包含不存在的文件夹时整批不删并给出错误。
- 新增 UI 测试 `testSelectionModeSelectsFoldersAndSelectAllDeletesThem`（未运行）。

`LibraryView` 的 SwiftUI 改动未编译，需要在 Mac 上确认，并按 [真机验收](docs/DEVICE-ACCEPTANCE.md) “文件库与导入”第 9 项操作一遍。

## 长视频拖动与重力感应标志

拖动：
- 原因：长视频关键帧间隔长，精确定位慢（可达一秒），而拖动中的精确预览会让后续位置排队等待，画面停住。短视频精确定位快，所以只在长视频上出现。
- `PlaybackSeekPolicy.preview`、`ExactSeekCost` 和 `PlaybackSeekCoordinator`（PlayitCore）加 18 个测试，全部通过。其中一个测试模拟长视频拖动（精确解码 0.8 秒、关键帧 30 毫秒）：修改后拖动中两帧之间最长不超过 0.1 秒；去掉“替换过时的精确解码”后同一测试失败，出现 0.75 秒的停顿。
- `MPVEngine` 改为由协调器决定何时发送定位命令。mpv 对 seek 命令的回复先于这次定位的 `MPV_EVENT_SEEK`，所以只有回复之后的定位事件才算数，被替换的旧定位晚到的事件不会结束新的定位。这部分依赖 libmpv，只能在 iOS 上编译和验证。

标志：
- 先用网页 Canvas 按同样的路径、渐变和倾斜映射画出原型，静止状态与 `Design/PrismMark.svg` 对比一致，再写成 SwiftUI `Canvas`。
- 新增 UI 测试 `testPrismMarkFollowsTilt`：调试版启动参数 `-prism-demo-tilt` 让标志自行摆动（模拟器没有运动传感器），在“关于”页截图保存到测试结果。

需要在 iPhone 上确认：[真机验收](docs/DEVICE-ACCEPTANCE.md)“长视频拖动与重力感应标志”。

GitHub Actions 上的结果（Xcode 26.6，iOS 26.5 SDK）：
- 0.3.3 原样编译失败：`VideoPlayerScreen.swift` 中“保存此帧”的调用处，类型检查器报 “failed to produce diagnostic for expression”。改为传入显示开关和 `@MainActor` 闭包后通过。
- 模拟器 Debug 构建和 UI 测试编译通过；`testPrismMarkFollowsTilt` 通过，截图显示“关于”页标志随模拟倾斜变化，与网页原型一致。其余 20 多个 UI 测试仍按标识符找不到播放器按钮和新建文件夹输入框，是测试脚本在 iOS 26 上的老问题。
- 提交 `d4fbcba` 的 Release 真机构建通过，生成 `Prism-0.3.3-17-unsigned.ipa`：版本 0.3.3（17），不含测试素材，链接 CoreMotion，调试用的 `-prism-demo-tilt` 未进入 Release，App 代码无警告。


## 0.3.3 之后：MKV/AVI 探测、iOS 26 首页与空媒体库

MKV/AVI 没有缩略图和时长：
- 定位：MPVKit 的构建脚本在 iOS 上传 `-Dlua=disabled`（只有 macOS 用 LuaJIT）。mpv 的 `ytdl` 选项写在 `options.c` 的 `#if HAVE_LUA` 里，iOS 版 libmpv 没有这个选项；0.3.3 安装包的主程序里也找不到同一块里的 `ytdl-format`。`MPVMediaProbe` 设置 `ytdl` 失败后直接返回，所以 AVFoundation 打不开的格式（MKV 全部信息、AVI 的缩略图）都拿不到。
- 验证：在 Linux 上用 libmpv 0.37 写了与 `MPVMediaProbe.probe` 相同流程的 C 程序（同样的选项、事件循环和 `screenshot-to-file`），对 5 个测试视频（MP4、MKV、AVI、竖拍和带旋转的 MOV）都读出时长、尺寸和旋转并写出缩略图；再加入一个不存在的选项，按新逻辑跳过后探测照常完成。
- 新增 UI 测试 `testMatroskaAndAVIRowsShowDurations`。

没有图片编码器（缩略图与“保存当前帧”）：
- 修好 `ytdl` 后，模拟器上 MKV 有了时长和分辨率，缩略图却仍是占位图标。MPVKit 的构建脚本给 FFmpeg 传 `--disable-encoders`，只打开 aac、alac、flac、pcm、movtext、mpeg4、ProRes 和 VideoToolbox 编码器，mpv 又以 `-Djpeg=disabled` 编译；0.3.3 安装包里找不到 PNG 编码器的字符串（`(A)PNG encoder`）。所以 `screenshot-to-file` 写不出任何图片格式，播放器的“保存当前帧”在真机上同样每次失败。
- 改用 `screenshot-raw`。在 Linux 的 libmpv 0.37 上确认它返回 `bgr0` 像素（宽、高、行跨度和数据），旋转已经套用（带旋转的 MOV 得到 180×320），转成图片后颜色正确。新文件 `Playit/Playback/MPVRawFrame.swift` 负责转换和写 PNG，工程已用 `scripts/generate-project.py` 重新生成（33 个 App Swift 文件）。

iOS 26 首页的“+”：
- UI 测试的无障碍树里“+”（`library.import`）就在“选择”右边，截图上却看不到：iOS 26 把两者放进同一块玻璃底板，不画 `.borderedProminent`／`.glassProminent` 的强调色底，深色图形落在深色玻璃上。改为冰蓝色图形后截图可见。

GitHub Actions 上的结果（Xcode 26.6，iOS 26 模拟器）。Apple 芯片的 macOS 机器整天都排不上（GitHub 提示容量不足），改用新增的 `runner` 选项在 `macos-26-intel` 上运行：
- 编译：提交 `4b266ce`（含本节全部 App 代码）模拟器 Debug 构建通过。
- 通过的 UI 测试：`testMatroskaAndAVIRowsShowDurations`、`testSelectionModeSelectsFoldersAndSelectAllDeletesThem`（文件夹多选与全选删除）、`testImportEntryPointsAreNotDuplicated`、`testGlobalMediaFiltersAndSearch`、`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`、`testPrismMarkFollowsTilt`、`testPhotoGridStaysVisibleWhileSelecting`、`testUSBTransferInstructionsAreReachable`。
- 截图（`testCaptureMainScreens`）确认：首页“+”可见，搜索框上方没有空白，MKV／AVI 有缩略图、时长和分辨率，传文件页和“关于”页正常。截图已放进 Figma 文件。
- 打开播放器的用例在 Intel 机器上全部失败：模拟器的 Metal 驱动在 MoltenVK 创建 Vulkan 实例时空指针崩溃（崩溃报告：`MTLSimDriver` → `MVKPhysicalDevice::initMetalFeatures` → `vkCreateInstance` → mpv 的 `vo_thread`），与本次改动无关。播放器相关用例，包括检查“保存当前帧”的 `testCaptureFrameOpensSaveActionsAndReturnsToPausedVideo`，要在 Apple 芯片 Mac 或真机上运行。
- 测试脚本：这个 iOS 26 版本的提示框和对话框把每个按钮列出两次（嵌套），按名称点击会报“匹配到多个元素”，改为点第一个；确认对话框不再显示“取消”按钮，改为点对话框外面取消。
- `testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent` 仍然失败：它把文件移进文件夹后等待“清除搜索”按钮出现，但“所有视频”会继续列出子文件夹里的文件，搜索结果不会变空。这个用例要按现在的行为改写，本轮没有改。

需要在 iPhone 上确认：[真机验收](docs/DEVICE-ACCEPTANCE.md)“0.3.3 之后：MKV/AVI 缩略图与 iOS 26 首页”，以及播放器里“保存当前帧”能存出图片。

## 多语言：17 种语言与 App 内切换

实现：
- `Playit/Resources/Localizable.xcstrings`：360 条文案，源语言简体中文（键就是中文原文），翻译成 English、繁體中文、日本語、한국어、Français、Deutsch、Español、Português (Brasil)、Italiano、Русский、العربية、हिन्दी、Türkçe、Tiếng Việt、ไทย、Bahasa Indonesia。数量相关的文案在英语、德语、法语、西班牙语、意大利语、葡萄牙语、俄语和印地语中用字符串目录的复数形式（俄语分 one／few／many）；阿拉伯语写成“名称：数字”，不必处理六种复数形式；中、日、韩、泰、越、印尼和土耳其语的名词不随数量变化。另有 5 条（“Prism”“Mac”“Windows”、开源组件名、“%lld / %lld”）标为不翻译。`InfoPlist.xcstrings`：本地网络和相册权限说明、文档类型名称。
- Info.plist：`CFBundleLocalizations` 列出 17 种语言；`CFBundleDevelopmentRegion` 改为 `en`，iPhone 语言不在其中时显示英文。工程 `knownRegions` 同步。
- `Playit/App/AppLanguage.swift`（新增）：语言列表；`LanguageSettings` 把选择存成 App 自己的 `AppleLanguages`（即 iOS“设置 → Prism → 语言”）；`Localizer`／`tr()` 处理代码里拼出的文字；`userMessage(for:)` 给媒体库错误；语言选择界面。`Bundle.main` 的查找转到所选语言的 `.lproj`，根视图设置 `locale` 和 `layoutDirection`，语言面板关闭时整个界面按新语言重建。
- 状态、错误、无障碍标签、导入进度和电脑上传网页中由代码拼出的文字改用 `tr()`；`TransferStore` 的状态改为枚举 `TransferStatus`，显示时才取文字，切换语言后不会残留旧语言。上传网页按手机语言生成，并设置 `lang`／`dir`。
- 阿拉伯语从右到左；播放画面区域（视频、进度条、拖动手势、逐帧按钮）固定从左到右。土耳其语、越南语、阿拉伯语、印地语和泰语使用系统字体，界面按所选语言排版（`typesettingLanguage`）。“Wi-Fi”的连字符后加了不可见的连接符，不会断成两行。
- 上传队列的百分比按语言习惯格式化（“50 %”“%50”）。

本地检查（Linux）：
- 新增 `scripts/check-localizations.py`：每条文案 17 种语言齐全、状态为已翻译、占位符与键一致、复数含 other；代码里每段中文（`Text`、`Button`、`tr()` 等）都在目录中。可选 `--stringsdata` 对照 Xcode 编译时提取的键，`--app` 对照打进 App 的各语言文字。负向测试：在代码里加入目录没有的中文、在提取结果里放入缺失的键、在编译产物里改错一条德语，三种都会报错。
- `scripts/validate-project.py`、`scripts/validate-swift-syntax.py`（62 个 Swift 文件）通过；工程重新生成后两个字符串目录作为资源加入。
- 电脑上传网页：用 Python 按 `UploadPage.html()` 的方式，把 English、العربية、Deutsch、日本語、हिन्दी、ไทย、Tiếng Việt、繁體中文 的译文填进网页模板，在 Chromium 中打开并截图。没有遗留的占位符，脚本没有报错，连接状态（“Disconnected”等）和“无法连接手机”提示都是对应语言；阿拉伯语网页整体从右到左（标志、状态、上传区和侧栏、编号列表）。

GitHub Actions（Xcode 26.6，iOS 26 模拟器）。Apple 芯片的机器仍然排不上（排队 12 分钟无人接手），都在 `macos-26-intel` 上运行：
- 编译：提交 `ad00765`、`b822ed8`、`b1759a3`（系统字体与按语言排版）、`ca30537` 的模拟器 Debug 构建通过。
- 新增的构建后检查通过：Xcode 编译时提取的中文键（235 个）全部在字符串目录中；App 包内 17 个 `.lproj` 共 6120 条文字（360 × 17）与目录逐条一致，`InfoPlist.strings` 齐全。第二次起，Xcode 提取的其他键（品牌名、“%lld / %lld”）也都在目录中，用 Xcode 打开工程构建时不会新增待翻译条目。
- `testCaptureLanguages`（第二次运行通过）：用 `-AppleLanguages` 以 English、繁體中文、日本語、Deutsch、Русский、العربية、हिन्दी、ไทย、Tiếng Việt、Türkçe 启动，截取媒体库、传文件和“关于”页。逐张查看：文字都已翻译；阿拉伯语整体镜像（标志、“选择/＋”、搜索框、分段控件、文件行、标签栏、开关和箭头方向）；德语、俄语的长文案换行完整，没有截断；越南语和土耳其语整体是系统字体。截图中发现并已修改：印地语多行说明的上下行符号几乎相碰、泰语和阿拉伯语行距偏紧（改用系统字体并按语言排版）；“Wi-Fi”在土耳其语、泰语、印地语中被拆成“Wi-”和“Fi”两行；按钮标题换行时两个传文件按钮高度不同。泰语的“โ”前面有一段空隙，系统自己绘制的搜索框占位文字也一样，属于 iOS 泰文字体的字形，不是 App 的问题。
- `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`：第一次运行中，在语言列表选 English 后，列表本身立即变成英文（导航栏“Language”，English 行为选中）；点“Done”后标签栏变为“Library”“Transfer”，筛选按钮为“Videos”——确认 App 运行中切换有效。随后的阿拉伯语一行在列表第一屏之外、找不到，测试已改为先滚动。第二次运行在打开语言面板时模拟器卡住（见下）。
- 其他通过的用例：`testBrandMarkOpensAboutAndPhotoViewerOpensFromGrid`、`testImportEntryPointsAreNotDuplicated`、`testMatroskaAndAVIRowsShowDurations`、`testPhotoGridStaysVisibleWhileSelecting`、`testSelectionModeSelectsFoldersAndSelectAllDeletesThem`、`testUSBTransferInstructionsAreReachable`。
- Intel 机器上的模拟器会在弹出提示框、确认框、面板或切换标签时偶尔卡住几十秒到十几分钟（日志：“App event loop idle notification not received”“main thread busy for 30.0s”“Timed out while evaluating UI query”），之后的用例因无法结束 App 而连带失败。加入多语言之前的运行（提交 `f858278`）在删除文件夹的确认框上同样卡住，而同一用例里前面两次弹出的确认框都正常，所以记为测试环境问题；需要在 Apple 芯片 Mac 或真机上确认。第一次运行繁体中文切到“传文件”时卡住，第二次同一步骤正常。打开播放器的用例在 Intel 机器上仍因模拟器 Metal 驱动崩溃无法运行（与上一节相同）。
- 第三次运行（`b1759a3`）：第一个用例启动 App 超时，语言切换用例又在从“+”菜单打开语言面板时卡住（与第二次相同）；`testImportEntryPointsAreNotDuplicated` 通过。“+”菜单里的“新建文件夹”提示框在多次运行中也卡过，所以语言切换用例改为从“关于”页进入语言列表，“+”菜单里的“语言”入口改在建文件夹的辅助函数里检查。第四次运行（`ca30537`）构建和字符串检查通过，但 UI 测试刚开始就被外部取消（不是超时，也不是用例失败），没有测试结果。
- 第五次运行（`caa1d3a`，只跑语言切换和多语言截图）：运行机在构建步骤中失联，45 分钟后作业失败，没有留下日志。因此以下几点还没有在模拟器上看到，需要在 Apple 芯片 Mac 或 iPhone 上确认：阿拉伯语、印地语、泰语改用系统字体后的效果（截图里发现的行距问题是否消失）、“Wi-Fi”不再断行、两个传文件按钮等高；App 内切到阿拉伯语后界面变为从右到左、再选“跟随系统”回到中文；改为从“关于”页进入的语言切换 UI 测试本身。
- Release 构建（“Build installable IPA”，提交 `1031322`，`macos-26-intel`）：生成未签名 IPA（15 MB）；同样的检查确认 Release 版 App 包内 6120 条文字与目录一致、Xcode 提取的 235 个中文键都在目录中。
- 工作流：iOS 作业的超时从 45 分钟改为 75 分钟（Intel 机器构建就要约 20 分钟）；运行 UI 测试前先等模拟器启动完成；新增在 Linux 上运行的 `localizations` 作业。

需要在 iPhone 上确认：[真机验收](docs/DEVICE-ACCEPTANCE.md)“多语言”。

## 配色与质感

改动（详见 [Design/color-system.md](Design/color-system.md)）：
- 颜色资源：12 个 color set 改为新数值，新增 `AccentDeep`（主要按钮渐变下端）和 `Hairline`（8% 白色边线）。用 OKLCH 设计并计算对比度：三级文字在 Background、Surface 上都高于 WCAG AA 4.5:1，强调色上的文字 11.6:1。
- `Theme`：新增 `surfaceCard()`、`surfaceRow()`、`glass()`／`GlassBackground`、`accentFill()`／`AccentFillBackground`、`PrimaryButtonStyle`、`SecondaryButtonStyle`、`Theme.scrimTop`／`scrimBottom`。播放器、图片浏览器里原来十几处 `.black.opacity(…)`、`.white.opacity(…)` 控件背景都改用这些材质。
- 媒体库：元数据、计数和每行的“···”降为三级文字；分隔线改为细线并从文字处开始；缩略图 10 pt 连续圆角加细边；时长标签变轻；分段控件的选中项改为最亮的中性色，轨道为 Surface；计数和文件夹说明不再显示为零的部分（新增 3 条文案，17 种语言；去掉 2 条合并的文案）。
- 设计过程：先用 HTML 按当前和新方案画出媒体库、传文件和播放器三屏的对比图（Playwright 渲染），确认方向后再改 App。电脑上传网页同步换色，Chromium 渲染检查通过。

GitHub Actions（`macos-26-intel`，iOS 26 模拟器，提交 `90fac69`）：
- 构建通过（新的泛型材质视图、按钮样式都能编译），字符串检查通过（Xcode 提取的 235 个中文键都在目录中，App 包内 6120 条文字一致）。
- `testCaptureLanguages` 通过（10 种语言）。对比改色前后的截图：底色更深、缩略图边缘清楚、元数据和未选中的分段降了一级、分段控件选中项明显。印地语、泰语、阿拉伯语改用系统字体后，传文件页多行说明的行距正常，上下行符号不再相碰，泰语“โ”前的空隙也消失；“Wi-Fi”在这三种语言中都没有被拆开——上一节列为待确认的几项在这里得到确认。
- 改回后（提交 `159f624`）的截图：媒体库、传文件的导航栏与内容同为底色，没有分界。
- 截图里个别视频行有时缺时长和分辨率（某次是 MOV、MP4、AVI 缺，另一次只有 MKV 缺）：这些信息在后台分批读取，截图在列表出现约 1.5 秒后拍下，Intel 模拟器上读取有快有慢。两次运行之间没有改动读取元数据的代码，缩略图都已显示。
- 截图发现：导航栏的“顶部光晕”没有按渐变绘制——iOS 只取了工具栏背景渐变的第一个颜色，导航栏成了一条 #171C25 的纯色带，下面直接接 #08090C 的内容，分界明显。已改回 Background，光晕只保留在网页上。
- `testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`：从“关于 → 语言”选 English，语言列表立即变成英文并勾选 English；返回、关闭“关于”后标签栏变为“Library”“Transfer”——App 内切换（英文）在模拟器上通过。接着选阿拉伯语时，5 秒内没有出现标题为“اللغة”的语言列表。先把布局方向改为在关闭面板、重建界面时才翻转（与 UIKit 导航栏、标签栏同时），避免面板中途变成从右到左；再次运行仍失败。随后让测试在失败时保存截图和界面元素树：语言列表其实一直开着，阿拉伯语已勾选，各行副标题和底部说明都已是阿拉伯语，只有导航栏标题还停在“Language”——导航栏拿到的是本地化键，界面语言变化时键本身不变，UIKit 导航栏没有被告知更新。已改为向“关于”和语言面板的导航栏标题、“完成”按钮传入翻译后的字符串，语言一变字符串就变。修改后（提交 `159f624`）该用例通过：简体中文 → English → العربية → 跟随系统，每一步语言列表都留在原处、标题随即变为对应语言；关闭“关于”后，阿拉伯语下的媒体库连同 UIKit 的导航栏、标签栏整体变为从右到左，选“跟随系统”后回到简体中文。在这台 Intel 模拟器上，选阿拉伯语后 App 约 20 秒才空闲下来（全部文字换成系统字体并重新排版），需要在真机上看是否有明显停顿。
- `testCaptureMainScreens` 截到媒体库三个分类、传文件和“关于”页；打开播放器的部分仍因 Intel 模拟器的 Metal 驱动崩溃无法运行，播放器上的磨砂控件需要在 Apple 芯片 Mac 或 iPhone 上查看。

## 看清与清晰放大

改动：
- 放大上限 4 → 8 倍（`VideoZoomState.maximumScale`）。暂停且放大时，取这一帧的原始分辨率画面（mpv `screenshot-raw`，超过 4096 像素先缩小），把屏幕上可见的那一块用 Core Image 的 Lanczos 重新绘制成屏幕分辨率，盖在视频上；手指移动时显示随缩放移动的整帧静态画面，停下约 0.12 秒后换成清晰的局部画面。之前放大是把已渲染的画面整体拉大（双线性插值）。
- 看清：暂停时由 `InspectionRenderer` 按 `ClearViewTuning`（根据亮度直方图选色阶、gamma 和暗部提亮量）依次做降噪、色阶、gamma、阴影/高光、局部对比、亮度锐化；播放时用 mpv 的 gamma 18、对比度 8、亮度 3 和 deband。开关存在 `UserDefaults`（`player.clearView`），跨视频、跨启动保持。保存当前帧仍用原来的 `screenshot-raw video`，不受影响。
- 新增 6 条文案并修改“双指捏合”说明（8 倍、暂停时重新绘制），17 种语言；手势说明新增“看清”一项。

检查：
- PlayitCore 单元测试（GitHub Actions Linux，Swift 6.0）：183 个测试，1 个跳过（与之前相同），0 失败；其中新增 `ClearViewTuningTests` 8 个（夜景、逆光、正常、偏亮、雾蒙、全黑、空直方图、负计数）、`InspectionCropTests` 5 个（完整画面、居中 4 倍、平移到边、输出尺寸上限、画面在视图外），以及 8 倍上限。提交前用 Python 按同样算法核对了这些用例的预期值。
- 字符串检查：367 条文案 17 种语言齐全，代码里的中文都在目录中。
- Apple 芯片运行机仍然排不上（排队 14 分钟无人接手），播放器里的看清和清晰放大没能在模拟器上运行，需要在 iPhone 上按 [真机验收](docs/DEVICE-ACCEPTANCE.md)“看清与清晰放大”检查。新增的 UI 测试 `testClearViewStaysOnUntilTurnedOff`（开启后逐帧、切到下一个视频仍开着，再点关闭）需要在 Apple 芯片 Mac 上运行。

后续修正（提交 `276842b`、`6be3385`）：
- 看清开着时保存当前帧：mpv 的 `screenshot-raw video` 会带上播放时的 gamma、对比度和去色带调整，所以保存前暂时关掉这些调整，保存完再打开；这段时间清晰的静态画面盖在视频上，屏幕上看不出变化。静态画面还没出来时，先等它（最多 1 秒）再保存。
- 长按逐帧时不再停在某一张清晰画面上：两次逐帧间隔不到 0.35 秒时不生成清晰画面，松手后再生成；每张清晰画面按发出请求时的帧时间标注，不会把上一帧的画面当成当前帧。
- 先把解码出的画面转成 CGImage 再做看清处理（`6be3385` 修正了 `276842b` 的一处编译错误）。
- GitHub Actions（`macos-26-intel`，Xcode 26.6）：`9085357` 和 `6be3385` 构建成功，UI 测试 `testUSBTransferInstructionsAreReachable` 通过。打开播放器的用例仍因 Intel 模拟器的 Metal 驱动崩溃无法运行。

## 帧号、步长与精细拖动

改动：
- 帧号：PlayitCore 新增 `FrameNumbering`。帧号 = ⌊时间 × 帧率 − 相位 + 0.5⌋ + 1。相位取自第一次显示的帧，范围 −0.2～0.8 个帧间隔（偏早不到 0.2 个间隔的时间戳算下一帧）；之后任何一帧离这个网格超过 0.2 个帧间隔，就把帧号标为“约”。帧率是容器报告的平均帧率（mpv `container-fps`），不在 1～1000 之间视为未知，此时不显示帧号和步长按钮。
- 只用屏幕上实际显示的帧学习：引擎新增 `frameShown` 事件，只在暂停或逐帧时、而且不在 mpv 定位途中（从 SEEK 事件到 PLAYBACK_RESTART）发出；定位完成时，在开始下一次定位之前读取时间。原因是 mpv 定位期间的 `time-pos` 是目标时间（`get_current_time` 返回 `last_seek_pts`），拖动和跳转的目标都不在帧网格上，会被误判为变帧率。文件最后 1.5 帧以内也不计入：视频轨先结束时，mpv 报告的是音频的时间。
- 步长：`PlaybackController.frameStepSize`（1、5、10、30，存在 `UserDefaults` 的 `player.frameStepSize`）。多帧跳转由 `MPVEngine.stepFrames` 精确定位到 `FrameNumbering.seekTarget`：该帧预计位置之前半个帧间隔再加 5 毫秒。按 mpv 精确定位的规则（显示时间不早于目标前 5 毫秒的第一帧），会落在这一帧上，时间戳取整到毫秒或略早时也一样；终点限制在第一帧和最后一帧之间。跳转解码期间再按无效，长按不会堆积。单帧仍用 mpv 的 `frame-step`／`frame-back-step`。
- 精细拖动：PlayitCore 新增 `FineScrubbing`，`PrecisionTimeline` 用它把手指位置换算成时间。在进度条上按绝对位置；手指离进度条中线 48、96、144 点时依次变为 ½、¼、⅛。换档时以当前位置为起点改成相对移动，所以位置不跳；降档有 8 点回差；拖到头尾后以边界为新起点。
- 文案：新增 8 条、改写 3 条（手势说明的“逐帧”和“时间轴”），17 种语言；俄语、阿拉伯语按各自的复数规则给出每种形式。

检查：
- PlayitCore 单元测试（GitHub Actions Linux，Swift 6.0.3，提交 `f9f220b`）：200 个测试，1 个跳过（与之前相同），0 失败。
  - 新增 `FrameNumberingTests` 10 个：恒定 25 帧/秒；29.97 帧/秒、毫秒时间戳连续一小时（108000 帧）帧号不漂移；60 帧/秒、时间戳截断到毫秒；音轨先开始（相位 0.639）；变帧率标“约”；标称帧率错误（标 25、实为 30）；无效时间；跳转目标在 24、29.97、30、60、240 帧/秒和四种相位下都按 mpv 的规则落在目标帧；开头之前的目标。
  - 新增 `FineScrubbingTests` 7 个：绝对位置；½→¼→⅛ 不跳；回到全速不跳；回差；快速上移直接到 ⅛；在边界反向立即移动；无效输入。
  - 提交前用 Python 按同样算法核对了预期值。
- 字符串检查：375 条文案 17 种语言齐全，代码里的中文都在目录中。
- iOS（GitHub Actions `macos-26-intel`，Xcode 26.6，提交 `f9f220b`）：模拟器 Debug 构建通过，构建后的字符串检查通过。这次运行没有只选不打开播放器的用例，32 个 UI 测试全部运行了：9 个通过，包括 `testUSBTransferInstructionsAreReachable`、`testLanguagePickerSwitchesInterfaceAndFollowsSystemAgain`、`testCaptureLanguages`、`testSelectionModeSelectsFoldersAndSelectAllDeletesThem`；20 个打开播放器的用例失败。结果包里 App 的崩溃报告全部是上面记录过的 Intel 模拟器 Metal 驱动崩溃（`MTLSimDriver` → `MVKPhysicalDevice::initMetalFeatures` → `vkCreateInstance` → mpv 的 `vo_thread`），另有一份是模拟器系统进程 `searchd` 的崩溃，没有一份出在本次改动的代码里。其余 3 个失败是已知的环境或用例问题：`testDeletingLastVideoAutomaticallyRemovesFolderAndReturnsToParent`（见上，用例待改写）、`testEmptyFolderDeletionCanBeCancelledAndConfirmed` 卡在确认框上、`testPrismMarkFollowsTilt` 打开“关于”时卡住（在 `4b266ce` 上通过），卡住后下一个用例无法结束 App，一并失败。
- 播放器里的帧号、跳转落点、长按和精细拖动的手感需要在 iPhone 上按 [真机验收](docs/DEVICE-ACCEPTANCE.md)“帧号、步长与精细拖动”检查；验收步骤里给出了生成帧计数测试视频的 FFmpeg 命令。

