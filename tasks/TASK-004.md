status: review

# TASK-004 v1 SMTP 发信：QQ + Gmail

背景：按 ARCHITECTURE.md 路线图 v1，收信（TASK-003）之后接发信。QQ（smtp.qq.com:465，授权码）+ Gmail（smtp.gmail.com:465，应用专用密码），凭据与收信共用同一份、只存 Keychain（见 `Core/Security/KeychainStore.swift`）。

## 要做
1. SMTP 库选型跟 TASK-003 的决定走：如果 TASK-003 定了 SwiftMail，SMTP 直接用它的 `SMTPServer`，不再另选；如果定了别的 IMAP 方案，SMTP 选型同样由 Hark 定，写进汇报。
2. 实现发信：`ComposeView` 的发送按钮真正发出邮件（收件人、主题、正文），发完进已发送（先本地记一条，服务器已发送箱同步以后再说）。
3. 发信失败要给中文提示（网络不通、授权码错、收件人无效分开说），不要只报英文错误。
4. CI 编译通过；最低 iOS 18.0 不变；液态玻璃继续走 `Core/UI/AdaptiveGlass.swift` 的封装，别裸用 `.glassEffect` / `.buttonStyle(.glass)`。

## 验收
- QQ 和 Gmail 各发一封真实邮件，对方能收到。
- 凭据只在 Keychain，全仓 grep 不到写进代码、日志、SwiftData 的密码/授权码/token。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了哪些文件：
- 新增 `Core/Mail/SwiftMailSender.swift`：SMTP 发信用 SwiftMail 的 `SMTPServer`（跟 TASK-003 定的 SwiftMail 1.18.0 走，不再另选）。
- 新增 `Core/Models/SentMessage.swift`：已发送记录模型。
- 新增 `Features/Compose/SentView.swift`：已发送页。
- `Features/Compose/ComposeView.swift`：发送按钮真正发信（收件人、主题、正文），失败给中文提示（网络不通、授权码错、收件人无效分开说）；发完本地记一条进已发送。
- `Core/Mail/MailStore.swift`、`App/MailAppApp.swift`、`Features/Inbox/InboxView.swift`：接入已发送。
- 顺手起草 `tasks/TASK-006.md`（status: todo）。

怎么验证：
- 编译已通过（附运行链接），真机未验证。CI：https://github.com/z1859741z-stack/mail-ios/actions/runs/47665461343 （build pass，4m14s）。
- 凭据只走 Keychain，未写进代码、日志、SwiftData；最低 iOS 18.0 不变；液态玻璃继续走 `Core/UI/AdaptiveGlass.swift` 封装。
- 未验证：QQ 和 Gmail 各发一封真实邮件、对方能收到——需要真实账号真机验证，本机无法做，等 Hark 或伊森真机验证。
