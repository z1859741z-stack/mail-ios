status: review

# TASK-049 打开详情（调 fetchBody）后订阅分组丢失：updateBody 丢了 hasListUnsubscribe

背景：TASK-045 写 updateSnippet 时发现，`MailStore.updateBody` 重建 MailMessage 时没传 `hasListUnsubscribe`（默认 false）。订阅判定（MessageClassification）读的就是这个标记：带 List-Unsubscribe 头的订阅邮件一旦走了 fetchBody → updateBody，标记就丢了，下次同步前会从「订阅」分组里掉出来，详情页的退订入口（TASK-047）也可能跟着消失。现状：`store.fetchBody` 目前暂无界面调用方（详情页走 fetchMessageDetail），所以是潜伏 bug，不是现网故障；但 updateBody 本身就是错的，迟早有人踩到。

## 要做
1. `updateBody` 重建 MailMessage 时传 `hasListUnsubscribe: 旧值`。
2. 顺手 grep 全仓其他重建 MailMessage 的地方（`updateSnippet` 已传，`mailMessage(from:)` 已传，`CachedMessage` 重建时缓存里本来就不存它、下次同步重取，不用动），有丢字段的一并补齐。
3. CI 绿，不加依赖。

## 验收标准
- 带 List-Unsubscribe 头的订阅邮件，调一次 fetchBody 后仍在「订阅」分组。
- 其余字段（稍后、完成、星标、已读）调 fetchBody 后不变。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了哪些文件：
- Core/Mail/MailStore.swift：updateBody 重建 MailMessage 时补传 `hasListUnsubscribe: 旧值`，并把原来那句「见 TASK-049，不在这里改」的注释改掉。
- 顺手 grep 全仓其他重建 MailMessage 的地方：updateSnippet 已传三个订阅标记，SwiftMailProvider.mailMessage(from:) 已传，CachedMessage.asMailMessage 缓存里本来就不存它、下次同步重取，按任务说明不动；MockMailProvider 是演示数据构造，不重建现有邮件，不动。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47777566093/job/146488391421（build pass，6m34s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机 / 真账号）：带 List-Unsubscribe 头的订阅邮件，调一次 fetchBody 后仍在「订阅」分组；其余字段（稍后、完成、星标、已读）调 fetchBody 后不变。注：store.fetchBody 目前暂无界面调用方（详情页走 fetchMessageDetail），所以是潜伏 bug 修复，无法在界面上直接点出来验证。
