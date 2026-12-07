status: review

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

## 汇报

给 Hark：无

改了哪些文件：
- Features/Compose/ComposeView.swift：正文下面新增「附件」Section；「添加附件」按钮调 `.fileImporter`（文件 App 选文件，任意类型、多选）；已选附件列文件名 + 大小（10.2 MB / 800 KB / 12 B），每行点 × 移除；新增 `ComposeAttachment`（id + 文件名 + MIME + 数据，只放内存）；单文件上限 10 MB（和收附件的确认阈值 TASK-033 同数），超限不加、弹「附件过大」提示列出文件名，不静默丢掉；读不到的文件报「无法读取，请重试」；MIME 按扩展名用 `UTType.preferredMIMEType` 取，取不到按 `application/octet-stream`；发信时转成 SwiftMail 的 `Attachment` 再交给 `MailStore.sendMail`。
- Core/Mail/SwiftMailSender.swift：`send` 加 `attachments: [Attachment] = []` 参数，传给 `Email(attachments:)`；用 SwiftMail 现成能力拼 MIME，不另加发信库、不自己造 MIME。已核实：钉住的 SwiftMail 提交 3b09f6e 里 `Email.attachments: [Attachment]?`、`Attachment(filename:mimeType:data:)` 都是公开 API。
- Core/Mail/MailStore.swift：`sendMail` 加 `attachments: [Attachment] = []` 参数透传（补 `import SwiftMail`）；发完 APPEND 到服务器已发送时沿用 TASK-028 逻辑，同一封 `Email`（含附件）直接 APPEND，不另取。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47786956180/job/146519427784（build pass，7m37s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机）：写信页能从文件 App 选文件、多选、逐个移除；选中的文件能随信发出，收件方收到的附件能正常打开；超 10 MB 的文件弹提示且不添加；发完的邮件在服务器已发送里带附件；附件列表不挡正文和发送按钮。
- 已知取舍（写进汇报）：附件只放内存，不进草稿——关掉写信页重进，附件要重选（草稿只存收件人/主题/正文/发件账号）；`SentMessage` 不记附件，已发送列表不显示回形针标记，如要显示需另起任务给 `SentMessage` 加字段；附件数据不进 SwiftData、不进日志。
