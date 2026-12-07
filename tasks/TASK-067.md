status: done

# TASK-067 搜索 + 稍后弹层按 v2 稿（Search + Snooze）

设计稿：docs/design/v2/（先读 HARK-NOTES.md，v2 稿 > SPEC）。照稿子 CSS 的颜色、字号、间距做，浅色深色都要对；演示数据可用稿子里的虚构人名。CI 绿、不加依赖、用户可见文字中文、REGRESSIONS 全部不能回归；改动若碰到 ipa.yml 现有拦截（如 R13 的 headerRowID）只能改写成等价检查，并在 PR 首行写「给 Hark：」等 Hark 合。汇报里附模拟器截图与稿子对照，真机未验证写明。

## 要做
1. 搜索框在底部（Tab role .search 的系统搜索），旁边圆形取消；结果分「本地 N」「服务器 N · 还在查找…」两段；命中词蓝色加粗不加底色；显示正文片段。
2. 稍后：底部浮起圆角面板，今晚 21:00 / 明早 8:00 / 下周（具体日期）/ 自选时间，每行带日期；底部说明一句；到点回收件箱顶部并标「稍后回来」。

## 验收
- 模拟器截图和对应 .dc.html 摆在一起看，布局、颜色、字号一致（浅色+深色）。

## 汇报

给 Hark：
1. 「稍后回来」标记的清除时机：本轮定的是点开详情即清掉（InboxView 里 selectedMessage 一变就清）。要不要一直留着、或按时间（比如当天）清，请定。
2. 搜索框在底部是系统行为（Tab role: .search + .searchable，系统把搜索框放到底部），稿子里画的自定义玻璃 pill + 圆形取消按钮没有照做——系统搜索框是否可接受，还是要自绘底部搜索框？
3. 回流邮件排到各组（来信/订阅）顶部，而不是严格按发信时间排——「回到收件箱顶部」是不是这个意思？
4. 搜索行样式：rebase 后已对齐——搜索行用 TASK-065 的 v2 行样式（26 头像、无未读圆点、未读主题加粗变深），再加 `showSnippet` 只在搜索行显示 12.5 弱化灰的片段行（稿子 Search 行有片段行）；收件箱行仍无摘要行。

改了哪些文件：
- Core/Models/MailMessage.swift：加 `snoozedReturnedAt: Date?`（默认 nil），到点回到收件箱时记回来的时间；只存本地，不同步服务器。
- Core/Models/CachedMessage.swift：同上加字段（可选属性，轻量迁移自动补 nil）；init / asMailMessage 透传。
- Core/Mail/MailStore.swift：`deferMessage` / `cancelDefer` 顺手清回流标记；`returnDueMessages` 到点清 snoozedUntil 时记 `snoozedReturnedAt = now`（内存 + 缓存）；新增 `clearSnoozedReturned`（点开详情后清）；`applyCachedSnooze` 谓词扩到只有回流标记的行、两个字段一起贴；`upsertCache` / `updateBody` / `updateSnippet` 透传回流标记（不透传会被重建结构体丢掉）。
- Core/UI/Theme.swift：加 `v2Top1` / `v2Top2`（与 TASK-065 同值，合进来时以那边为准）、`v2Accent`、稍后弹层三色 `snoozeSheetBackground` / `snoozeLater` / `snoozeIconBackground`；`searchHighlight` 从系统强调蓝改成 `v2Accent`（稿子 mark 用 --accent）。
- Features/Inbox/SnoozeSheet.swift：重做成底部浮起圆角面板（左右 8pt、底部 8pt、圆角 34、底色 --sheet、阴影朝上），自带全屏遮罩（点遮罩取消、下滑超 80pt 取消）；四行：今晚（21 点前「21:00」，已过顺延「明天 21:00」）/ 明早「明天 8:00」/ 下周（下周一 8:00，文案「M 月 d 日 8:00」）/ 自选时间（点开行内展开 DatePicker + 确认按钮）；底部说明「到点会回到收件箱顶部，并标上「稍后回来」。」。时间计算（今晚/明早/下周一）沿用旧逻辑没变。
- Features/Inbox/InboxView.swift：搜索标题「搜索」20pt 粗 + 账号胶囊同一行；结果分「本地 N」「服务器 N」两段（服务器在查时标题后跟「· 还在查找…」，没结果时不显示该段）；`sectionTitleRow` 改成（标题，数量，后缀）签名，样式按稿子 .sec（12.5 弱化灰、左右 24、上 16 下 2），收件箱两组跟着改；搜索 Tab 背景换成 v2 顶部三段渐变（`tabRoot` 加 background 参数重载，`searchBackground` 与 TASK-065 的 `inboxBackground` 是同一段渐变，合进来时统一）；`simpleRow` 边距改成上下 9、左右 24（稿子 .row）；收件箱来信/订阅组内回流邮件排最前面（`sortInbox`：有回流标记的先按回来时间、其余按发信时间）；行内加「稍后回来 · 时间」小字；点开详情清回流标记；稍后弹层改 .overlay（见 SnoozeSheet）。
- Features/Message/MessageDetailView.swift：详情页底部「稍后」弹层同样改 .overlay。
- tasks/TASK-070.md：起草的下一个任务（v2 收尾复查，status: todo）。

