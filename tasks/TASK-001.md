status: done

# TASK-001 工程骨架 + 液态玻璃统一收件箱（假数据）

## 要做什么
1. 新建 `project.yml`（XcodeGen）：
   - 工程名 `MailApp`，target `MailApp`，iOS 应用，deploymentTarget **iOS 18.0**（2026-12-06 改，原为 26.0），Swift 6。
   - bundle id `com.z1859741z.mailapp`，显示名「邮箱」。
   - 不加任何第三方依赖。
   - 生成后的工程必须能被 `.github/workflows/build.yml` 里的命令编译（scheme 名 `MailApp`）。
2. 按 ARCHITECTURE.md 的目录建好文件夹和以下代码：
   - `Core/Models`：`Account`（id、显示名、邮箱地址、类型 qq/gmail/outlook、颜色）、`MailMessage`（id、accountId、发件人名/地址、主题、摘要、正文纯文本、日期、已读、星标）。先用普通 struct，SwiftData 留到后面任务。
   - `Core/Mail/MailProvider.swift`：协议，至少有 `fetchInbox() async throws -> [MailMessage]`、`fetchBody(id:) async throws -> String`。
   - `Core/Mail/MockMailProvider.swift`：返回 3 个假账号（QQ、Gmail、Outlook 各一）共约 20 封中英日混合假邮件，日期分布在最近 7 天。
3. UI（全部系统原生组件；iOS 26 液态玻璃按 ARCHITECTURE.md 用 `#available` 包住并回退到 material）：
   - 统一收件箱：`NavigationStack` + `List`，按日期倒序；每行显示账号色点、发件人、主题、摘要、时间，未读加粗。
   - 顶部 toolbar：账号筛选（全部 / 每个账号），搜索框（`.searchable`，只本地过滤主题/发件人）。
   - 底部：`TabView`（收件箱、已发送占位、设置占位），系统原生 Tab 栏。
   - 右下角写信按钮在 iOS 26 用 `.buttonStyle(.glass)`、iOS 18–25 回退 `.borderedProminent`，点开空白写信页占位。
   - 点邮件进详情页：显示发件人、主题、时间、正文。
4. 详情页翻译（真实功能，不是占位）：
   - toolbar 一个「翻译」按钮，用 Apple Translation 框架把正文翻成简体中文显示在原文下方；再点收起。
   - 用 `.translationTask` + `TranslationSession.Configuration`，源语言自动识别。
   - 正文本身是中文时按钮置灰。

## 不要做
- 不接任何真实邮箱、不写网络代码、不加第三方库。
- 不提交 `.xcodeproj`（加进 `.gitignore`）。
- 不改 `.github/`、`ARCHITECTURE.md`、`README.md`。

## 验收标准
- PR 的 build 工作流通过。
- 汇报写清：新增文件列表；哪些已由编译验证；真机未验证。

## 汇报

新增文件列表：
- `project.yml`（XcodeGen：工程名 MailApp，target MailApp，iOS 应用，deploymentTarget iOS 26.0，Swift 6，bundle id com.z1859741z.mailapp，显示名「邮箱」，无第三方依赖，scheme 名 MailApp）
- `App/MailAppApp.swift`（@main 入口；RootView：底部 TabView 收件箱 / 已发送占位 / 设置占位，iOS 26 原生 Tab 栏）
- `Core/Models/Account.swift`（Account：id、显示名、邮箱地址、类型 qq/gmail/outlook、颜色）
- `Core/Models/MailMessage.swift`（MailMessage：id、accountId、发件人、主题、摘要、正文、日期、已读、星标）
- `Core/Mail/MailProvider.swift`（协议：fetchInbox() async throws -> [MailMessage]、fetchBody(id:) async throws -> String）
- `Core/Mail/MockMailProvider.swift`（3 个假账号 QQ/Gmail/Outlook 各一，共 20 封中英日混合假邮件，日期在最近 7 天）
- `Features/Inbox/InboxView.swift`（统一收件箱：NavigationStack + List 按日期倒序，每行账号色点、发件人、主题、摘要、时间，未读加粗；顶部 toolbar 账号筛选 + .searchable 本地过滤主题/发件人；右下角写信按钮 .buttonStyle(.glass)，点开空白写信页）
- `Features/Message/MessageDetailView.swift`（详情页：发件人、主题、时间、正文；翻译真实功能：.translationTask + TranslationSession.Configuration，源语言自动识别，正文翻成简体中文显示在原文下方，再点收起，正文是中文时按钮置灰）
- `Features/Compose/ComposeView.swift`（空白写信页占位）

哪些已由编译验证：以上 9 个新增文件全部参与编译，PR 的 build 工作流（macOS，XcodeGen 生成工程 + xcodebuild 模拟器编译，不签名、不出包）已通过。

编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47654784049

真机未验证：本机是 Linux，没有 Xcode，本地无法编译和跑真机；翻译功能（Apple Translation 框架设备端翻译、中文置灰、收起）和液态玻璃界面都只在编译层面验证过，没在真机上点过。

修了两次才通过（都在 MessageDetailView.swift 的 Swift 6 严格并发问题上）：
1. 第一次编译失败：TranslationSession 放 @State 里再传进 Task，报 sending data races。改成 @unchecked Sendable 的 holder 中转，仍失败。
2. 第二次编译失败：同上。改成 Task.detached 里用 holder 的 session 翻译，UI 更新用 MainActor.run 回主线程，通过。

不确定的地方问 Hark：翻译按钮在 session 还没建好时是置灰的，真机上 .translationTask 的 session 建立时机是否够快、会不会让用户点翻译时一直是灰的，请 Hark 真机验收时看一眼。
