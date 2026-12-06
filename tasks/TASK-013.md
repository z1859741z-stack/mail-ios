status: doing

# TASK-013 加 163 邮箱（伊森 2026-12-07 要求）

- IMAP `imap.163.com:993` SSL，SMTP `smtp.163.com:465` SSL，用户名是完整邮箱，密码是 163 网页设置里开 IMAP/SMTP 后生成的「授权码」（存 Keychain，不进日志）。
- **坑**：网易要求登录后发 IMAP `ID` 命令（RFC 2971，带 name/version/vendor/support-email），否则 SELECT 报「Unsafe Login」。查 SwiftMail 是否支持 ID 命令；不支持就在 PR 首行写「给 Hark：」说明，别自己 fork 库。
- 文件夹名映射：已发送 / 草稿箱 / 已删除 / 垃圾邮件（中文名，按 SPECIAL-USE 标志优先）。
- AddAccountView 识别 @163.com / @126.com / @yeah.net，引导文字说明去哪开授权码。
- 与 QQ/Gmail 同一套流程，CI 绿，不加依赖。优先级排在 TASK-007、TASK-008 之后。
