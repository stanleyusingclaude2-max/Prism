# 上架 App Store 清单

## 代码里已经完成

- 出口合规：Info.plist 声明 `ITSAppUsesNonExemptEncryption = NO`，上传时不再询问加密问题。MPVKit 随包带有 OpenSSL（Libssl、Libcrypto）和 GnuTLS，供 FFmpeg 访问网络地址；Prism 只打开本机文件，不会调用这些加密功能，所以声明“不使用加密”是合理的。以后如果加入在线播放，需要重新回答这个问题。
- 隐私清单 `PrivacyInfo.xcprivacy`：不追踪、不收集数据；声明了 UserDefaults、文件时间戳、磁盘空间和系统开机时间四类 API 的使用理由。
- 语言：App 内置 17 种语言（`CFBundleLocalizations`），iPhone 的语言不在其中时回退到英文（`CFBundleDevelopmentRegion = en`）。本地网络和相册权限说明在 `InfoPlist.xcstrings` 里逐语言翻译。App Store 会按安装包列出这些语言。
- “关于”页：版本、反馈邮箱 s7anleyzn@gmail.com、技术支持和隐私政策链接、第三方组件说明和六页许可全文。
- 网页：`docs/privacy.html`（隐私政策）、`docs/support.html`（技术支持），由 GitHub Pages 发布。
- 测试素材只打包进 Debug 构建，Archive 出的 Release 版本不包含。
- 设备：只支持 iPhone（`TARGETED_DEVICE_FAMILY = 1`）。以后可以在更新里加上 iPad；反过来，[更新不能去掉已经支持的设备](https://developer.apple.com/library/archive/qa/qa1623/_index.html)（Apple 的旧文档，已不再更新）。

## 上传前（在 Mac 上）

1. 用 Xcode 26 或更新版本打开 `Prism.xcodeproj`，在 Signing & Capabilities 里选择你的开发者团队。Apple 从 2026 年 4 月 28 日起只接受用 iOS 26 或更新的 SDK 构建的 App，[2027 年 4 月起要求 iOS 27 SDK](https://developer.apple.com/cn/app-store/submitting/)，也就是 Xcode 27。要让 iPhone Duo 展开后铺满内屏，需要用 [Xcode 27.1 或更新版本](https://developer.apple.com/cn/iphone-duo/prepare/)构建；用较早的版本构建也能运行，四周或右边会空出一块。工程已经满足 iOS 27 SDK 新增的两条要求：Info.plist 有启动画面（`UILaunchScreen`），App 采用场景生命周期。
2. Bundle Identifier 现在是 `com.playit.app`，很可能已被占用，改成自己的（例如 `com.你的名字.prism`）。上架后不能再改。改的时候同时修改 `scripts/generate-project.py` 里的 `PRODUCT_BUNDLE_IDENTIFIER`，否则下次重新生成工程会被改回去。
3. 编译并运行测试：
   ```sh
   swift test --package-path Packages/PlayitCore
   swift test --package-path Packages/PlayitTransferCore
   xcodebuild test -project Prism.xcodeproj -scheme Prism \
     -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO
   ```
4. 按 [DEVICE-ACCEPTANCE.md](DEVICE-ACCEPTANCE.md) 做真机验收。译文由 AI 翻译，建议请母语者通读 App 和上传网页，尤其是阿拉伯语、印地语和泰语。
5. 完成 [LGPL-RELEASE-CHECKLIST.md](LGPL-RELEASE-CHECKLIST.md) 的第 3、4 步：保存对应源码和重新链接材料。第 1、2 步（核对组件、App 内的许可）在 1.0 里已经完成。
6. 版本号：`MARKETING_VERSION` 和 `CURRENT_PROJECT_VERSION`（Build）写在 `scripts/generate-project.py` 里，App 和 UI 测试各一处，当前值见 README 开头。每次上传的 Build 号必须比上一次大；改完运行 `python3 scripts/generate-project.py` 重新生成工程，并改掉 README 和 `开始使用.md` 里的版本号（`scripts/validate-project.py` 会核对）。
7. Product → Archive，然后在 Organizer 里 Distribute App → App Store Connect。

## App Store Connect 里要填的

- App 名称：“Prism”大概率已被占用，可以用“Prism 视频播放器”之类；桌面上的名字仍是 Prism。
- 主要语言：简体中文。可以为其他语言另外填写名称、描述、关键词和截图（App Store Connect → 版本页面右上角的语言菜单）；没填的语言显示主要语言的内容。
- 截图：[Apple 现在的要求](https://developer.apple.com/cn/help/app-store-connect/reference/app-information/screenshot-specifications/)是 iPhone 至少一张灵动岛中等屏幕的截图（例如 iPhone 17 Pro，1206×2622）；只支持 iPhone，不需要 iPad 的截图。用 iOS 27.1 或更新的 SDK 构建的 App，2027 年 4 月起还必须有 iPhone Duo 的截图：外屏 1398×2034，内屏 2007×2853。交了 Duo 的截图以后，产品页会显示这个 App 适配 iPhone Duo 的标记。
- 技术支持网址：https://stanleyusingclaude2-max.github.io/Prism/support.html
- 隐私政策网址：https://stanleyusingclaude2-max.github.io/Prism/privacy.html
- App 隐私：选择“不收集数据”，与隐私清单一致。
- 年龄分级：按问卷如实填写。2026 年 11 月 16 日起[问卷多了两项](https://developer.apple.com/cn/news/?id=yxkh08us)：与他人共享所在位置、约会与交友，Prism 都没有。所有 App 须在 2027 年 1 月 12 日前填好。
- 辅助功能信息标签（Accessibility Nutrition Labels）：产品页上会列出 App 支持哪些辅助功能，在 App Store Connect 里为 iPhone 填写。[现在自愿填写](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels)，Apple 说以后会成为提交的条件，日期还没有公布；不填时产品页会写明还没有说明。常用的操作都能在这项功能下完成才可以勾选，按目前的检查：
  - 可以勾：“深色界面”（App 始终是深色，包括启动画面）、“不只依靠颜色区分”（选中的项目有勾或图标）、“足够的对比度”（App 自己的文字和底色至少 4.8:1，Apple 的标准是 4.5:1；搜索框里的提示文字由系统绘制，要淡一些）、“减弱动态效果”（开启后标志不再随手机晃动，控件不再淡入淡出）。
  - 在真机上走一遍再决定：“较大文字”（模拟器上看过最大一档，见验证记录）、“VoiceOver”和“语音控制”（打开、播放、逐帧、保存原帧、删除、传文件和设置都要能完成）。
  - 不要勾：“字幕”（能读内嵌和外挂字幕，但媒体库里看不出哪些视频带字幕，这是 Apple 的一项要求）和“口述影像”。
- 欧盟“交易商”（trader）声明：第一次提交新 App 时，App Store Connect 会问你是不是[《数字服务法》所说的交易商](https://developer.apple.com/cn/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)。选“是”的话，地址、电话和邮箱会公开显示在欧盟的产品页上。是否属于交易商由你自己判断，Apple 不代为认定。
- 审核备注：审核员手机里没有视频，写明测试方法，例如“在‘传文件’页开启 Wi-Fi 传输，用同一网络的电脑浏览器上传视频；或从‘文件’App 导入。本地网络权限只用于局域网内接收文件。”
- iPad：只支持 iPhone 的 App 也能装在 iPad 上，以 iPhone 的样子显示；用 Xcode 27 构建时，在 iPadOS 27 上是一个可以调整大小的窗口，Prism 已经给系统放在窗口角上的按钮让了位。[审核指南 2.4.1](https://developer.apple.com/cn/app-store/review/guidelines/) 要求它们尽可能在 iPad 上也能运行，审核时可能会在 iPad 上打开。
- 其他设备：不改设置的话，iPhone App 也会出现在 [Apple Vision Pro](https://developer.apple.com/cn/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-apple-vision-pro/) 和 [Apple 芯片的 Mac](https://developer.apple.com/cn/help/app-store-connect/manage-your-apps-availability/manage-availability-of-iphone-and-ipad-apps-on-macs-with-apple-silicon/) 的 App Store 里。Prism 没有在这两种设备上试过，建议都去掉：App 页面左侧点“价格与销售范围”，取消勾选“在 Apple Vision Pro 上提供此 App”，以及“搭载 Apple 芯片的 Mac 上的可用性”下面的“提供此 App”，再点右上方的“保存”。

## 上传之后

- 留意 Apple 发来的邮件。如果出现 **ITMS-91053（Missing API declaration）** 且点名 `Frameworks/` 下的文件（MPVKit 的 libmpv、FFmpeg 等），说明这些框架本身缺少隐私清单。App 自己的清单已经声明了相关类别；遇到这种邮件时，把邮件全文保存下来再处理。
- 在 App Store 的产品页确认“语言”一栏列出 17 种语言。

## 中国大陆地区

在中国大陆 App Store 分发的 App 通常需要在 App Store Connect 填写 ICP 备案号。Prism 不连接互联网，只在局域网内接收文件，是否必须备案请以 Apple 和工信部当前的要求为准。暂时不处理的话，可以在“价格与销售范围”里先不勾选中国大陆。
