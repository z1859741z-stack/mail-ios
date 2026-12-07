status: doing

# TASK-026 完成持久化：已处理 Tab 杀进程不丢

背景：`Features/Inbox/InboxView.swift` 的 `markDone` 只把邮件 id 记进本轮内存
`doneIds`（与 TASK-025 改掉之前的 `deferredIds` 同一套做法），杀进程重进，
已处理 Tab 就空了，邮件又回到收件箱。TASK-025 已把稍后改成 SwiftData 持久化，
完成照同一套做法。

## 要做

1. `MailMessage` / `CachedMessage` 加完成时间字段（`doneAt: Date?`，nil 表示
   未完成，SwiftData 持久化，参考 TASK-025 的 `snoozedUntil`）；`MailStore`
   加 `markDone` / `cancelDone`（内存 + 缓存一起改），`InboxView` 的
   `doneIds` 改成读这个标记。
2. 完成仍只标已读（服务器同步已在 TASK-022 做），不碰 IMAP 归档移走——
   服务器归档是 TASK-008 的范围，本任务不动。
3. 已完成的邮件不留在收件箱里（与稍后同一条 SPEC：收件箱是「未完成、
   未稍后」的邮件）；已处理 Tab 按完成时间倒序。
4. CI 绿，不加依赖；凭据只走 Keychain。

## 验收

- 杀进程重进，已处理 Tab 里的邮件还在，收件箱里不出现。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（完成是否也要同步到服务器：
  目前只有标已读同步，归档移走在 TASK-008，由 Hark 定本任务要不要先做本地 only）。
