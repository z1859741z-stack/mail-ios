status: review

# TASK-058 已发送列表：带附件的邮件显示回形针标记

背景：TASK-052 发附件已通，但 `SentMessage` 不记附件，发完的邮件在
已发送列表里看不出带没带附件。想确认一封发出去的信带没带文件，
只能去服务器已发送箱里翻。

## 要做

1. `SentMessage` 记附件个数（只记个数，不记附件数据、不记文件名，
   不进日志）；`MailStore.sendMail` 发信成功后把个数写进去。
2. 已发送列表（SentView）行上，有附件的显示回形针图标 + 附件个数
   （如「2 个附件」），没附件的不显示。
3. 老的已发送记录没有这个字段，显示时当 0 处理，不崩、不迁移丢数据；
   加字段会不会触发 SwiftData 迁移、要不要版本号，写进汇报问 Hark，
   不要猜。
4. CI 绿，不加依赖；用户可见文字一律中文。

## 汇报

给 Hark：`SentMessage` 加 `attachmentCount` 字段会不会触发 SwiftData 迁移、要不要版本号？本轮是按常规做法加的带默认值（`Int = 0`）的新字段、没写版本号、没做手动迁移；轻量迁移下老记录应自动填 0，但没在真机上验证过老数据升级——要不要显式做版本号 / 迁移方案，由你定。

改了哪些文件：
- Core/Models/SentMessage.swift：加 `attachmentCount: Int = 0`（只记个数，不记附件数据、不记文件名、不进日志）；init 加同名默认参数，老调用不用改。
- Core/Mail/MailStore.swift：`sendMail` 成功后 `SentMessage` 写入 `attachmentCount: attachments.count`（发信时内存里的附件个数）。
- Features/Compose/SentView.swift：已发送列表行上，有附件时显示回形针图标 +「N 个附件」（caption、secondary 色）；没附件的不显示。详情页没动，见 TASK-061。
- tasks/TASK-061.md：起草的下一个任务（已发送详情页显示附件个数，status: todo）。

对照 docs/REGRESSIONS.md 自查：没动开屏、底栏、图标、最低版本、演示模式、问候语、顶栏、126/yeah.net 分流、uid 路径；发信流程本身没动（只在成功后多记一个数），收件人/抄送/密送行为不变。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47806694544/job/146586326813（build pass，6m54s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机）：带附件发出去的信，已发送列表行上有回形针 + 个数；不带附件的没有；老的已发送记录正常显示、不丢、不崩（尤其老数据升级后 `attachmentCount` 是不是 0、不闪退，须真机装新版验证）。

## 验收标准

- 带附件发出去的信，已发送列表行上有回形针标记和个数；不带附件的没有。
- 老的已发送记录正常显示，不丢、不崩。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
