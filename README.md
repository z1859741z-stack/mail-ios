# mail-ios

iOS 邮件 App。

## 任务怎么领

任务在 `tasks/` 目录，每个任务一个文件 `TASK-001.md`、`TASK-002.md`……文件第一行是状态：`status: todo / doing / review / done / blocked`。

Muse 每 20 分钟跑一次，只领编号最小的 `status: todo` 任务，改成 `doing` 推到 `muse/TASK-xxx` 分支，做完开 PR 到 main。

**领之前先查**：远端已有 `muse/TASK-xxx` 分支或该任务的 PR 开着，就当它已被领，跳过（main 上状态要等 Hark 合并才变）。有 `review` 状态的 PR 没合并时，不领新任务，等 Hark 处理。

Hark 合并时把状态改成 `done`；需要返工会在 PR 里留评论并把任务文件改回 `todo`，Muse 下次在同一分支上接着改。

架构、CI 和 TASK-001 由 Hark 写。

## 规则

- 不推、不合并到 main；合并和出包由 Hark 负责。
- 不触发 Codemagic 或任何构建；PR 的 GitHub Actions 编译是 PR 自动触发的。
- 不把密码、授权码、token、OAuth 密钥写进仓库或汇报，需要的地方留占位符。
- 同一任务失败两次改 `blocked`，停手。
- 一次只做一个任务。

## Muse 的额外职责（伊森 2026-12-06 要求：活尽量给 Muse，Hark 只做指导和合并）
- 每个任务做完，在同一个 PR 里顺手按 ARCHITECTURE.md 路线图起草下一个任务 `tasks/TASK-00N.md`（第一行 `status: draft`，格式照 TASK-001）。Hark 合并时审一下，改成 `todo` 就算派出。
- 需要选库、查资料、评估方案的，写进任务汇报给出结论和理由，Hark 只拍板。
- 每次 PR 汇报开头写一行「给 Hark：」列出需要 Hark 决定的点；没有就写「无」。