实现取舍：
- 稍后弹层不用 .sheet：sheet 做不出稿子里左右各 8pt、底部 8pt 的浮起面板，改成自带遮罩的 overlay；下滑取消（超 80pt）+ 点遮罩取消，保留了旧 sheet 的取消能力，没有单独的取消按钮（稿子也没有）。
- 搜索框不自绘：HARK-NOTES 第 4 条说了系统 Tab(role: .search) 会把搜索框放到底部，正好符合稿子；本机无模拟器，底部位置未验证，见下面。
- 「回到收件箱顶部」按「各组置顶」实现：来信组和订阅组各自把回流的排最前面；没做跨组置顶（分组标题还在）。
- 本 PR 没动 ipa.yml；R13 检查仍过（InboxView 里「全部标为已读」6 处、无 .clipped()）。

对照 docs/REGRESSIONS.md 自查：没动开屏、底栏、图标、最低版本、演示模式、问候语、顶栏、126/yeah.net 分流、uid 路径；收件箱列表、左滑/右滑、长按菜单、删除撤销、全部标为已读行为没变；搜索逻辑（本地 + 服务器补查、去重、账号筛选、防抖、本地少于 5 封才补查）没变，只改了分组展示；稍后时间计算没变，只改了面板样式；自选时间仍是 DatePicker + 确认按钮。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47837757932/job/146693064773（build pass，4m30s，rebase 到含 TASK-065 的 main 后重跑）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机 / 模拟器）：搜索页标题 + 胶囊同行、本地/服务器两段、「服务器 N · 还在查找…」后缀、命中词蓝色加粗、摘要片段带高亮、底部系统搜索框位置、深色；稍后弹层四行日期（今晚 21:00 / 明天 8:00 / 下周一具体日期）、自选展开、底部说明、点遮罩/下滑取消、深色；到点回流后收件箱组顶出现、标「稍后回来 · 时间」、点开后标记消失；收件箱其余样式不变。

注意：写汇报后 PR #60（TASK-065）已由 Hark 合并进 main，本分支已 rebase 到新 main：Theme 里 v2Top1/v2Top2/v2Accent 两边同值已合并、搜索高亮取了本 PR 的 v2Accent；InboxView 里 sectionTitleRow（加 suffix 参数）/ tabRoot / rowContent（加 showSnippet 参数 + 回流标签）/ searchList 已按新 main 对齐；搜索 Tab 背景直接用 065 的 inboxBackground，本 PR 的 searchBackground 已删。
