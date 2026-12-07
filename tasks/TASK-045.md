status: review

# TASK-045 收件箱列表行显示正文摘要

背景：列表行只有发件人 + 主题 + 日期，`snippet` 没渲染；真实账号拉取时 snippet 为空。

## 要做
1. 列表行在主题下加一行摘要：次要色、单行截断，按 SPEC 字号（SPEC 没写就 14pt，写进汇报）。
2. 真实账号：只拉元数据的前提下取摘要（如 SwiftMail 的 preview / 取正文前若干字节，BODY.PEEK 不标已读）；取不到就不显示这一行，不占空白。不得把整封正文拉下来。
3. 演示邮件也显示摘要（虚构内容）。
4. 不影响分页、滚动性能和底栏收起。CI 绿，不加依赖。

## 验收
- 有摘要的行显示两行文字信息 + 一行摘要；没摘要的行不留空行。
- 无回归（对照 REGRESSIONS）。

## 汇报

给 Hark：无

改了哪些文件：
- `Features/Inbox/InboxView.swift`：`rowContent` 主题下加摘要行（SPEC「摘要 14 次要色」：`.font(.system(size: 14))` + `.foregroundStyle(.secondary)`，单行截断；没摘要不渲染，不占空白）。
- `Core/Mail/SwiftMailProvider.swift`：新增 `fetchSnippet(uid:)`（BODYSTRUCTURE 找正文 part + `BODY.PEEK` 分段取前 300 字节 + 按 part 编码解码 + HTML 去标签 + 空白折叠 + 截 100 字；任何一步失败返回 `""`）和 `snippetPart(from:)`（text/plain 优先，其次 text/html，附件不要）。
- `Core/Mail/MailStore.swift`：新增 `updateSnippet`（只改摘要，其余字段原样保留，尤其传了 `hasListUnsubscribe`）、`fillSnippets` / `fillSnippet`（列表先显示、摘要后台补取，最多 4 路并发；取到写内存 + 缓存，下次启动直接显示；取不到不写；失败静默）；`syncInbox` 与 `loadMore` 里调用 `fillSnippets`。
- `tasks/TASK-049.md`：新起草，`status: todo`（`updateBody` 丢 `hasListUnsubscribe` 的潜伏 bug）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47753456443/job/146411371124 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 实现前读了钉住的 SwiftMail 提交 3b09f6e 源码核实：`fetchStructure(UID)` 有这 API；BODYSTRUCTURE 会填充 `MessageInfo.parts`（FetchMessageInfoHandler）；`fetchPart(section:of:offset:count:)` 是 `BODY.PEEK[section]<offset.count>`，不标已读；`decodedData()` 对 base64 / QP 是宽容解码（失败回退原数据）；300 字节边界切断多字节字符时用 `String(decoding:as:)` 宽容读 + 去掉替换符。
- SPEC 字号：`docs/design/SPEC.md`「设计令牌」写明「摘要 14 次要色」，按它做的。
- 演示邮件：MockMailProvider 的虚构邮件自带 snippet，行直接显示；`fillSnippets` 只补有 imapUID 的真实邮件，演示模式不触发（syncInbox 演示分支直接 return）。
- 自查 REGRESSIONS.md（R1–R12）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；列表只多了一行摘要，没动布局、没动分页（`fillSnippets` 在后台跑，不阻塞 syncInbox 返回）；没加依赖。
- 发现一个既有问题（已起草 TASK-049，不在本任务改）：`updateBody` 重建 MailMessage 时没传 `hasListUnsubscribe`，调 fetchBody 后订阅标记会丢；目前 `store.fetchBody` 暂无界面调用方（详情页走 fetchMessageDetail），是潜伏 bug。我的 `updateSnippet` 已传该字段。

未验证（须真机）：
- 真实账号列表行显示摘要；下拉翻页后新行的摘要陆续出现；滚动不卡。
- 非 UTF-8 编码（如 GBK）正文取不到摘要，行不显示（设计如此）。
- 300 字节边界切断多字节字符时末尾不留乱码。
- 纯附件、无正文 part 的邮件无摘要行。
