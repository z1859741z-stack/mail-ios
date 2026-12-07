status: review

# TASK-035 图片缓存：磁盘缓存 + 降采样 + 内存警告清理

背景：ARCHITECTURE.md「性能与同步」要求图片异步加载、内存 + 磁盘缓存、降采样到显示尺寸、收到内存警告清内存缓存、磁盘缓存设上限并定期清理。现在 `Core/UI/ImageLoader.swift` 只有内存缓存（NSCache，200 张 / 50MB），没有磁盘缓存、没有降采样、没有内存警告清理，头像与正文图片每次冷启动都要重新下载。

## 要做

1. `ImageLoader` 加磁盘缓存（App 沙盒 Caches 目录，按 URL 哈希存文件，只存图片数据，不含凭据）：先读内存、再读磁盘、都没有才下载，下载完同时写两份。
2. 降采样到显示尺寸再进缓存（按调用方传的目标尺寸算，不要原图进内存）。
3. 磁盘缓存设上限（例如 200MB）+ 定期清理（启动时或超限时按最久未用删到上限内）。
4. 收到内存警告（`UIApplication.didReceiveMemoryWarningNotification`）清内存缓存，磁盘不动。
5. CI 绿，不加依赖；凭据只走 Keychain。

## 验收

- 冷启动后头像/正文图片不重新下载（断网也能显示已看过的图片）。
- 磁盘缓存不超过上限，超了自动清理旧文件。
- 内存警告后不崩，图片可重新加载。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（磁盘上限取多少、清理策略）。

## 汇报

给 Hark：
- 本任务核查发现磁盘缓存、降采样、200MB 上限、内存警告清理在 TASK-016 已有；本 PR 只补两个缺口（见下）。磁盘上限 200MB 沿用 TASK-016 的值，请确认要不要改。
- 正文图片不走 ImageLoader：WKWebView 直接加载，走 WebKit 自带缓存，App 不控大小和清理策略。如需统一走 ImageLoader 磁盘缓存，要加 WKURLSchemeHandler 拦截——请定要不要另起任务。
- 附件分享入口已起草 TASK-042（Quick Look 打不开的格式也能存/发）。

改了哪些文件：
- `Core/UI/ImageLoader.swift`：启动时也修剪一次磁盘缓存（之前只在写入时修剪，长期不写就一直超限）；内存缓存按解码字节数计 cost（之前 `setObject` 没传 cost，50MB 上限不生效，只剩 200 张的数量上限）。
- `tasks/TASK-042.md`：新起草，`status: todo`（附件分享/保存入口）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47742472563/job/146372154990 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 核查时排除了一个疑似 bug：`addObserver(forName:object:queue:using:)` 的返回值被丢掉——查了 Apple 官方文档，通知中心会强持有这个返回值直到移除注册，所以内存警告观察者不会失效，没改这处。
- 自查 REGRESSIONS.md（R1–R10）：只动图片加载器，没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；演示模式下头像不发起网络请求（SenderAvatarView 里 guard 了 demoMode）。

未验证（须真机）：
- 冷启动后头像不断网也能显示（磁盘缓存命中）、磁盘超 200MB 后自动清旧文件、内存警告后图片可重新加载。
- 修过一次 CI 红：actor 的 init 里不能调 actor 隔离的方法，`pruneDiskIfNeeded` 改成 `nonisolated`（它只读 let 常量和 FileManager）。
