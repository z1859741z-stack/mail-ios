status: doing

# TASK-022 已读 / 星标状态同步到服务器（IMAP flags）

背景：TASK-014 的星标切换和现有的标已读都只改本地内存 + SwiftData 缓存，不动服务器；在网页端或别的客户端看，已读/星标状态对不上。按 ARCHITECTURE.md「冲突规则：服务器为准」，本地先乐观更新、服务器失败再回滚并轻提示（与 TASK-014 删除同一套做法）。

## 要做
1. `MailStore.markRead`：本地改完后，后台把 `\Seen` 加到服务器（真实账号、有 imapUID 的才做；演示/示例邮件不做）。失败：本地 isRead 回滚 + 轻提示（复用 `deleteError` 那套 toast，或另起一个同类提示）。
2. `MailStore.toggleStar`：同理，星标开 → 服务器加 `\Flagged`，关 → 去掉 `\Flagged`。
3. `SwiftMailProvider` 加一个方法（如 `setFlags(uid:flags:operation:)`），用 SwiftMail 1.18.0 现成的 `server.store(flags:on:operation:)`（`Flag`、`.add` / `.remove` 都已验证存在），先 `selectMailbox("INBOX")` 再 STORE，UID 定位。
4. 打开详情即标已读的路径也走同一条（详情页打开时调的 `markRead` 已是同一方法，确认一下即可）。
5. CI 绿，不加依赖；凭据只走 Keychain。

## 验收
- 真机/真账号：QQ 或 Gmail 网页端看，已读和星标状态与 App 里一致；断网时失败回滚、界面不卡。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（失败回滚的提示文案、是否与 TASK-016 的同步冲突规则合并不由本任务定）。

## 汇报

续做（2026-12-07 06:35 运行）：Hark 2026-12-07 05:20 更新 README「当前顺序」，写明「PR #14/#16 的 022/025 照常合并」，按此恢复 TASK-022：按编译器原话把追溯一致性改成 `@unchecked Sendable`（一个词），重推等 CI。若 CI 绿，按流程改 review、由下一轮合并。

给 Hark：TASK-022 已按规则改 blocked、停手。下面两个 CI 失败和编译器给的下一步都在这里，等 Hark 定夺（或直接按第 2 条改一个词重推）。

改了哪些文件（代码本身都已推到本分支 PR #14）：
- `Core/Mail/SwiftMailProvider.swift`：新增 `setFlags(uid:flags:operation:)`，用 SwiftMail 1.18.0（钉住的提交 3b09f6e）实测存在的 `server.store(flags:on:operation:)`，先 `selectMailbox("INBOX")` 再 STORE；`Flag`（.seen / .flagged）与 `StoreData.StoreType`（.add / .remove / .replace）都已在库源码里核实。
- `Core/Mail/MailStore.swift`：`markRead` / `toggleStar` 本地改完后，后台同步 `\Seen` / `\Flagged` 到服务器，失败回滚本地 + 缓存 + 轻提示（新增 `flagError`，5 秒自动消失，与 `deleteError` 同一套做法）；演示/示例邮件不同步（无 imapUID 或无真实 provider 时跳过）；已是已读时不再重复同步。
- `Features/Inbox/InboxView.swift`：底部 toast 加 `flagError` 分支。
- `Features/Message/MessageDetailView.swift`：详情页 `.task` 里补上 `store.markRead(message)`（打开详情即标已读，走同一条路）。
- `tasks/TASK-024.md`：顺手起草（同步失败的操作下次联网时重试，status: todo）。

两次 CI 失败（都卡在同一个点，本任务按规则停手）：
1. 第一次（run 47697269112）：`SwiftMailProvider.swift:189:30: error: sending 'operation' risks causing data races`——`IMAPServer` 是 actor，`store` 的 `operation` 参数（`StoreData.StoreType`）没声明 Sendable，Swift 6 拦住。
2. 第二次（run 47698632112）：按上面修的 `extension StoreData.StoreType: Sendable {}` 被拒——`error: conformance to 'Sendable' must occur in the same source file as enum 'StoreType'; use '@unchecked Sendable' for retroactive conformance`。

下一步（编译器原话，尚未动手）：把追溯一致性改成 `extension StoreData.StoreType: @unchecked Sendable {}`。`StoreType` 只是三个无关联值的 case，跨 actor 传值是安全的；SwiftMail 钉住了提交，若以后升级库版本自带了 Sendable，这里会报重复一致性，到时删掉这段即可。

怎么验证的：
- 编译未通过（PR #14 的 GitHub Actions 两次红，运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47697269112、https://github.com/z1859741z-stack/mail-ios/actions/runs/47698632112），真机未验证。
- SwiftMail API 是在钉住的提交上核实的：`Flag`（`public enum Flag: Sendable`）、`store(flags:on:operation:)`、`StoreData.StoreType`（.add / .remove / .replace）都存在；`IMAPServer` 是 `public actor`。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机/真账号验证）：QQ / Gmail 网页端看，已读和星标状态与 App 里一致；断网时失败回滚、界面不卡；演示模式下不发起任何网络请求；详情页打开即标已读。

不确定的地方（问 Hark）：
1. 是否接受 `@unchecked Sendable` 追溯一致性这一修法（见上），还是 Hark 想换别的路（比如让 SwiftMail 上游补 Sendable，太慢；或本任务改方案）。
2. 详情页打开即标已读：任务文件第 4 条写的是「详情页打开时调的 markRead 已是同一方法，确认一下即可」，但核查发现之前详情页打开并不标已读（MessageDetailView 里根本没调 markRead），本任务已补上这一行；若 Hark 不想要打开即标已读，请说一声，我再去掉。
3. 连续两次快速切换星标，两次同步任务可能乱序完成（后发的先回、先发的后回），回滚时按最后一次操作的期望值显式写回（`messages[i].isStarred = !starred`），但极端时序下仍可能和服务器差一次；是否需要按 TASK-024 的队列串行化，请 Hark 定。
4. 失败回滚的提示文案目前是「标已读失败，已恢复未读状态」「星标同步失败，已取消星标」「取消星标失败，已恢复星标」，是否合适请 Hark 定。
