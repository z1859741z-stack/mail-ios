status: doing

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
