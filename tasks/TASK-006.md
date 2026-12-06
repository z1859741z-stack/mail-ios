status: doing

# TASK-006 v2 Outlook 接入：OAuth2（XOAUTH2）

背景：按 ARCHITECTURE.md 路线图 v2，接 Outlook（outlook.office365.com）。微软已关基础认证，必须走 OAuth2 XOAUTH2；IMAP/SMTP 密码登录走不通。

## 要做
1. 先定 OAuth 应用注册方案（Microsoft Entra 应用、client id、redirect URI）：由 Hark 定，注册步骤写进汇报；不把 client secret 等凭据写进仓库。
2. 实现 Outlook 账号的 OAuth2 登录（SwiftMail 的 `authenticateXOAUTH2`），token 只进 Keychain，过期自动刷新。
3. Outlook 账号走同一套收信/发信流程（SwiftMailProvider / SwiftMailSender 接 XOAUTH2）。
4. CI 编译通过；最低 iOS 18.0 不变；液态玻璃继续走 `Core/UI/AdaptiveGlass.swift` 的封装。

## 验收
- Outlook 真实账号能收能发。
- 凭据/token 只在 Keychain，全仓 grep 不到写进代码、日志、SwiftData 的密码/授权码/token。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
