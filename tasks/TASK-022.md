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
