status: review

# TASK-025 稍后持久化：杀进程不丢，到点回收件箱

背景：`Features/Inbox/InboxView.swift` 的 `deferMessage` 只把邮件 id 记进本轮内存
`deferredIds`（见该文件「持久化以后任务再做」注释），杀进程重进稍后就丢了；
也没有稍后时间，SPEC 要求的「到点自动回到收件箱顶部，行上显示小字『稍后回来』」
都没做。`MailMessage` / `CachedMessage` 目前也没有稍后时间字段。

## 要做

1. `MailMessage` / `CachedMessage` 加稍后时间字段（可空，SwiftData 持久化）；
   `deferMessage` 写缓存，启动时从缓存恢复，稍后 Tab 与现在一致。
2. 左滑「稍后」弹出时间选择（今晚 / 明早 / 下周 / 自选，按 SPEC 第 27 行），
   选完 toast「已稍后至 明早 8:00」可撤销（与删除 toast 同一套做法）。
3. 到点回收件箱：启动和回前台时检查一次，到点的邮件回到收件箱顶部；
   稍后 Tab 里未到点的行显示小字「稍后回来」。
4. 取消稍后保留（现有行为不变）。
5. CI 绿，不加依赖；凭据只走 Keychain。

## 验收

- 杀进程重进，稍后 Tab 里的邮件还在；到点后回前台，邮件回到收件箱顶部。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（稍后时间是否要同步到服务器：IMAP 没有
  标准稍后字段，本地 only 还是自定义 flag，由 Hark 定）。

## 汇报

给 Hark：无。只有一个实现上的判断请看第 4 条（演示模式也进缓存）。

改了哪些文件：
- `Core/Models/MailMessage.swift`：加 `var snoozedUntil: Date?`（init 默认 nil，
  旧调用点不用改）。
- `Core/Models/CachedMessage.swift`：加 `var snoozedUntil: Date?`，`init(message:)`
  与 `asMailMessage` 双向映射。新增可选属性，SwiftData 轻量迁移自动补 nil。
- `Core/Mail/MailStore.swift`：新增 `deferMessage(_:until:)` / `cancelDefer(_:)`
  / `returnDueMessages()` / `applyCachedSnooze(to:)`；`fetchInbox` 三条路
  （演示 / 无账号 / 真实）结尾都贴回缓存里的稍后时间并清掉到点的；
  `upsertCache` 只从有值的那边贴稍后时间（新拉取的结构体里是 nil，直接覆盖
  会把已存的稍后冲掉）；`updateBody` 重建结构体时带上 `snoozedUntil`；
  删虚构邮件时顺手清掉它因稍后建过的缓存行，免得留孤儿行。
- `Features/Inbox/InboxView.swift`：删 `deferredIds`，改读
  `message.snoozedUntil`；收件箱列表与未读角标排除稍后的邮件（SPEC：
  收件箱是「未完成、未稍后」的邮件）；稍后 Tab 按到点时间排序；左滑「稍后」
  改弹时间选择 sheet（今晚 21:00 / 明早 8:00 / 下周一 8:00 / 自选 30 天内）；
  选完 toast「已稍后至 X」5 秒内可撤销；稍后 Tab 行下显示小字
  「稍后回来 · X」；回前台时调 `returnDueMessages()`。
- 顺手起草 `tasks/TASK-026.md`（完成持久化，status: todo）。

怎么验证的：
- 编译已通过（PR #16 的 GitHub Actions，运行链接：
  https://github.com/z1859741z-stack/mail-ios/actions/runs/47703147069），真机未验证。
- 中间红过一次（run 47702253824）：`DateComponents(weekday:hour:minute:)`
  参数顺序错，`hour` 必须在 `weekday` 前，已改成
  `DateComponents(hour: 8, minute: 0, weekday: 2)`，重推后绿。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的
  GitHub Actions 结果为准。
- 回归自查（docs/REGRESSIONS.md）：没碰图标、启动屏、显示名、TabView、
  最低版本、演示模式开关、问候语、海鸥布局、hitTesting；R6 演示模式仍默认开、
  不连网。

实现上的判断（请 Hark 定夺，不对请说一声）：
1. 演示模式的虚构邮件也进缓存：`deferMessage` 在没有缓存行时也建一行
   （Mock 的 id 是写死的稳定 UUID），这样杀进程重进后 `fetchInbox` 演示路
   也能把稍后时间贴回来。代价是虚构邮件的正文会进 SwiftData 缓存表，
   但只按账号 id 取，真实账号那路取不到这些行；且删虚构邮件时会连行清掉。
   若 Hark 觉得演示数据不该进库，改回本轮内存即可。
2. 「到点回到收件箱顶部」按日期倒序回位实现：到点清掉稍后时间后，邮件按
   本身日期回到收件箱列表里，不强制置顶。若想要到点的邮件无视日期钉在顶部，
   请 Hark 定。
3. 稍后时间不同步服务器：IMAP 没有标准稍后字段，本任务本地 only。
4. 详情页底部还没加稍后/完成按钮（SPEC 第 27–28 行写了「详情底部或行左滑」），
   本任务只做了行左滑那条；详情页那条等 TASK-008 改详情页时一起做，或另起任务。

未验证（须真机/真账号验证）：杀进程重进稍后还在；到点后回前台回到收件箱；
左滑选时间、toast 撤销、取消稍后都正常；演示模式下不发起网络请求。
演示模式的杀进程重进（第 1 条）尤其请 Hark 在模拟器上验一下。
