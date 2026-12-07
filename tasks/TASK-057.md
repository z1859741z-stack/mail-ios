status: doing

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
