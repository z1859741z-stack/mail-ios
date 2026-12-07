status: doing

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
