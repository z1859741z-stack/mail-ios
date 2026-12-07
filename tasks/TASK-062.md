status: todo

# TASK-062 已处理 Tab 的邮件允许稍后（等 Hark 定）

背景：TASK-059 核对筛选逻辑后决定已处理 Tab 的长按菜单不给「稍后」：
`store.deferMessage` 只设 `snoozedUntil`、不清 `isCompleted`，
`deferredMessages` 的筛选也不排除已完成——给了会让同一封同时出现在
「稍后」和「已处理」两个 Tab，到点回来也还是已完成，等于没稍后。

## 要做
1. 等 Hark 在 TASK-059 汇报里定：已处理 Tab 的邮件要不要给「稍后」。
2. 如果定给：改 `store.deferMessage`（或另起方法），稍后已完成的邮件时
   同时清 `isCompleted` / `doneAt`（等于取消完成 + 稍后，到点回
   收件箱）；`deferredMessages` 仍只按 `snoozedUntil` 筛，不用改；
   长按菜单里已处理行恢复「稍后」项。注意真实已归档的邮件（有 imapUID）
   取消完成有 TASK-026 那个坑（服务器上已移出 INBOX，本地清标记会让它
   消失），这点先写进汇报问 Hark，不要猜。
3. 如果定不给：把本任务改成 blocked / 关闭，理由写进汇报。
4. CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准
- Hark 定了给：已处理 Tab 的邮件长按选稍后，到点后回收件箱，不再同时出现在两个 Tab。
- Hark 定了不给：本任务关闭，不留尾巴。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
