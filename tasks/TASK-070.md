status: done

# TASK-070 v2 收尾：全屏对稿复查 + 样式统一

背景：TASK-065~068 把 Main / Swipe / Detail / Compose / Search /
Snooze / Settings 按 v2 稿重做了一遍，各任务之间留了几处待统一的
尾巴（见下），本任务在 065~068 全合并后统一复查、收尾，不加新功能。

## 要做
1. 对照 docs/design/v2/ 每屏 .dc.html（先读 HARK-NOTES.md，v2 稿 >
   SPEC），浅色 + 深色逐屏复查：颜色、字号、间距、行高，有对不上的修掉。
2. 收掉 TASK-067 留下的尾巴（rebase 时已顺手做掉，复查时确认即可）：
   - 搜索行已用 v2 行样式（26 头像、无未读圆点、未读主题加粗变深），
     再加 `showSnippet` 只在搜索结果里显示 12.5 弱化灰的片段行。
   - 搜索 Tab 背景已直接用 TASK-065 的 `inboxBackground`（同一段渐变），
     TASK-067 的 `searchBackground` 已删，不留重复定义。
3. 稍后 toast：TASK-065 已按 Swipe 稿改过样式，确认和稿子一致；
   不一致就对齐（时钟图标 +「已稍后至 X」+ 撤销胶囊）。
4. 只修对稿不一致的地方，不改行为、不加功能；CI 绿、不加依赖、
   用户可见文字中文、REGRESSIONS 全部不能回归；改动若碰到 ipa.yml
   现有拦截只能改写成等价检查，并在 PR 首行写「给 Hark：」等 Hark 合。
   汇报里附模拟器截图与稿子对照，真机未验证写明。

## 验收
- 每屏浅色 + 深色模拟器截图和对应 .dc.html 摆在一起看，布局、
  颜色、字号一致。
- 上面第 2 条的两处尾巴收掉，不留重复定义。

## 汇报

给 Hark：无

改了哪些文件（只修对稿不一致的地方，不改行为、不加功能）：
- Core/UI/Theme.swift：分隔线对齐各稿 --line（浅 0.14 / 深 8%，原 0.16 / 9%）；头像与文字间距 13→12（Detail 稿 gap 12）；新增设置三段切换选中段底色 settingsSegSelected（浅白 / 深 白 16%）；新增 BottomFadeView（底部渐隐遮罩，底下 30% 纯底色向上渐隐到透明，不拦截触摸）。
- Features/Inbox/InboxView.swift：问候区色点间距对稿（粉点左距 6、三点圆心距 12、三点后距 24）；订阅组标题上边距 20、服务器组 22、服务器后缀 12pt 与数字隔 4pt；「稍后回来」改回 Main 稿 .tag（发件人名后 inline、11.5 弱化灰，不带时间）；搜索行头像顶对齐 + margin-top 1；命中高亮字重 600→700（Search 稿 mark 700）；snoozeText「明天」→「明早」（Swipe 稿 toast「已稍后至 明早 8:00」）；收件箱 / 搜索 Tab 加底部渐隐 130。
- Features/Inbox/SeagullSkyView.swift：海鸥颜色对齐 Main 稿 --gull（浅 rgba(130,150,180,.55) / 深 白 40%）；动画轨迹与大小不动。
- Features/Inbox/SnoozeSheet.swift：脚注上方加分隔线（一直有，不只展开自选时）；脚注下边距改 18（稿 padding 12 22 4 + 面板底 14）；面板底色加系统材质模糊（稿 backdrop-filter blur(30px) saturate(1.6)，颜色仍走 --sheet）。
- Features/Message/MessageDetailView.swift：顶栏图标 20→22（返回/星标/翻译/阅读/更多）；正文区左右边距 20→24；「收件人 我」chevron 12→14；删掉稿里没有的「附件（N）」分组头；图片附件占位卡文字改回稿结构（12 小标签字距 1 + 文件名 22 粗标题）；底部加渐隐 150。
- Features/Message/MailBodyWebView.swift：正文段落边距 `p { margin: 0 0 14px; }`（Detail 稿 .bd）。
- Features/Compose/ComposeView.swift：行标签改垂直居中（Compose 稿 .fr align-items:center，去掉 labelTopPadding）；「抄送 / 密送」按钮 min-height 32；发件账号色点固定 #2F7BD6（不用账号自有颜色）。
- Features/Accounts/AccountsView.swift：外观三段切换按 Settings 稿 .seg 自绘（段高 30 圆角 8，选中 cardb 底 + 阴影，深色选中 白 16%），不用系统 Picker。

