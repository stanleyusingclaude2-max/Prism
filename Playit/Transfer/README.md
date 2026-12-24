# Wi-Fi 接收模块

`TransferStore` 是主线程 ObservableObject，初始化时传入媒体根目录和导入完成后的刷新回调：

```swift
TransferStore(rootURL: mediaRootURL) {
    library.reload()
}
```

- `start()` / `stop()` 开关服务；`isRunning` 在启动中也为 true。
- `address: String?` 仅在监听就绪后提供 `http://IP:端口/`，优先使用 8080 端口，被其他 App 占用时由系统分配。浏览器访问后跳转到当前 8 位小写十六进制会话码（32 位随机数）的页面；复制地址时保留 `http://` 和端口。
- `status`（`TransferStatus`，显示时按 App 当前语言取文字）、`errorMessage` 用于用户反馈；后者可赋值为 nil 清除。
- `uploads: [TransferUpload]` 包含 `id`、`name`、`receivedBytes`、`totalBytes`、`progress`、`state` 和 `errorMessage`。
- `TransferUpload.State` 是 `.receiving`、`.completed`、`.failed`。
- `freeBytes` 可读，读不到时为 nil；`refreshCapacity()` 在后台线程重新读取。数值来自 `StorageCapacity`（PlayitCore），包含系统可以自动腾出的空间，网页显示和放不放得下的判断都用它。

App 需在 Info.plist 设置 `NSLocalNetworkUsageDescription`。服务只在前台运行，进入后台时停止并清理未完成文件。App 可在 `isRunning` 时设置 `UIApplication.shared.isIdleTimerDisabled`，关闭后恢复。无需后台模式或 Bonjour 服务声明。

监听进入 `.waiting` 时保留接收器，隐藏尚不可用的地址并显示网络／本地网络权限提示。网络监视器的首次不可用快照不立即取消服务；已经建立的 Wi-Fi 断开或地址改变后停止接收。接收事件由串行队列按顺序交给主线程，并使用会话代次隔离已关闭接收器的回调。

浏览器页面由 `UploadPage.html()` 生成，按 App 当前语言填入文字，不依赖外部脚本、字体服务或 CDN。英文与数字使用 App 随包的 D-DIN Regular/Bold，中文回退系统无衬线字体；字体由当前接收会话的固定同源路由提供，强调色和 App 一致（`#9ED8FA`）。每次使用原始 `File` 对象发送一个文件，通过 XHR 显示真实进度，文件串行排队，支持拖放、批量选择、取消和失败重试。

文件夹可以拖进网页（`webkitGetAsEntry`），也可以点「选择文件夹」（`webkitdirectory`；浏览器没有这个功能时不显示按钮）。网页把里面的视频和图片一个个发送，每个都带上所在文件夹的路径，按文件夹、再按名称排好顺序，名称里的数字按大小排。以点开头的文件和文件夹、`Thumbs.db`、`desktop.ini` 直接跳过；其他格式也跳过，并在列表上方写明跳过了几个。单独选的文件格式不支持时，仍在自己的那一行说明。

## 协议与限制

- `GET` / `HEAD /` 和 `/<token>`：302 跳转到 `/<token>/`，避免漏输会话路径或末尾斜杠导致 404；跳转仍受 Host、会话有效期及 Origin 校验。
- `GET /<token>/`：网页；`GET /<token>/status`：可用空间和会话到期时间；带 `X-Prism-Upload-ID` 时另返回该任务已保存的文件（和上传成功时的 `filename` 一样），带 `X-Prism-File-Size` 时另返回 `fits`，即这么大的文件现在放不放得下；带 `X-Prism-Upload-Target`（和上传时一样的地址，含文件名和文件夹）时，手机不能用这个名称就另返回 `refusal`，写明原因。网页在发送每个文件前先问一次：文件已经在路上时，拒绝的回答可能丢失，网页会当成连接中断，后面的文件都跟着停下。
- `GET` / `HEAD /<token>/fonts/D-DIN.otf` 和 `/<token>/fonts/D-DIN-Bold.otf`：仅提供这两个固定 Bundle 字体，响应类型为 `font/otf`。字体请求同样受 Host、会话有效期及 Origin 校验；CSP 仅允许同源字体，不接受任意资源路径。
- `POST /<token>/upload?name=<URL编码文件名>&folder=<URL编码的文件夹路径>`：`Content-Type: application/octet-stream`、`X-Playit-Upload: 1` 和明确的 Content-Length。浏览器自动发送同源 Origin。`folder` 可以省略，省略时存在媒体库的根目录；写法是 `旅行/第 1 天`，从媒体库的根目录算起，每一级都按文件名的规则检查，所以空的一级、`..`、隐藏文件夹和反斜杠都会被拒绝。
- 文件夹在第一个文件收完、要放进去的时候才建，传输失败不会留下空文件夹；已经有同名的文件夹时直接放进去。路径上有同名的文件或符号链接时不保存，返回错误。
- 拒绝时返回错误状态和 JSON `{message}`，然后把对方还在发的内容收完、丢掉，等对方挂断，最多 10 秒。立刻挂断的话，对方还没读到的回答会被系统丢掉（[RFC 9112 第 9.6 节](https://www.rfc-editor.org/rfc/rfc9112.html#section-9.6)）。
- 成功返回 201 JSON `{message, filename}`，`filename` 是从媒体库根目录算起的路径；同名文件自动加序号（从 (2) 开始，和媒体库的其他导入一样），不覆盖现有文件。名称超过文件系统的上限时从末尾截短，保留编号和扩展名。
- 文件写入隐藏目录 `.playit-incoming` 的临时文件，按 64 KiB 上限的接收块流式写盘，完成后同卷原子移动到媒体根目录。中断、超时、后台和关闭均清理当前临时文件。
- 最多 8 个连接、2 个接收文件；空闲连接 45 秒超时；接收会话 1 小时到期。到期时隐藏地址并停止接收新请求，允许正在传输的文件完成。最后一个上传响应发出后自动关闭开关，释放传输期间的防锁屏状态。
- 限定常见视频和图片扩展名，拒绝路径、隐藏文件和控制字符，接受含组合表情、零宽连接符或冒号的名称；精确匹配 Host、会话路径、Origin、自定义上传头。关闭 CORS，不提供任意文件浏览或下载。
- 预留 8 MiB 空间，并扣除其他接收任务尚未写入的预留量。写盘仍可能因系统其他活动失败，此时清理临时文件并返回可重试的错误。
- 此版本失败重试从头上传，不支持断点续传。页面中的“上传至 100%”与服务器保存完成分开显示。

## 已验证与待验证

纯 Foundation 协议核心位于 `Packages/PlayitTransferCore`。GitHub Actions 在 Linux 和 macOS 上运行它的单元测试，覆盖空闲和传输中的到期处理、短会话码格式、精确会话匹配、根地址重定向、网页／状态／字体路径、无会话上传拒绝、启动时网络快照、已建立网络丢失、每字节拆包、header/body 边界、大小限制、重复头、长度歧义、Origin、文件名和文件夹路径越界。

App 部分由 GitHub Actions 用 Xcode 编译；网页内嵌的 JavaScript 通过 Node 语法检查，上传队列的断线、重试和取消，以及拖入和选择文件夹，由 `scripts/test-upload-page.cjs` 测试。真实 Wi-Fi 下的大文件传输仍须在设备上验证。
