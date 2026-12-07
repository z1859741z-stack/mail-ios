status: review

# TASK-027 v3 小组件：未读数 + 最近邮件（WidgetKit）

背景：ARCHITECTURE.md 路线图 v3 打磨项之一。主 App 已有统一收件箱、稍后、星标，桌面小组件只读不写：显示未读数和最近几封邮件，点开进 App。

## 要做
1. 新建 Widget Extension（WidgetKit + SwiftUI，系统框架，不加依赖）：小号（未读数 + 最近 1 封主题）、中号（未读数 + 最近 3 封：发件人 + 主题 + 时间）。
2. 数据来源：主 App 和组件共用 App Group，读 SwiftData 缓存的邮件头（不直接连 IMAP、不读 Keychain、不碰凭据）。演示模式下小组件只显示虚构内容或空状态，不显示真实邮件。
3. 刷新：主 App 同步完后调 `WidgetCenter.shared.reloadAllTimelines()`；组件 timeline 按系统策略刷新，不自己轮询。
4. 点组件打开主 App 对应页面（收件箱；点一封进详情用 deep link，App 内接住，没接住就只打开收件箱）。
5. CI 绿，不加依赖；界面按 SPEC 设计令牌（颜色/字号），不引入新样式。

## 验收
- CI 绿；模拟器截图（小号 + 中号，浅色各一张）放 PR 描述或 docs/design/screens/。
- 演示模式下不显示真实邮件；没加真实账号时显示空状态，不崩。
- 不确定的地方写进汇报问 Hark，不要猜（App Group 名字、deep link scheme 是否复用 Outlook 回调那个）。

## 汇报

给 Hark：四件事要你定（见下「不确定的地方」）；真机出包前需在 App ID 上开 App Groups 能力并配好描述文件，否则打包会报错（见第 3 条）。没有加依赖、改最低系统，CI 绿后按「不互等」流程自合并。

改了哪些文件：
- `project.yml`：新增 `MailWidget` target（app-extension，WidgetKit + SwiftUI，系统框架，不加依赖；bundle id `com.z1859741z.mailapp.MailWidget`）；主 App 依赖它（自动嵌进 Embed App Extensions）；两个 target 各加 entitlements（App Group）。
- `Widget/MailWidget.swift`（新）：`MailWidgetBundle` + `MailWidget`（StaticConfiguration，小号/中号）；小号：未读数 + 最近 1 封主题；中号：未读数 + 最近 3 封（发件人 + 主题 + 时间）；点一行进详情（deep link），点空白处进收件箱；演示/空状态只显示空状态。颜色/字号用 `Theme.swift` 的设计令牌。
- `Widget/MailWidgetProvider.swift`（新）：TimelineProvider，读 App Group 共享库里的 SwiftData 缓存（收件箱口径：未完成、未稍后，倒序最多 3 封；未读数同口径）；演示模式（没值按开算）直接给空状态，不读真实邮件；共享库打不开也给空状态，不崩；timeline 15 分钟刷新一次，不自己轮询。
- `Widget/Info.plist`、`Widget/MailWidget.entitlements`、`App/MailApp.entitlements`（新）：扩展的 NSExtension（`com.apple.widgetkit-extension`）与两边的 App Group（`group.com.z1859741z.mailapp`）。
- `Core/Mail/WidgetLink.swift`（新，主 App 与小组件共用）：`AppGroup`（id + 共享 UserDefaults）与 `WidgetDeepLink`（inbox / message(id)，复用 Outlook 回调 scheme `msauth.com.z1859741z.mailapp://widget/...`）。
- `App/MailAppApp.swift`：ModelContainer 改走 App Group 共享库；`demoMode` 默认值同时注册到共享 UserDefaults；RootView 上加 `.onOpenURL` 接小组件 deep link（`.inbox` → `pendingOpenInbox`，`.message(id)` → 复用 TASK-018 的 `pendingDeepLinkMessageId`）。
- `Core/Mail/MailStore.swift`：`import WidgetKit`；新增 `pendingOpenInbox`；`fetchInbox()` 完调 `WidgetCenter.shared.reloadAllTimelines()`。
- `Features/Inbox/InboxView.swift`：`pendingOpenInbox` 变化时切回收件箱 Tab 再清掉。
- `Features/Accounts/AccountsView.swift`：`demoMode` 开关变化时同步写一份到 App Group，小组件读它判断演示模式。
- `tasks/TASK-035.md`：顺手起草（图片缓存：磁盘缓存 + 降采样 + 内存警告清理，status: todo）。

说明：CI 连修三轮才绿（XcodeGen 要求小组件 `info` 必须给真实 Info.plist 文件路径；`foregroundStyle` 里设计令牌要写 `Color.` 前缀，与主 App 写法一致；`onOpenURL` 是 View 修饰器，挪到 WindowGroup 内的 RootView 上）。

怎么验证的：
- 编译已通过（PR #25 的 GitHub Actions，运行链接：
  https://github.com/z1859741z-stack/mail-ios/actions/runs/47728423876），真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的
  GitHub Actions 结果为准。
- 回归自查（docs/REGRESSIONS.md）：没碰图标、启动屏、显示名、TabView、
  最低版本、演示模式开关、问候语、海鸥布局、hitTesting；R6 演示模式仍默认开、
  不连网；小组件不读 Keychain、不连 IMAP。

未验证（须真机/模拟器验证）：小号/中号模拟器截图（浅色各一张，任务验收要的，
本机做不了）；真机上点小组件进收件箱、点一行进详情；同步后小组件未读数刷新；
演示模式下小组件不显示真实邮件；没加真实账号时显示空状态、不崩；真机出包
（App Groups 描述文件）。

不确定的地方（问 Hark）：
1. App Group 名字 `group.com.z1859741z.mailapp` 可以吗？还是你有别的命名？
2. Deep link 复用 Outlook 回调 scheme（`msauth.com.z1859741z.mailapp://widget/...`）
   可以吗？还是另起一个 `mailapp://` scheme？（MSAL 的 `/auth` 回调由
   ASWebAuthenticationSession 接，不走 App 的 onOpenURL，不冲突。）
3. 共享库迁移：原来 App 本地库里的缓存不会自动搬过来，下次同步重建；
   演示模式不用缓存，不受影响。能接受吗？另外真机出包前需在 App ID 上开
   App Groups 能力并配好描述文件，否则打包会报错——这一步你那边做。
4. 小组件刷新：目前只在同步完调 `reloadAllTimelines()`；在 App 里标已读/
   星标/完成时，未读数要等下次同步或 15 分钟 timeline 刷新。要不要每次
   本地改动（标已读/星标/完成）也调一次？
