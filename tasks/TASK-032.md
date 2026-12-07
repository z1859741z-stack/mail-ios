status: doing

# TASK-032 App 图标角标：未读数跟后台刷新走

背景：TASK-018 做了后台刷新 + 新邮件通知，但桌面 App 图标上没有未读角标；用户不点开 App 就不知道有多少未读。iOS 原生邮件 App 都是角标 + 通知一起给。

## 要做
1. 后台刷新（TASK-018 的 performRefresh）同步完后，按 SwiftData 缓存里的未读数更新角标（`UNUserNotificationCenter.current().setBadgeCount(...)`，iOS 17+ API；演示模式不碰角标）。
2. 前台同步后也更新角标（`MailStore.syncInbox` 完成后同一处算；演示模式不碰角标）。
3. 用户标已读 / 完成 / 删除后，角标跟着变（本地状态变化后重算；别每封都调系统 API，数量没变时不调）。
4. 通知授权要加上 `.badge`（TASK-018 只申请了 `.alert`、`.sound`），否则角标出不来。
5. CI 绿，不加依赖；真机验证（角标数字对不对、杀进程后还在不在）。

## 验收标准
- 有未读时图标角标 = 缓存未读数；全读完角标清掉。
- 演示模式下角标不动（不把虚构邮件数写上去）。
- CI 绿，不加依赖。
