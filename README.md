# mail-ios

iOS 邮件 App。

## 任务怎么领

任务在 `tasks/` 目录，每个任务一个文件 `TASK-001.md`、`TASK-002.md`……文件第一行是状态：`status: todo / doing / review / done / blocked`。

Muse 每 20 分钟跑一次，只领编号最小的 `status: todo` 任务，改成 `doing` 推到 `muse/TASK-xxx` 分支，做完开 PR 到 main。

架构、CI 和 TASK-001 由 Hark 写。

## 规则

- 不推、不合并到 main；合并和出包由 Hark 负责。
- 不触发 Codemagic 或任何构建；PR 的 GitHub Actions 编译是 PR 自动触发的。
- 不把密码、授权码、token、OAuth 密钥写进仓库或汇报，需要的地方留占位符。
- 同一任务失败两次改 `blocked`，停手。
- 一次只做一个任务。
