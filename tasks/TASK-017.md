status: review

# TASK-017 演示模式（默认开，用虚构邮件，不显示伊森真实内容）

> 伊森 2026-12-07 02:07 定，隐私硬性要求，**最高优先级，必须进下一版 IPA**。规则见 docs/design/SPEC.md「演示模式」。可与 TASK-015 并行（本任务只动数据层 + 设置开关，别碰底部导航）。

1. 新建虚构数据集（约 30 封，规则见 SPEC），替换/扩充现有 MockMailProvider；不要出现 FastFox、xu xiao 等任何真实内容。
2. UserDefaults 键 `demoMode`，默认 true；为 true 时 MailStore 只用虚构数据，不连网、不读 SwiftData 里的真实缓存。
3. 问候语在演示模式下不带真名。
4. 设置入口暂时没有的话，在账号页放一个开关「演示模式」。
5. CI 绿，不加依赖。

## 汇报

给 Hark：无。规则全按 SPEC「演示模式」做，不改架构、不加依赖；下面两处拿不准的已列出，Hark 事后审时定。

改了哪些文件：
- `Core/Mail/MockMailProvider.swift`：原 20 封真实品牌邮件全部换掉，新建 30 封虚构邮件（中文 27 封、英文 3 封；来信 20 封、订阅 10 封；未读 12 封、已读 18 封、星标 2 封），虚构人名/公司、域名只用 example.com / example.org；3 个虚构账号「晨光邮箱 hello@example.com」「云端邮箱 me@example.org」「白鹭邮箱 hi@example.com」。已 grep 核对：无腾讯/GitHub/Microsoft/京东/Apple/Netflix 等真实品牌，无 qq.com/gmail.com/outlook.com，无 ethan、FastFox、xu xiao。
- `Core/Mail/MailStore.swift`：新增 `demoMode`（UserDefaults 键，没存过默认 true）；开着时 `fetchInbox` 只用虚构数据、不连网、不读真实缓存，`fetchBody` 直接读内存里的虚构正文，`sendMail` 直接拦掉（“演示模式已开启，关闭演示模式后才能发送邮件”），`displayAccounts` 显示虚构账号。
- `App/MailAppApp.swift`：启动时 `register(defaults: ["demoMode": true])` 兜底。
- `Features/Inbox/InboxView.swift`：演示模式问候只显示「你好。」不用真名；顶栏账号筛显示虚构账号名（不显示 QQ / Gmail 这类真实品牌）。
- `Features/Accounts/AccountsView.swift`：加「演示模式」开关（带说明文字），切换后立即重新拉收件箱；没加账号时的提示改成「演示用的虚构邮件」。
- `Features/Inbox/SenderAvatarView.swift`：演示模式下不取远程头像（不把虚构邮箱 MD5 发给 Gravatar），只显示首字母色块。
- `tasks/TASK-020.md`：顺手起草（已发送箱与服务器同步，status: todo）。

怎么验证的：
- 编译已通过（PR #11 的 GitHub Actions，macOS 模拟器编译，不签名不出包；运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47686906864/job/146200377646），真机未验证。
- 回归自查：R6（源码有 demoMode 默认 true）对照通过；R4/R5 由 TASK-017 不动、TASK-015（PR #10）补。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。模拟器截图和 10 秒录屏本机做不了，等 Hark 在 Mac 上补或伊森真机验证。

未验证（须真机/模拟器验证）：打开 App 默认就是虚构邮件、关开关后切回真实 QQ 邮件、再打开开关切回虚构、演示模式下详情/稍后/星标/已处理/搜索都不显示真实内容、演示模式下发信被拦的提示、头像只显示首字母色块。

不确定的地方（问 Hark）：
1. 设置页「已添加账号」列表在演示模式下仍显示真实账号的邮箱地址——任务只要求收件箱/详情等页面不显示真实内容，设置页列出自己加过的账号是为能删除管理，暂没改；若要求设置页也隐藏，请 Hark 定。
2. 「已发送」页（SentView）在演示模式下仍显示真实的已发记录，SPEC 没提，暂没改；若要一起隐藏，请 Hark 定。
3. 加账号（IMAP 验证连网）时演示模式不拦：加账号是用户主动要连真实邮箱的操作，拦了反而没法加；暂没改。
4. SPEC 说虚构内容要覆盖「带图片与附件的样例」：当前 MailMessage 模型没有附件/图片字段（TASK-008 才加附件卡片），数据集里只用两封邮件的正文文字提及附件/照片（赵天宇的进度表、吴晓晓的旅行照片），真正的图片/附件样例需 TASK-008 的模型到位后再补。
