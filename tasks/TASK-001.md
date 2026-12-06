status: todo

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
（Muse 做完写在这里）
