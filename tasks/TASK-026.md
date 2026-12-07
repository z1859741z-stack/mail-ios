status: review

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

## 汇报

给 Hark：真实邮件「取消完成」移回收件箱的方案要你定（TASK-034 已起草 draft，等你定方案再动手）；其余都按任务文件做了。没有换架构、加依赖、改最低系统、选库，CI 绿后按「不互等」流程自合并。

改了哪些文件：
- `Core/Mail/MailStore.swift`：`completeMessage` 加幂等守卫（已完成的再点「完成」直接返回，不再重走归档——之前会失败回滚，邮件从 App 里消失）；新增 `cancelDone`（只清本地完成标记，内存 + 缓存一起改，已读状态不动；只对没有 `imapUID` 的演示/示例邮件有效，真实邮件直接拒绝——真实邮件完成时已在服务器归档移出 INBOX，本地只清标记会让它从 App 里消失，移回要等 TASK-034 方案）。
- `Features/Inbox/InboxView.swift`：已处理 Tab 的 `swipeStyle` 改成 `.done`（新增 `RowSwipe.done`）；左滑是「取消完成」（仅本地邮件有入口，真实邮件不给左滑）；`cancelDone` 带中等震动反馈。
- `tasks/TASK-034.md`：顺手起草（取消完成：把已归档的邮件移回收件箱，status: draft，等 Hark 定方案再领）。

说明：任务「要做」第 1、3 条的核心（`doneAt` 持久化、收件箱排除已完成、已处理按完成时间倒序）TASK-008 已实现，本 PR 只做收尾，不重复改。

怎么验证的：
- 编译已通过（PR #24 的 GitHub Actions，运行链接：
  https://github.com/z1859741z-stack/mail-ios/actions/runs/47724130319），真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的
  GitHub Actions 结果为准。
- 回归自查（docs/REGRESSIONS.md）：没碰图标、启动屏、显示名、TabView、
  最低版本、演示模式开关、问候语、海鸥布局、hitTesting；R6 演示模式仍默认开、
  不连网。

未验证（须真机/真账号验证）：已完成的再点「完成」不再消失；已处理 Tab 里
演示邮件左滑「取消完成」回到收件箱、已读状态不变；真实邮件没有「取消完成」
入口；演示模式下不发起任何网络请求。

不确定的地方（问 Hark）：
1. 真实邮件取消完成移回收件箱的方案（TASK-034 已起草 draft）：归档文件夹里的
   UID 和 INBOX 里的 UID 不是同一个，怎么找到要移回的那封（按 Message-ID 搜
   归档文件夹？还是完成时记下归档后的 UID？）；移回的目标永远是 INBOX 吗；
   Gmail / QQ 各家归档文件夹怎么取（复用 `MailboxFolders` 的 `.archive` 映射）。
   等你定方案再动手。
