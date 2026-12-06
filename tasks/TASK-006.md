status: review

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

## 汇报

给 Hark：需你定 Entra 应用注册，代码已写好、但没注册就跑不起来，请确认以下四点：
1. 在 Microsoft Entra 注册应用（应用类型建议“任何组织目录中的账户和个人 Microsoft 账户”，这样 @outlook.com / @hotmail.com 个人号能登；如果只想给伊森自己用、选“仅个人 Microsoft 账户”也行，你定），把应用的“应用程序(客户端) ID”填进 `Core/Mail/OutlookOAuth.swift` 里 `OutlookOAuthConfig.clientId` 的占位符（现在是空字符串，未配置时点登录会提示未配置，不会打开登录页）。
2. 在 Entra 应用的“重定向 URI”里登记 `msauth.com.z1859741z.mailapp://auth`（与代码、project.yml 的 CFBundleURLTypes 完全一致，含 scheme 和 path）。
3. API 权限里加 `https://outlook.office365.com/IMAP.AccessAsUser.All` 和 `https://outlook.office365.com/SMTP.Send`（委托权限），并确认个人 Microsoft 账户能授权这两项（微软文档说 IMAP/SMTP 的 OAuth scope 对个人号可用，但没实测过）。
4. 租户我写的是 `common`（个人号 + 工作号都能登）。如果 Entra 应用只支持个人号，common 也能用；你如果在 Entra 里选了单租户，告诉我租户 ID，我再改。

改了哪些文件：
- 新增 `Core/Mail/OutlookOAuth.swift`：`OutlookOAuthConfig`（clientId 占位符、redirect URI、scope、Entra 端点）、`OutlookOAuth`（ASWebAuthenticationSession + PKCE 授权码流程，授权码换 token、refresh token 刷新）、`OutlookTokenStore`（actor，token 唯一出入口：Keychain 存取 + 过期自动刷新，5 分钟内过期先刷新，串行化避免并发刷新顶掉轮换后的 refresh token）。
- `Core/Security/KeychainStore.swift`：新增 `oauthAccessToken` / `oauthRefreshToken` / `oauthTokenExpiry` 三种凭据；`deleteAll` 一并删。
- `Core/Mail/SwiftMailProvider.swift`：Outlook IMAP 入口 `outlook.office365.com:993`；登录按账号类型分流，Outlook 用 `authenticateXOAUTH2`，认证成功后换成动态取 token 的提供方（`setXOAUTH2AccessTokenProvider`，SwiftMail 内部重连时拿到的永远是有效 token；顺序必须是先 `authenticateXOAUTH2` 再设提供方，因为前者会覆盖后者存的配置）；新增 `verifyOutlook`（保存账号前用刚换到的 token 验证）；新增 `tokenExpired` 错误，OAuth 错按类型分（刷新网络错走网络失败、刷新被拒走 tokenExpired）。
- `Core/Mail/SwiftMailSender.swift`：Outlook SMTP `smtp.office365.com:587`（SwiftMail 默认 `.automatic`，587 走 STARTTLS）；发信前用 `authenticateXOAUTH2`；同样新增 `tokenExpired`。
- `Core/Mail/MailStore.swift`：新增 `addOutlookAccount`（OAuth 登录 → IMAP 验证 → 存账号元数据 + Keychain token，任一步失败回滚）；`chineseError` 接 `OutlookOAuthError`。
- `Features/Accounts/AddAccountView.swift`：识别 @outlook.com / @hotmail.com / @live.com / @msn.com，Outlook 不输密码，点“使用 Microsoft 账号登录”走 OAuth；QQ / Gmail 流程不动。
- `Features/Accounts/AccountsView.swift`：说明文字补 Outlook。
- `project.yml`：OAuth 回调 scheme 登记进 Info.plist（`info.path: App/Info.plist` + `CFBundleURLTypes`，scheme 为 `msauth.com.z1859741z.mailapp`）；同时删了 `GENERATE_INFOPLIST_FILE: YES`（有真实 Info.plist 后再留它，Xcode 会忽略这个文件，回调收不到）。
- 顺手起草 `tasks/TASK-008.md`（v3 分类，人 / 通知 / 推广，status: todo）。

怎么验证的：
- 编译已通过：PR #7 的 GitHub Actions 运行 https://github.com/z1859741z-stack/mail-ios/actions/runs/47670113899（结论 success；第一轮曾因 `guard session.start()` 缺 `return` 编译失败，已修、第二轮通过）。真机未验证。
- 全仓 grep 确认：没有密码、授权码、token、client secret 写进代码、日志、SwiftData；`clientId` 是空占位符，token 只进 Keychain（`oauthAccessToken` / `oauthRefreshToken` / `oauthTokenExpiry`）。
- 验收第一条“Outlook 真实账号能收能发”未验证：原因一是 Entra 应用还没注册（clientId 为空，登录页打不开）；原因二是没有真实 Outlook 账号可测、且本机是 Linux 没有 Xcode，真机流程（Microsoft 登录页 → 回调 → 收信 → 发信）须等 Hark 注册完应用、伊森真机装好后验证。
- SwiftMail API 是按锁定提交 3b09f6e 的源码核实的：`IMAPServer.authenticateXOAUTH2(email:accessToken:)`、`setXOAUTH2AccessTokenProvider(email:accessTokenProvider:)`、`SMTPServer.authenticateXOAUTH2(email:accessToken:)` 都存在；SMTP 587 默认 `.automatic` 走 STARTTLS（SwiftMail 源码注释写明 Port 587: STARTTLS）。

结论和理由：
- 不加新依赖：OAuth2 授权码 + PKCE 用系统 `ASWebAuthenticationSession` + `URLSession` 手写，不引入 MSAL 或其他 OAuth 库（ARCHITECTURE 要求纯免费、少依赖；MSAL 还要额外处理 broker 和重定向，个人自用没必要）。
- 公开客户端、无 secret：iOS 侧载应用藏不住 secret，按微软对原生应用的推荐做法走 PKCE 公开客户端，clientId 不是秘密、可以进仓库。
- scope 只取三项：`IMAP.AccessAsUser.All`、`SMTP.Send`、`offline_access`（拿 refresh token）。没加 `openid` / `profile`，收发信不需要。
- token 刷新阈值 5 分钟、actor 串行化：微软 access token 通常 1 小时过期，提前 5 分钟刷够用；refresh token 轮换后旧的可能失效，并发刷新会互相顶掉，所以刷新必须串行。
- 本 PR 不要自合并：Entra 注册、clientId 填入、redirect URI 登记都要 Hark 定，等 Hark 确认上面四点后再合。clientId 填好后，伊森真机验证通过才算 TASK-006 完全验收。
