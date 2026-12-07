status: review

# TASK-044 重启后打开缓存邮件不再报「找不到邮件」

背景：`SwiftMailProvider.fetchBody(uid:)` 依赖内存字典 `infosByUID`。App 重启后字典为空，缓存里有 UID 也会抛 `messageNotFound`（注释说能用，实际不行）。附件下载等按 UID 取的地方同理请一并检查。

## 要做
1. 字典里没有时，直接按 UID 向服务器取（UID FETCH，正文用 BODY.PEEK 不标已读），或从缓存补齐必要信息；不要求先拉一遍收件箱。
2. 只在 UID 在服务器上确实不存在（已删/已移走）时才报错，报错文案中文、不崩。
3. 在 docs/REGRESSIONS.md 登记一行。
4. CI 绿，不加依赖。

## 验收
- 杀进程重开、不下拉刷新，直接点缓存里的真实邮件能打开正文（写测试或说明验证方式）。
- 演示模式不受影响。

## 汇报

给 Hark：无

改了哪些文件：
- `Core/Mail/SwiftMailProvider.swift`：新增私有方法 `resolveInfo(uid:)`；`fetchBody(uid:)` / `fetchMessageDetail(uid:)` / `fetchAttachmentData(uid:...)` 三个入口改成先调它补取信头，再走原来的取数流程。`fetchBody(id:)` 等按 id 取的入口没动（id 是账号 id + UID 的稳定哈希，无法从 id 反推 UID；但补取到的信头会同时记回 `infosById`，同封邮件的 id 路径顺带修好）。
- `docs/REGRESSIONS.md`：登记 R12。注：TASK-043 分支已登记 R11，本分支按顺序登记为 R12；合并时若有冲突以保留两行为准。
- `tasks/TASK-048.md`：新起草，`status: todo`（搜索：本地搜不到时向服务器补查，IMAP SEARCH）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47750589821/job/146402265970 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 实现前读了钉住的 SwiftMail 提交 3b09f6e 源码核实：`fetchMessageInfo(for:options:headerFields:)` 确有此 API（单条 UID FETCH），`UID` 是 `MessageIdentifier`，`.slim` 与 `fetchInboxPage` 同款（只取信封 + 日期 + 标记 + 大小，不取正文、不标已读）；取到的信头带 `uid`，后续 `fetchMessage` / `fetchStructure` / `fetchPart` 走 UID，与原来字典里取出的信头同路。
- 验收说的“杀进程重开直接点缓存邮件”：本机无真机/模拟器，无法实测，验证方式说明如下——重启后两个字典都为空，`resolveInfo` 只发一次 UID FETCH 补取一条信头，不拉一遍收件箱；服务器上确实没有该 UID（已删/已移走）时仍抛 `messageNotFound`，调用方（MailStore）按原有中文提示处理（“找不到这封邮件，请重新同步收件箱”），不崩；补取到的信头记回两个字典，后续同 UID 不再重复取。
- 边界：没有 UID 的消息（本地/演示邮件）不走真实 provider 的 uid 路径，不受影响；`resolveInfo` 与后续取正文各开一次连接，与本文件现有“每个方法自建连接”的写法一致，多一次短连接。
- 自查 REGRESSIONS.md（R1–R12）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；演示模式走 MockMailProvider，没动过；三个入口的行为只在“字典为空”时变了，字典里有时走老路。

未验证（须真机）：
- 杀进程重开、不下拉刷新，直接点缓存里的真实邮件能打开正文（以及详情、附件）。
- 服务器上已删的 UID 仍报中文“找不到这封邮件”，不崩。
