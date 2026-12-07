status: review

# TASK-064 已发送详情页：显示抄送 / 密送

背景：TASK-057 加了抄送 / 密送栏，写信能填，但发出去后点进已发送详情页
（SentDetailView）看不到这封抄送了谁、密送了谁；想确认只能回想。
密送只显示在自己已发送详情里，不写进信头、不影响收件人看到的内容。

## 要做
1. `SentMessage` 加 `ccAddresses` / `bccAddresses` 两个字段（多个用“、”
   连起来存，和 `toAddresses` 同一套写法，默认空字符串；老记录没有这两个
   字段，默认空，不丢、不崩）。
2. `MailStore.send` 保存已发送记录时把本次的抄送 / 密送地址一起存进去。
3. `SentDetailView` 里有抄送时显示「抄送：…」，有密送时显示「密送：…」，
   没有的不显示。
4. CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准
- 带抄送 / 密送发出去的信，点进已发送详情能看到抄送 / 密送地址；
  没填的不显示。
- 老的已发送记录正常显示，不丢、不崩。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：本任务改了 TASK-057 定下的口径——`sendMail` 的注释原先写
「密送尤其绝不进 SentMessage」，现在密送地址记进了本地 SentMessage。
请确认这个改动可以接受：如果不行，我把 `bccAddresses` 拿掉、只留抄送。
在你点头之前，这个 PR 不要合（我也不会自合并）。

改了什么：
- `Core/Models/SentMessage.swift`：加 `ccAddresses` / `bccAddresses`
  两个字段（多个用“、”连起来存，和 `toAddresses` 同一套写法，默认空
  字符串；老记录没有这两个字段，默认空）。
- `Core/Mail/MailStore.swift`：`sendMail` 保存已发送记录时把本次的抄送 /
  密送地址一起存进去；`sendMail` 的注释按新口径改了（密送只存本地、
  只在自己已发送详情里显示，不写进信头、不进日志、不显示在别处）。
- `Features/Compose/SentView.swift`：`SentDetailView` 里有抄送时显示
  「抄送：…」，有密送时显示「密送：…」，没有的不显示。
- 没另起草新任务：等 Hark 定的 TASK-056 / TASK-060 / TASK-063 还在排队，
  路线图上没有现成的下一个可领任务，不发明。

泄露面核对（密送进本地记录之前查过）：
- 小组件不读已发送记录（`MailWidget.swift` 里没有 sent 相关用法，
  `MailWidgetProvider` 只是把 SentMessage 放进共享 ModelContainer）。
- 抄送/密送地址不进日志；`toAddresses` 之外没有别处读这两个新字段。
- 服务器 APPEND 的那份副本本来就自带 Cc 头（Bcc 头只在发件人自己的
  已发送箱里），本地记一份和服务器行为一致。
- SwiftData 加字段和 TASK-058 加 `attachmentCount` 同一套做法（带默认
  值的新属性），老记录默认空。

怎么验证的：
- 编译未验证：待 PR 开后看 GitHub Actions；本机是 Linux，没有 Xcode，
  Swift 代码本地无法编译。
- 未验证（须真机）：带抄送 / 密送发出去的信，点进已发送详情能看到
  抄送 / 密送地址；没填的不显示；老的已发送记录正常显示，不丢、不崩。
