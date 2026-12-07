status: review

# TASK-018 v3 后台刷新：定期同步收件箱

> 按 ARCHITECTURE.md 路线图 v3 打磨。排在 TASK-010（分类）、TASK-011（搜索）之后。

1. 用 BGAppRefreshTask（系统框架，不加依赖）定期拉取各账号收件箱：有新邮件时发本地通知（标题发件人+主题，不含正文内容），点通知进对应邮件详情。
2. 刷新间隔、流量策略走系统调度，不自己保活；App 被杀后下次打开照常同步，不丢邮件。
3. 设置里加「后台刷新」开关（默认开），关了就不注册任务。
4. CI 绿，不加依赖；真机验证（后台任务触发时机由系统定，需 Hark 或伊森在真机上观察）。

## 汇报

给 Hark：通知权限在首次启动（开关默认开）时问一次；若想改成用户进设置页时再问，我另改（不堵本轮合并）。

改了哪些文件：
- `Core/Mail/BackgroundRefresh.swift`（新）：`BackgroundRefreshManager`。`BGTaskScheduler` 注册在 App 启动时同步做、`BGAppRefreshTaskRequest`（最早 15 分钟后，具体时机系统定）、每次任务先排下一次再同步；同步前快照缓存 id，同步后新到的未读邮件发本地通知（标题发件人、正文主题，不含正文内容；每封一个通知，最多 5 条，超了只发最新的 5 封；同一账号的通知按 `threadIdentifier` 分组）；点通知把邮件 id 写进 store，`InboxView` 打开详情；过期处理：取消刷新、`setTaskCompleted(success: false)`，且只调一次。`BGTask` 不是 Sendable，包了一层 `@unchecked Sendable`，只在主线程碰它。
- `Core/Mail/MailStore.swift`：新增 `pendingDeepLinkMessageId`（点通知进详情用）；新增 `cachedMessageIds()`（已缓存邮件 id 快照，同步后对比出新邮件）。
- `App/MailAppApp.swift`：启动时注册后台任务（`register` 在 `init` 里同步调）；UserDefaults 注册 `backgroundRefreshEnabled` 默认 true。
- `Features/Accounts/AccountsView.swift`：设置页新增「后台刷新」开关（默认开）+ 说明；开关变化时调度/取消任务、要通知权限。
- `Features/Inbox/InboxView.swift`：点通知进详情（`pendingDeepLinkMessageId` 有值且邮件已进列表时切回收件箱 Tab 并打开详情；冷启动同步没跑完时等下次 `messages` 变化再试）。
- `project.yml`：Info.plist 加 `UIBackgroundModes`（fetch）与 `BGTaskSchedulerPermittedIdentifiers`（`com.z1859741z.mailapp.refresh`）。
- `tasks/TASK-032.md`：顺手起草（App 图标角标：未读数跟后台刷新走，status: todo）。

怎么验证的：
- 编译已通过（PR #22 的 GitHub Actions，运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47719869373），真机未验证。CI 红过两次：第一次 static `shared` 从非隔离上下文引用（改 `nonisolated`）；第二次 `BGTask` 发进 `@MainActor` Task 涉数据竞争（装箱 + `handle` 改非隔离）。
- 回归自查（docs/REGRESSIONS.md）：R1–R10 都没碰——图标、Info.plist 的 `UILaunchScreen` 与显示名「邮箱」、原生 TabView（`tabBarMinimizeBehavior` 还在）、最低 iOS 26、`demoMode` 默认 true、问候语、海鸥布局、账号胶囊、开屏覆盖层都没动；`project.yml` 只加了两个 Info.plist 键，没删原有键。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机验证）：
- 真机上：后台任务是否按系统调度触发（时机由系统定，需观察几天）、有新邮件时通知是否弹出（标题发件人、正文主题）、点通知是否进对应详情、关掉开关后不再后台同步、杀进程后下次打开照常同步。
- 通知权限弹框时机：首次启动问一次，是否合适。
- 后台同步与前台同步同时跑时是否冲突（两边都调 `fetchInbox`，现有代码本来也没防重入）。
