status: review

# TASK-057 写信：抄送和密送

背景：写信页现在只有收件人，没有抄送/密送：想抄送一封给别人只能再发一封。
`Email` 本来就支持 `ccRecipients` / `bccRecipients`（SwiftMail 现成），
`SwiftMailSender.send` 和 `MailStore.sendMail` 还没接这两个参数。

## 要做

1. 写信页加「抄送」「密送」入口（默认收起，点一下展开输入行，样式和收件人那行一致；
   抄送/密送也用胶囊 token + 联想，和收件人同一套写法，别另起一套）。
2. `SwiftMailSender.send` / `MailStore.sendMail` 接抄送、密送参数，传给 `Email`
   的 `ccRecipients` / `bccRecipients`；不另加发信库。
3. 密送的人互相看不到，也不在已发送的本地记录里出现（`SentMessage` 只记收件人，
   不记密送地址；汇报里写清）。
4. 草稿保存抄送/密送（只存地址串，不存凭据）；发完清除，和现有草稿同一套逻辑。
5. CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准

- 写信页能填抄送和密送，抄送人能收到，密送人能收到且互相看不到。
- 只填收件人时行为不变；抄送/密送为空时不发空头。
- 密送地址不出现在已发送列表和任何日志里。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：
1. 全部回复时，原信的抄送人要不要自动进抄送栏？已起草 TASK-060（等定）。`MessageDetail.cc` 已有，原信抄送取得到；`ComposePrefill` 加一个 `ccRecipients` 字段、写信页加载预填时恢复即可，改动小。
2. 已发送本地记录（SentMessage）现在只记收件人，不记抄送——抄送要不要也记进去（列表/详情里显示）？服务器已发送箱 APPEND 副本里有 Cc 头，信息本身不丢；只问本地列表要不要显示。密送不记是定的，不用再问。

改了哪些文件：
- Core/Mail/SwiftMailSender.swift：`send` 加 `cc` / `bcc` 参数（默认空数组），传给 SwiftMail 现成的 `Email(ccRecipients:bccRecipients:)`；抄送/密送地址格式错时分别报「抄送地址 X 无效」「密送地址 X 无效」（新增 `invalidCcRecipient` / `invalidBccRecipient`，收件人原有报错不动）。不另加发信库。
- Core/Mail/MailStore.swift：`sendMail` 加 `ccText` / `bccText` 参数（默认空串），用新抽的 `parseAddresses` 拆串后传给 sender；SentMessage 仍只记收件人，抄送/密送绝不进本地已发送记录、不进日志。
- Features/Compose/ComposeView.swift：收件人 Section 下加「抄送」「密送」入口（默认收起，点一下展开成独立 Section）；三栏共用抽出来的 `tokenField`（胶囊 + 输入框 + 联想，联想排除三栏已加的所有地址）；草稿存抄送/密送（Draft 加带默认值的字段，老草稿仍能解出，恢复时自动展开对应栏）；发完/丢弃时一起清除；只填收件人时行为不变，抄送/密送为空不发空头。
- tasks/TASK-060.md：起草的下一个任务（全部回复时原信抄送人进抄送栏，status: todo，等 Hark 定）。

实现取舍：
- SwiftMail 1.18.0 的 `Email` 确认支持 `ccRecipients` / `bccRecipients`（拉了 1.18.0 tag 的源码核对：`Core/Models/Email.swift` 的 init 有这两个参数；`SMTPServer+Send.swift` 密送只走 RCPT，信头里不写 Bcc；`Email+HeaderFields.swift` / `Email+Content.swift` 说明 APPEND 到服务器已发送箱的留存副本会带 Bcc 头——那份只在发件人自己的已发送箱里，密送人互相看不到，这是库的标准行为，Apple Mail 同样）。
- 密送地址不进 SentMessage、不进日志；抄送地址也没进 SentMessage（模型没字段，等 Hark 定要不要记，见上面第 2 问）。
- 全部回复现在还是只把原信 To 放进收件人，原信 Cc 没动（见第 1 问）；转发不预填收件人，不动。
- 展开后的抄送/密送栏没有「收起」按钮：空着不发，不占地方；误点开也不影响发送。

对照 docs/REGRESSIONS.md 自查：没动开屏、底栏、图标、最低版本、演示模式、问候语、顶栏、126/yeah.net 分流、uid 路径；收件人原有行为没变（`tokenField` 只是把原有写法抽出来，胶囊样式、联想来源、回车收进胶囊的规则都和原来一致）。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47804573916/job/146579048554（build pass，5m51s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机 / 真账号）：写信页点「抄送」「密送」展开输入行，胶囊 + 联想和收件人一致；抄送人能收到，密送人能收到且互相看不到；只填收件人时行为不变；抄送/密送为空时不发空头；密送地址不出现在已发送列表和任何日志里；草稿保存/恢复抄送/密送，老草稿仍能打开；抄送/密送地址格式错时提示对应中文；退出重进写信页草稿还在，发完清除。
