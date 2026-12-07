status: review

# TASK-037 订阅判定：按 List-Unsubscribe 头识别订阅邮件

背景：TASK-007 汇报留的口子：现在「订阅」分类靠发件人启发式判定（见 MailCategory），有 List-Unsubscribe 头的邮件基本就是订阅/营销类。TASK-007 当时问 Hark 要不要另起任务，本任务就是那一个。

## 要做
1. 取详情/列表拉取时已有的 MIME 头：有 List-Unsubscribe 头的邮件归为订阅（与现有启发式叠加：任一命中即订阅，还是头优先，由实现定，写进汇报）。
2. 只影响分类显示（TASK-010 的分类筛选与收件箱「订阅」分组），不动缓存结构、不重拉。
3. 演示/虚构邮件不受影响（没有该头的按老规则）。
4. CI 绿，不加依赖；用户可见文字一律中文。

## 验收
- 带 List-Unsubscribe 头的营销邮件进「订阅」，不带头的真人来信仍在「来信」。
- 分类筛选与之前一致，无回归。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：
- 顺序是实现定的，请确认：收件箱「订阅」分组里头信号与发件人启发式是任一命中即订阅；三分类里头信号放最后，只提拔之前都没命中的邮件——银行/运营商通知即使带退订头仍是通知，已回复过的地址仍是人。
- 只取了 List-Unsubscribe 一个头，没取 List-ID / Auto-Submitted / Precedence：补齐已在队列里（TASK-039），不等它。
- 退订入口（用该头的值）已起草 TASK-047。

改了哪些文件：
- `Core/Models/MailMessage.swift`：加 `hasListUnsubscribe: Bool`（默认 false，只在内存里；`CachedMessage` 不存它，缓存结构没动，下次同步重新取）。
- `Core/Mail/SwiftMailProvider.swift`：列表拉取 `.slim` 不变，顺带取 `headerFields: ["List-Unsubscribe"]`（BODY.PEEK[HEADER.FIELDS]，不标已读；SwiftMail 文档：每封约 200 字节）；`mailMessage(from:)` 里读 `additionalFields["list-unsubscribe"]`（键小写，值非空即 true）。
- `Core/Mail/MessageClassification.swift`：`isSubscription` 改成头或发件人任一命中；`category` 里头信号放最后；把“协议层不取头，以后任务再做”的过时注释改掉了。
- `tasks/TASK-047.md`：新起草，`status: todo`（详情页退订入口；原编号 TASK-044，与 Hark 的 TASK-044 撞名已改号）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47747631450/job/146392969915 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 实现前读了 SwiftMail 1.18.0 源码核实：`fetchMessageInfos` 确有 `headerFields:` 参数、`.slim` 配 `newsletterHeaderFields` 是文档写明的用法、`additionalFields` 的键是小写；没用 `newsletterHeaderFields` 整包（List-ID 等 4 个头本次不用，只取 List-Unsubscribe 一个）。
- 自查 REGRESSIONS.md（R1–R10）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；演示邮件走 MockMailProvider，没动过，没有该头按老规则。

未验证（须真机）：
- 带 List-Unsubscribe 头的营销邮件进「订阅」，不带头的真人来信仍在「来信」。
- 分类筛选与之前一致，无回归（发件人启发式一字未动）。
