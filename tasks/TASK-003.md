status: doing

# TASK-003 v1 真 IMAP 收信：QQ + Gmail，凭据存 Keychain

背景：按 ARCHITECTURE.md 路线图 v1，Mock 数据换成真实收信。QQ 邮箱（imap.qq.com:993，授权码）+ Gmail（imap.gmail.com:993，应用专用密码）。密码/授权码/应用专用密码只进 Keychain，绝不进 SwiftData、日志、仓库。

## 要做
1. IMAP 库选型：用哪个库（或手写最小 IMAP 客户端）由 Hark 定，选型写进汇报；不引入付费服务、付费 SDK 或需要付费账号的依赖。
2. 实现真实的 `MailProvider`（收件箱列表、取正文），接进 `InboxView` / `MessageDetailView`，`MockMailProvider` 保留作无账号时的回退。
3. 账号添加页（`Features/Accounts/`）：输邮箱地址 + 授权码/应用专用密码，保存前先连 IMAP 验证，凭据只写 Keychain（`Core/Security/` 封装）。
4. 邮件头/正文缓存进 SwiftData（见 ARCHITECTURE.md），离线可看已收邮件。
5. CI 编译通过；最低 iOS 18.0 不变，新增 API 有 iOS 18 之后的要包 `#available` 并回退；液态玻璃继续走 `Core/UI/AdaptiveGlass.swift` 的封装，别裸用 `.glassEffect` / `.buttonStyle(.glass)`。

## 验收
- QQ 和 Gmail 各加一个真实账号能收到收件箱列表、打开正文。
- 凭据只在 Keychain，全仓 grep 不到写进代码、日志、SwiftData 的密码/授权码/token。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
