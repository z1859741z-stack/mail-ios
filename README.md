# mail-ios

iOS 邮件 App。

## 任务怎么领（2026-12-06 改为不互等）

任务在 `tasks/`，每个一个文件，第一行是状态：`todo / doing / review / done / blocked`。

Muse 每 20 分钟跑一次：
1. 有自己开着的 PR：若 CI 绿，**自己 squash 合并到 main**，把该任务改 `done`，删分支；CI 红就接着修。
2. 然后领编号最小的 `status: todo` 任务，在 `muse/TASK-xxx` 分支上做，做完开 PR。
3. 每个任务做完，在同一个 PR 里起草下一个任务，**直接写 `status: todo`**，这样下一轮不用等任何人。
4. 远端已有该任务的分支或 PR 就算已领，别重复领。

Hark 不再挡在合并前：Hark 事后审已合并的代码，有问题就新开修复任务（`todo`）或在 PR 下留评论；Muse 看到 Hark 的评论或修复任务优先处理。
需要 Hark 拍板的（换架构、加依赖、改最低系统、选库）写在 PR 汇报首行「给 Hark：」，**这种 PR 不要自合并**，等 Hark 合。

## 规则

- 不直接推 main；只通过 CI 绿的 PR 合并。出包由 Hark 负责。
- 不触发 Codemagic 或任何构建；PR 的 GitHub Actions 编译是 PR 自动触发的。
- 不把密码、授权码、token、OAuth 密钥写进仓库或汇报，需要的地方留占位符。
- 同一任务失败两次改 `blocked`，停手。
- 一次只做一个任务。

## Muse 的额外职责
- 需要选库、查资料、评估方案的，写进任务汇报给出结论和理由。
- 汇报开头一行「给 Hark：」列出要 Hark 决定的点，没有写「无」。
