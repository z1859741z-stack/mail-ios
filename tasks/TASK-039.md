status: review

# TASK-039 订阅判定补齐：List-Id / Precedence: bulk / noreply 发件人

背景：docs/design/SPEC.md 分组规则：有 List-Unsubscribe / List-Id / Precedence: bulk / noreply 发件人 → 订阅；其余 → 来信。TASK-037 只做了 List-Unsubscribe 这一条，本任务补齐其余三条。

## 要做
1. 在 TASK-037 的 List-Unsubscribe 判定基础上补：有 List-Id 头、或 Precedence: bulk 头、或发件人是 noreply 类地址的邮件归为订阅（与现有启发式叠加：任一命中即订阅，还是头优先，由实现定，写进汇报）。
2. 只影响分类显示（TASK-010 的分类筛选与收件箱「订阅」分组），不动缓存结构、不重拉。
3. 演示/虚构邮件不受影响（没有这些头的按老规则）。
4. CI 绿，不加依赖；用户可见文字一律中文。

## 验收
- 带 List-Id / Precedence: bulk 头、或 noreply 发件人的营销邮件进「订阅」，不带头的真人来信仍在「来信」。
- 分类筛选与之前一致，无回归。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了哪些文件：
- `Core/Models/MailMessage.swift`：加 `hasListId`、`hasPrecedenceBulk` 两个 Bool（默认 false，只在内存里，缓存不存，下次同步重取，和 `hasListUnsubscribe` 同款）。
- `Core/Mail/SwiftMailProvider.swift`：`fetchInboxPage` 的 `headerFields` 从 `["List-Unsubscribe"]` 改成三个头；`resolveInfo` 补取时也带三个头（否则重启后补取的邮件丢订阅标记）；`mailMessage(from:)` 读 `additionalFields["list-id"]`（值非空即信号）和 `["precedence"]`（去空白转小写后 == "bulk"）。
- `Core/Mail/MessageClassification.swift`：`isSubscription` 任一命中即订阅（四个信号）；`category()` 里新头信号放最后，和 List-Unsubscribe 同一条规则。
- `Core/Mail/MailStore.swift`：`updateBody`、`updateSnippet` 重建时带上两个新标记（免得调一次就丢）；`hasListUnsubscribe` 同样会丢，见 TASK-049，不在这里改。
- `tasks/TASK-050.md`：新起草，`status: todo`（搜索结果关键词高亮）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47755237427/job/146416966915 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- SPEC 分组规则（`docs/design/SPEC.md` 第 15 行）核实过：有 List-Unsubscribe / List-Id / Precedence: bulk / noreply 发件人 → 订阅。
- noreply 核实：`isSubscriptionSender` 本来就含 noreply / no-reply / no_reply（contains 判断），所以 `isSubscription` 里 noreply 早就命中，本任务没另加代码。注意三分类里 noreply 本地部分仍走「通知」（`isNotificationLocalPart`），这是 TASK-010 的既有规则，本任务没动。
- Precedence 只认 bulk：SPEC 只写了 bulk；`junk` / `list` 没认（实现定的口径，写进汇报）。
- 只取三个头：没取 List-Unsubscribe-Post / Auto-Submitted（SwiftMail 的 `newsletterHeaderFields` 里有，但任务只要这两条）。
- 演示邮件：MockMailProvider 构造时新字段默认 false，按老规则；缓存结构没动（CachedMessage 不存新字段）。
- 自查 REGRESSIONS.md（R1–R12）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；分类只多了两个头信号，顺序保守（放最后），银行/运营商通知、已回复地址的判定一字未动。

未验证（须真机）：
- 带 List-Id / Precedence: bulk 头的营销邮件进「订阅」；不带头的真人来信仍在「来信」。
- 银行/运营商通知即使带这些头仍是通知（分类顺序未变，但须真机回归）。
