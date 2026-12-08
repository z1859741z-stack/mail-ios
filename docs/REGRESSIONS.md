# 回归清单（伊森 2026-12-07 02:20 定：前一版出现过的 bug，下一版绝不能再出现）

每个出过的 bug 都在这里登记，并尽量变成 IPA 工作流里的自动检查：检查不过就不出包。
Muse 每个 PR 必须对照本清单自查；Hark 出包前逐条核对，真机才能看的项目在交付时注明。

| # | 首次出现 | 问题 | 原因 | 防线 |
|---|---|---|---|---|
| R1 | build 1 | App 图标不显示 | 图标没编进包 | ipa.yml：缺 Assets.car 不出包 |
| R2 | build 1、build 3 | 上下黑边（兼容模式缩放） | Info.plist 缺 UILaunchScreen；build 3 是 TASK-006 加 info.properties 后把它冲掉 | ipa.yml：Info.plist 缺 UILaunchScreen 不出包 |
| R3 | build 3 | 桌面名不是「邮箱」 | 同 R2，CFBundleDisplayName 被冲掉 | ipa.yml：显示名不是「邮箱」不出包 |
| R4 | build 3 | 底栏是自绘胶囊，不是系统液态玻璃 | 没按 SPEC 用原生 TabView | ipa.yml：源码出现 InboxTabBar / 缺 tabBarMinimizeBehavior 不出包 |
| R5 | build 3 | 最低版本仍是 iOS 18 | 待 TASK-015 | ipa.yml：MinimumOSVersion 不是 26.0 不出包 |
| R6 | build 3 | 显示伊森真实邮件（隐私） | 无演示模式 | ipa.yml：源码缺 demoMode 默认 true 不出包；Hark 交付前看截图/代码确认 |
| R7 | build 3 | 凌晨显示「早上好」 | 问候语没按时段 | 代码审查（TASK-014） |
| R8 | build 3 | 海鸥压在文字上 | 布局 | 真机确认（TASK-014） |
| R9 | build 3 | 顶栏平铺 QQ 等账号 | 没收成单胶囊菜单 | 代码审查（TASK-014） |
| R10 | 参考代码 | 开屏覆盖层淡出后挡住全屏点击 | allowsHitTesting 写反 | ipa.yml：源码含 `allowsHitTesting(!isPresented)` 不出包；代码审查（TASK-019） |
| R11 | 第 4 版审查 | 126 / yeah.net 账号登不上（连了 163 服务器） | `.netease` 统一连 imap/smtp.163.com，不按后缀分流 | ipa.yml：`NeteaseHosts.swift` 里缺 `"126.com"` / `"yeah.net"` 不出包；代码审查（TASK-043） |
| R12 | 第 5 版 | 重启后打开缓存邮件报「找不到邮件」 | fetchBody / fetchMessageDetail / fetchAttachmentData 的 uid 入口只查内存字典 infosByUID，App 重启后字典为空 | 代码审查（TASK-044）：uid 入口先 resolveInfo 按 UID 向服务器补取信头，服务器上确实没有才报错 |
| R13 | 第 6 版 | 收件箱问候区下面的分类切换 / 仅看未读 / 全部标为已读 / 上次同步整块不显示；未读行无小圆点（2026-12-07 v2 设计稿起：分类筛选和全部标为已读改在「全部」胶囊菜单里，仅看未读、上次同步、未读圆点按稿子去掉；要防的是「全部标为已读」入口找不到） | 未完全定论（无真机复现，见 TASK-062 汇报）：最可能的两个机制——① List 缓存行高，headerRow 在同步完成、上次同步出现、标为已读按钮出现时变高后不重测，新增控件被裁掉；②淡出基线 headerBaseline 只取第一次布局的值，开屏动画/布局未稳时取错，静止时 headerOpacity 也小于 1。未读圆点另有一个可能：截图里 21 封来信可能全是已读、35 封未读全在订阅分组，圆点本身没坏——须真机确认。 | ipa.yml：InboxView 必须含「全部标为已读」（TASK-065 改写：v2 头部不再有行高会变的条件控件，headerRowID 已随之去掉，等价防线改为入口字符串拦截）、InboxView 里不得出现 `.clipped()`；真机确认 |
| R14 | 第 5、6 版 | 版号没更新：build 5、6 装上去仍显示 1.0（4） | 每次出包前 project.yml 的 CURRENT_PROJECT_VERSION 和 MARKETING_VERSION 都没改 | ipa.yml：CURRENT_PROJECT_VERSION 必须大于 docs/RELEASED_BUILD，且 MARKETING_VERSION 写成 1.0.N（N=build 号）；Hark 每次出包后把 RELEASED_BUILD 改成该 build 号 |
| R15 | 第 9 版（1.0.8 预览 / 1.0.9） | 点顶栏「全部」胶囊，菜单只有「✓全部」「QQ」两项：没有「分类」组，也没有「全部标为已读」 | 菜单内容是 Section + 账号 Picker，后面的「分类」Picker 和「全部标为已读」挂在 `if showInboxSections` 分支里；iOS 26 真机菜单只渲染出第一个 Picker 的选项，后面的组被吞掉（模拟器/代码审查都看不出） | 第 10 版：收件箱菜单 `inboxFilterMenu` 和搜索菜单分开、无分支开关；「全部标为已读」放最上面单独一组（无未读置灰不隐藏）；账号/分类改用 Toggle，不用 Picker；另加「来信 N」行右侧「全部已读」小字按钮（伊森要的，覆盖设计稿）。ipa.yml：inboxFilterMenu 里须有「全部标为已读」且在账号组之前、须有分类组、不得有 if/else/switch/guard 或 hidden()；InboxView 不得出现 `Picker(`；须有 `Text("全部已读")` 和 `showMarkAllRead: true`；真机确认 |
