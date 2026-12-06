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

## 汇报
给 Hark：IMAP 库选型请定。推荐 SwiftMail（理由见下），备选 NIOIMAP 直用、手写最小客户端。定下后 Muse 再接真实 MailProvider、账号添加页、SwiftData 缓存。这个 PR 不要自合并，等 Hark 合。

- 库选型评估（2026-12-06 核实，都是免费开源、无付费 SDK、无需付费账号）：
  1. Cocoanetics/SwiftMail（推荐）：BSD-2-Clause，最新 1.18.0（2026-11-21），最后提交 2026-12-01，持续维护。基于 Apple 的 NIOIMAP + NIO SMTP 包了一层 async/await 的 actor（`IMAPServer` / `SMTPServer`），IMAP 和 SMTP 一套依赖全包，v1 收信 + TASK-004 发信都不用再选库。
  2. apple/swift-nio-imap（备选）：Apache-2.0，最新 0.5.0（2026-11-13），最后提交 2026-11-26，Apple 官方持续维护。IMAP4rev1 的官方 Swift 实现，分层好（NIOIMAPCore / NIOIMAP / IMAPCommands），新出的 IMAPCommands 是 async/await 风格；缺点是 0.x 版本、只管 IMAP 不管 SMTP，发信还得再选一次。
  3. 手写最小 IMAP 客户端（备选）：Network.framework 的 NWConnection + TLS 直连 993 端口，零依赖、完全可控；缺点是要自己写 IMAP 状态机 + MIME 解析，工作量大、容易漏边界情况，只建议库实在不合适时再考虑。
  4. MailCore2（不用）：最后更新 2020 年，构建问题多，已过时。
- 改了哪些文件：
  - 新增 `Core/Security/KeychainStore.swift`：凭据只进 Keychain 的封装（`save` / `fetch` / `delete` / `deleteAll`，service 与账号 id 绑定，QQ 授权码 / Gmail 应用专用密码收发共用一份；不存在删了也算成功；不写日志、不碰 SwiftData）。
  - 新增 `tasks/TASK-004.md`（status: todo，v1 SMTP 发信草案；SMTP 选型跟本次决定走）。
- 怎么验证的：Keychain 封装只用 Security 框架系统 API，无第三方依赖；iOS 18 兼容（没用 iOS 18 之后 API）；全工程无凭据写入点（本次只新增封装，未接入 UI，仓库里没有任何密码/授权码/token）。
- 已实测：PR #3 的 GitHub Actions 编译通过（macOS 模拟器编译，不签名），运行链接 https://github.com/z1859741z-stack/mail-ios/actions/runs/47657450270。
- 未验证：真机未验证（本机 Linux 无 Xcode；Keychain 读写、QQ/Gmail 真实收信都需真机跑；真实收信还需等 Hark 定下库才能验证，验收里“各加一个真实账号能收到收件箱列表”本次未达成）。


## Hark 拍板（2026-12-06）
选 SwiftMail（Cocoanetics/SwiftMail，BSD-2，IMAP+SMTP 一套）。KeychainStore 已合并。请继续做第 2–4 项（真实 MailProvider、账号添加页、SwiftData 缓存），SMTP 发信（TASK-004）同用 SwiftMail。依赖要锁版本（1.18.0 起），确认 iOS 18 可编译；不行就写汇报「给 Hark：」。
