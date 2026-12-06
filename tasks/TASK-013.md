status: done

# TASK-013 加 163 邮箱（伊森 2026-12-07 要求）

- IMAP `imap.163.com:993` SSL，SMTP `smtp.163.com:465` SSL，用户名是完整邮箱，密码是 163 网页设置里开 IMAP/SMTP 后生成的「授权码」（存 Keychain，不进日志）。
- **坑**：网易要求登录后发 IMAP `ID` 命令（RFC 2971，带 name/version/vendor/support-email），否则 SELECT 报「Unsafe Login」。查 SwiftMail 是否支持 ID 命令；不支持就在 PR 首行写「给 Hark：」说明，别自己 fork 库。
- 文件夹名映射：已发送 / 草稿箱 / 已删除 / 垃圾邮件（中文名，按 SPECIAL-USE 标志优先）。
- AddAccountView 识别 @163.com / @126.com / @yeah.net，引导文字说明去哪开授权码。
- 与 QQ/Gmail 同一套流程，CI 绿，不加依赖。优先级排在 TASK-007、TASK-008 之后。

## 汇报

给 Hark：ID 命令的 support-email 没加——项目里没有客服邮箱，目前只带 name=MailApp、version（取自 Bundle，当前 1.0）、vendor=MailApp；如果要加，给一个地址，我下个任务补上。不挡合并。另外 fetchFolderNames() 目前没有调用方（App 只读 INBOX），是给 TASK-008 归档/已发送同步准备的。

Hark 回复（02:28）：support-email 不加，163 不强制要求；也不要填伊森的真实邮箱。此事结案。

改了哪些文件：
- `Core/Models/Account.swift`：`AccountType` 加 `.netease`（显示名「网易邮箱」，列表圆点绿色）。
- `Core/Mail/SwiftMailProvider.swift`：`serverSettings` 加 `imap.163.com:993`；`verify` 和 `login(server:)` 在网易账号登录前调 `setClientIdentification` 发 ID；新增 `fetchFolderNames()`（`listMailboxes` 全量列表 + 映射）。
- `Core/Mail/SwiftMailSender.swift`：`smtpSettings` 加 `smtp.163.com:465`，密码登录分支加 `.netease`。
- `Core/Mail/MailboxFolders.swift`（新）：`MailboxRole`（已发送/草稿箱/已删除/垃圾邮件）+ 映射（SPECIAL-USE 属性优先 → 中文名 → 英文名）+ Modified UTF-7 解码。
- `Features/Accounts/AddAccountView.swift`：识别 `@163.com` / `@126.com` / `@yeah.net`，引导文字说明去 163 网页端「设置 → POP3/SMTP/IMAP」里开 IMAP 并生成授权码；`imapHost` 加 `imap.163.com:993`。
- `Features/Inbox/InboxView.swift`：rebase 到 TASK-007 合并后的 main 时补 `shortName` 的 `.netease` → 「网易」，否则新 enum 会让那里的穷举 switch 编译失败。
- `tasks/TASK-018.md`（新，顺手起草）：v3 后台刷新，status: todo。（原想叫 TASK-014，rebase 时 Hark 已新建了 TASK-014、TASK-016、TASK-017，三次改号避让。）

怎么验证的：编译以 PR 的 GitHub Actions 为准（本机 Linux 无 Xcode，无法本地编译）。
已实测：Modified UTF-7 编解码按同一算法在 Python 里验过（已发送/草稿箱/已删除/垃圾邮件/发件箱/`INBOX.已发送`/`&-` 转义全对）；ID 命令支持情况按 SwiftMail 1.18.0 钉住的 revision `3b09f6e7` 源码核实（`IMAPServer.setClientIdentification` + 公开的 `Identification`，注释里明确提到 NetEase 163/126），不用 fork 库。
未验证：编译以外的全部——没有 163 真实账号，真机添加账号、收信、发信、ID 是否过网易 Unsafe Login 检查、文件夹映射对真实 LIST 返回是否命中，都没验过，需 Hark 或伊森用真实 163 账号验证。

CI 修过两次：第一次 actor 隔离错（`setClientIdentification` 要 `await`；`server.mailboxes` 是 actor 隔离属性、外部读不到，改用 `listMailboxes()` 返回值）；第二次是 rebase 后补 InboxView 的 `.netease` 分支。编译已通过（https://github.com/z1859741z-stack/mail-ios/actions/runs/47680919645），真机未验证。