TASK-067 的两处尾巴已确认收掉：搜索行 v2 样式（26 头像、无未读圆点、未读主题加粗变深），`showSnippet` 只在搜索结果里显示 12.5 弱化灰片段行（`true` 只在搜索本地/服务器两段传）；搜索 Tab 直接用 `inboxBackground`，`searchBackground` 全仓零命中、已删。稍后 toast 已确认：时钟 17 #4F7C64 +「已稍后至 X」13 medium + 撤销胶囊 13 bold accent，结构数值全对，只改了「明天」→「明早」这一处文案。

故意没动的地方（不是漏掉）：
- 左滑按钮尺寸/字色：系统 swipeActions，改不出稿的 52×50 圆角 16 / 11 半粗；底色 tint 与稿一致。
- 设置开关尺寸：系统 Toggle 51×31，改不出稿的 42×26；开启色与稿一致。
- 详情深色链接色：整页 invert + hue-rotate 近似，无法逐项精确到 #A9B0FF（正文同理）。
- 「已发送」行保留：稿没画，但 TASK-068 任务文件明确要求账号卡里有「添加账号」「已发送」两行，按任务文件留。
- 海鸥动画轨迹与大小保留：稿是静态位置，代码是沿弧线飞的动画（已有行为），只改了颜色。
- `secondaryText`（#5E6166 vs 稿 ink2 #4B4F55）、`chipBackground`（.09 vs Compose/Detail 稿 .08）、深色左滑底色：用量全在稿没画的状态里或跨屏共用令牌，改了会牵连别的屏，没动。
- Swipe 稿渐隐 160 是同一屏含 toast 时的画法，本轮按 Main 稿 130。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47868087947/job/146813523320（build pass，5m9s；本轮在 head e3ddb89 上重跑后通过，之前两次失败是 runner 容量问题、非代码问题）。
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机 / Mac 模拟器）：每屏浅色 + 深色与对应 .dc.html 逐项对照（本轮是代码值对照稿 CSS，不是截图对照）；模拟器截图本机做不了，未出图，等 Hark 在 Mac 上补或伊森真机验证；底部渐隐、自定义三段切换、稍后面板模糊、自绘 seg 的实际观感尤其须真机看。
- 没碰 ipa.yml、没加依赖、用户可见文字一律中文；REGRESSIONS.md 里没有本次改动涉及的拦截项（改动没碰 ipa.yml 检查的字符串）。

下一个任务：路线图 v3 剩下的只有小组件 TASK-069（status: later，等伊森定），已存在，不重复起草。

## 补充（2026-12-08 00:16 轮次，CI 两次失败 → blocked）

给 Hark：本任务的 CI 在当前 head 上连挂两次，都是 GitHub 托管 macOS arm64 runner 容量问题，构建一次都没跑起来——不是代码问题。代码本身在上一个 commit 上已编译通过（见下），请 Hark 在 runner 容量恢复后重跑一次 CI，或直接合。

- 失败运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47857354412（head 8d83466，两次尝试均在 15 分钟后报 "The job was not acquired by Runner of type hosted even after multiple attempts"；第二次是我手动 `gh run rerun --failed` 重跑的）。
- 已通过的运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47850702950（head 90c3c7e，completed success，16m19s）；8d83466 相对 90c3c7e 只改了本任务文件（补汇报、状态改 review），代码一字未动。
- 按任务规则“同一任务失败两次改 blocked”，本任务已改 status: blocked，停在这里，不再硬改。恢复办法：等 runner 容量恢复后在 PR 上重跑 CI，绿了再合；或 Hark 直接合（代码已在上一 commit 绿过）。
