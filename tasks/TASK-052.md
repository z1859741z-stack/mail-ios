status: doing

# TASK-052 写信：添加附件（从文件 App 选文件，随信发出）

背景：收附件已能下载打开（TASK-033/041），但写信发不出去附件：`SwiftMailSender.send` 只有收件人/主题/正文三个参数，`MailStore.sendMail` 也没接附件，写信页没有选文件入口。想发个文件只能先发到别的 App 再转发。

## 要做
1. 写信页加一个「添加附件」入口（文件 App 选文件，`UIDocumentPickerViewController` 或 `.fileImporter`，由实现定），已选附件列在正文下面，可逐个移除；单个附件大小上限由实现定、写进汇报（参考收附件的 10 MB 确认阈值）。
2. `SwiftMailSender.send` / `MailStore.sendMail` 接附件参数（文件名 + 数据 + MIME 类型），用 SwiftMail 现成能力拼 MIME 发出去，不另加发信库；SwiftMail 没现成能力时写进汇报问 Hark，不要自己造 MIME 编码。
3. 发完的邮件同步到已发送文件夹时带附件（沿用 TASK-028 的同步逻辑，附件已在发出的数据里，不另取）。
4. CI 绿，不加依赖；用户可见文字一律中文；附件数据不进 SwiftData、不进日志。

## 验收标准
- 写信页能从文件 App 选文件、能移除已选附件，选中的文件能随信发出，收件方收到的附件能正常打开。
- 超大附件有明确提示（不静默失败）。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
