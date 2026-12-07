status: review

# TASK-043 网易邮箱按后缀连各自服务器（126 / yeah.net 现在会登不上）

背景：伊森 2026-12-07 收到的第 4 版源码审查指出，`.netease` 统一连 `imap.163.com:993` / `smtp.163.com:465`。@126.com、@yeah.net 账号用 163 主机名会登录失败。这是现存 bug，第 5 版必须修。

## 要做
1. 按邮箱后缀选服务器：@163.com → imap/smtp.163.com；@126.com → imap.126.com:993 / smtp.126.com:465；@yeah.net → imap.yeah.net:993 / smtp.yeah.net:465（以网易官方帮助页为准，链接写进汇报）。
2. IMAP 收信、SMTP 发信、已发送 APPEND、后台刷新、验证登录全部走同一个映射，不要各写一份。
3. 账号类型仍是「网易邮箱」，界面不变；已存账号不需要重新添加。
4. 在 docs/REGRESSIONS.md 登记一行（126/yeah.net 连错服务器），能自动检查的加进 ipa.yml。
5. CI 绿，不加依赖，用户可见文字中文。

## 验收
- 单元测试或静态检查覆盖三种后缀的主机名。
- 163 账号行为不变，无回归。
- 真机未验证要写明。

## 汇报

给 Hark：无

改了哪些文件：
- `Core/Mail/NeteaseHosts.swift`（新增）：唯一一份后缀→服务器映射。@163.com → imap/smtp.163.com；@126.com → imap/smtp.126.com；@yeah.net → imap/smtp.yeah.net；IMAP 993、SMTP 465，都是隐式 TLS。未知后缀默认 163（和修之前一样）。
- `Core/Mail/SwiftMailProvider.swift`：`serverSettings(for:emailAddress:)` 网易走 `NeteaseHosts.imap`；`verify` 也传了邮箱地址。IMAP ID 命令照旧只对网易发。
- `Core/Mail/SwiftMailSender.swift`：`smtpSettings(for:emailAddress:)` 网易走 `NeteaseHosts.smtp`；发信时传账号邮箱地址。
- `Features/Accounts/AddAccountView.swift`：显示的 IMAP 服务器按后缀走（和实际连的一致）；授权码提示里的网页端叫法也按后缀走（126 账号去 126 网页端开 IMAP，不再写成 163）。
- `docs/REGRESSIONS.md`：登记 R11。
- `.github/workflows/ipa.yml`：补 R11 承诺的自动检查（`NeteaseHosts.swift` 里缺 `"126.com"` / `"yeah.net"` 不出包）。说明：任务文件明确写了“能自动检查的加进 ipa.yml”，README 回归节也是这个口径；只加了两行 grep 检查，没动 build.yml 的编译配置。

主机名来源：网易官方帮助中心（help.mail.163.com）需登录后在「设置 → POP3/SMTP/IMAP」里看分后缀设置，没拿到可直接引用的文章链接；以下多家独立资料一致：https://cortexflow.tech/blog/fix-n8n-email-trigger-netease-imap-connection/ （163 / 126 / yeah.net / 188 对照表）、https://watching.email/163_imap_en.html 、https://skillhub.360.com/skills/imap-smtp-email-maddy-fix （含 126、yeah.net 行）、https://www.getmailbird.com/setup/access-yeah-net-via-imap-smtp （yeah.net）。另：188.com 按对照表沿用 163 服务器，但 AddAccountView 只认 163 / 126 / yeah.net 三个后缀，188 不在任务范围，没改。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47750684928/job/146402560980 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 验收说的“单元测试或静态检查”：工程里没有 test target（project.yml 无测试配置），所以用静态检查覆盖——ipa.yml 里 `NeteaseHosts.swift` 必须含 `"126.com"` / `"yeah.net"`，缺了不出包；另 `grep` 核实三处调用点（收信、发信、验证登录）都传了邮箱地址，已发送 APPEND 与后台刷新走同一份 `serverSettings` / `smtpSettings`，没有第二份映射。
- 163 账号行为不变：未知后缀默认 163，163 的主机名、端口、IMAP ID 流程一字未动。
- 自查 REGRESSIONS.md（R1–R12）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透。

未验证（须真机）：
- @126.com、@yeah.net 账号真实登录收发（手头没有这类账号）。
- 163 账号行为不变（代码路径未变，但须真机回归一次）。
