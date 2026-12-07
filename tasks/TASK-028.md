status: review

# TASK-028 发完的邮件同步到服务器已发送文件夹

背景：按 ARCHITECTURE.md 路线图 v3 打磨。`MailStore.sendMail` 现在 SMTP 发完只在本地记一条已发送（`SentMessage`），服务器的已发送文件夹里没有这封；网页端或别的客户端看不到 App 里发出去的邮件。`MailboxFolders`（TASK-013）和 `fetchFolderNames`（TASK-013）已经能映射各家已发送文件夹名，`SwiftMail` 的 README 里有 `createDraft` / `append(email:to:flags:)`（IMAP APPEND）可用。

## 要做
1. SMTP 发成功后，把同一封邮件 APPEND 到服务器已发送文件夹（`MailboxRole.sent` 映射出的名字；映射不到时不 APPEND，只留本地记录，不报错）。
2. Gmail 注意：Gmail 的 SMTP 发信后服务器会自动存一份到 `[Gmail]/Sent Mail`，再 APPEND 会重复——先核实（真机发一封看网页端已发送是 1 封还是 2 封），Gmail 跳过 APPEND；QQ / 163 / Outlook 正常 APPEND。
3. APPEND 失败不影响发信结果：本地已发送记录照常留，轻提示一句（复用 `deleteError` 那套 toast 做法，或 `lastSyncError`），不卡界面、不重试。
4. 发信时用的 `Email` 模型复用现成的（`SwiftMailSender.send` 里已经组装了一份，别另起一套）；收件人/主题/正文与发出去的完全一致。
5. CI 绿，不加依赖；凭据只走 Keychain。

## 验收
- 真机/真账号：QQ 发一封，QQ 网页端已发送里能看到；Gmail 发一封，网页端已发送只有 1 封（不重复）；断网时发信失败仍按老路走，不多出记录。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（Gmail 是否真自动存、APPEND 失败要不要进 TASK-024 的重试队列）。

## 汇报

给 Hark：Gmail 是否真自动存已发送、Outlook 是否也自动存，都要真机核实；APPEND 失败要不要进 TASK-024 重试队列。
（上面两点是真机验证项，不挡本 PR 合并；本 PR 不需要 Hark 拍板架构/依赖/最低系统。）

改了哪些文件：
- Core/Mail/SwiftMailSender.swift：send 返回组装好的 Email；发之前先定好 Message-ID（发件域名 + UUID），SMTP 和 APPEND 共用同一个 ID。
- Core/Mail/SwiftMailProvider.swift：新增 appendToSent(email:)——IMAP 登录后 listMailboxes，按 MailboxFolders 的 .sent 映射取已发送文件夹名，server.append(email:to:flags: [.seen])；映射不到时直接返回，不报错。
- Core/Mail/MailStore.swift：sendMail 在 SMTP 成功后调 appendToSent；Gmail 跳过；APPEND 失败只 showFlagError 轻提示一次，不影响发信结果、不重试；本地 SentMessage 记录照常留。

怎么验证的：
- API 逐项对过钉住的 SwiftMail 提交 3b09f6e：append(email:to:flags:internalDate:)（flags / internalDate 都有默认值）、MessageID.generate(domain:)、Email.messageID 可写、Flag.seen 都存在。
- 代码走的 connect / login / listMailboxes / append 顺序与 fetchFolderNames / moveToTrash / moveToArchive 同一套路。
- 演示模式：sendMail 开头就返回，APPEND 不会跑，不发起网络请求。
- 回归清单 R1–R10 对照：本次只改发信路，不碰图标、开屏、底栏、演示模式、问候、海鸥、账号胶囊，无影响。
- 编译已通过（https://github.com/z1859741z-stack/mail-ios/actions/runs/47731820553），真机未验证。

未验证（须真机/真账号）：
- QQ 发一封，QQ 网页端已发送里能看到。
- Gmail 发一封，网页端已发送只有 1 封（不重复）。Gmail 跳过 APPEND 的依据是 Gmail SMTP 发完服务器自动存一份；若真机发现网页端已发送没有这封，就把 Gmail 也 APPEND。
- Outlook：任务按「正常 APPEND」做的，但网上说法不一——微软 KB 4458479 称 SMTP AUTH 提交的邮件会存入已发送，也有说法称 Exchange 默认不存 SMTP 发出的邮件。真机核实 Outlook 发一封看网页端已发送是 1 封还是 2 封；若重复，Outlook 也要像 Gmail 一样跳过 APPEND。
- 断网时发信失败仍按老路走（SMTP 抛错直接返回错误文案，不多出记录）——逻辑上没变，仍需真机确认。
- APPEND 失败要不要进 TASK-024 的待同步队列（下次联网自动补 APPEND）：目前不进，只轻提示一次；请 Hark 定。
