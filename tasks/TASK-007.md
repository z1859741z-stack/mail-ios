status: doing

# TASK-007 收件箱改成伊森喜欢的款式（参考图 docs/design/ref-inbox.jpeg）

> 总规范见 docs/design/SPEC.md（页面【01:23 新增硬性要求：底部导航液态玻璃+下滑缩小，见 SPEC 最后一节，本 PR 一起做】、数据模型、Tab 含义、稍后/完成/星标状态变化），冲突以 SPEC 为准。

伊森 2026-12-07 指定：「我就喜欢这种款式」「照着模仿，做出自己的风格」——学它的布局和细节，不照抄文字和图标。先看参考图再动手。顺手确认 v1 真机发现的黑边已修（project.yml 已加 UILaunchScreen，Hark 改的）。

## 要做（照参考图的感觉，不是像素级照抄）
1. **背景**：整页浅色，顶部一层很淡的冷灰蓝→白色竖向渐变（约顶部 1/3 淡出），深色模式对应深灰→黑。去掉现在的大白卡片容器，列表直接铺在背景上。
2. **顶栏**（不用大标题「收件箱」）：左边圆形头像按钮（进设置/账号），中间一排小账号图标（全部 / QQ / Gmail，选中高亮，用来筛账号），右边圆形写信按钮（铅笔图标）。iOS 26 用 adaptiveGlass，18–25 回退 material。去掉右下角浮动「写信」按钮。
3. **问候区**：「晚上好，伊森。」（按时间早上/下午/晚上），下一行「你有 N 封来信和 M 封待读。」，数字旁放对应发件人的小圆头像叠放。名字先写死「伊森」，设置里可改。
4. **分组**：列表分两段，小灰色段标题带数量：「来信 N」（真人发的）和「订阅 M」（通知/营销/Newsletter，按 List-Unsubscribe / List-Id 头或 noreply 发件人判定）。
5. **每行**：左侧圆形发件人头像（来源按顺序：BIMI 记录 → 发件域名 apple-touch-icon/favicon → Gravatar → 首字母+按邮箱哈希的稳定配色圆；全部免费、本地缓存，设置里可关「加载远程头像」），发件人名加粗一行、主题一行，右侧小灰日期；不要预览第三行、不要红蓝未读点卡片、不要右箭头。行间距宽松，分隔线极淡或不要。
6. **底部 Tab**（悬浮胶囊）：收件箱（带未读角标）/ 稍后 / 星标 / 全部邮件 / 搜索。「稍后」「星标」先做空页占位即可，搜索接 TASK-011。设置挪到顶栏头像里。
7. 字体用系统字体，标题字重适中，整体干净留白，不要花哨渐变色块。

## 验收
- CI 绿；模拟器截图（iPhone 16 Pro，浅色+深色各一张）放进 PR 描述或 docs/design/screens/。
- 不引入新依赖。

## 追加（伊森 2026-12-07 00:28）：现在主线就是打磨界面，简约美观，照 ref-inbox.jpeg / ref-inbox-2.jpeg 的样子
1. **顶部两只小海鸥**：只在顶栏/问候区那一条（不进列表区），两只白色/淡色剪影小海鸥实时飞行，绕一圈循环（错开相位，一大一小有远近感），翅膀扇动 + 偶尔滑翔，轨迹平滑（贝塞尔/椭圆路径），速度慢、安静不抢眼。用 SwiftUI `TimelineView(.animation)` + Canvas 或 Shape 代码绘制，不用图片素材、不加依赖。列表上滑时随顶部区一起淡出；开启「减弱动态效果」时停在静止姿态；低电量模式降帧。深色模式换浅色描边。
2. **问候 + 摘要行**：「晚上好，伊森。」后跟一行「你有 [头像] 1 封来信 和 [叠放头像] 5 封待读。」头像内联、叠放有描边。问候按时段切换（早上好/下午好/晚上好）。
3. **动画与细节**：
   - 进入收件箱时问候和列表行轻微上移淡入，逐行错开 30ms。
   - 下拉刷新用自定义细线条指示（可以是海鸥飞一下），不用系统菊花。
   - 底部悬浮胶囊 Tab：选中项有圆角高亮块，切换时高亮用 matchedGeometryEffect 滑过去；未读数红点小徽标；点按有轻触觉反馈（UIImpactFeedbackGenerator .light）。
   - 行点按有按压缩放 0.98 反馈；左右滑动操作（完成/稍后）带图标和颜色渐显，过阈值有触觉。
   - 打开邮件用 zoom/navigation transition（iOS 18 `navigationTransition(.zoom)`），返回自然。
   - 新邮件到达时行从顶部滑入，不是整表闪烁。
   - 全局：系统字体、充足留白、分组标题小灰字带数量（「来信 1」「订阅 5」），时间灰色右对齐，分隔线不用或极淡。
4. 优先级：本任务 > TASK-008 > 其他。TASK-006 收尾后立刻做。

## 验收补充
- 浅/深色截图 + 一段 10 秒左右的模拟器录屏（xcrun simctl io recordVideo）放 PR，展示海鸥和过渡动画。

## 汇报

给 Hark：BIMI 头像做不做（需 DNS + SVG 渲染，见第 1 点）、订阅按 List-Unsubscribe 头判定是否另起任务（第 2 点）、「稍后」持久化怎么做（第 3 点）。以上都是后续任务的取舍，不挡本 PR 合并。

改了哪些文件：
- `Features/Inbox/InboxView.swift`：重写。浅色渐变背景（冷灰蓝→白，深色深灰→黑）、顶栏（头像按钮进设置 / 账号筛「全部/QQ/Gmail/Outlook」/ 写信圆钮，iOS 26 走 adaptiveGlass）、问候区（按时段早上好/下午好/晚上好 + 「你有 N 封来信和 M 封待读」，数字旁叠放发件人小圆头像）、「来信 N / 订阅 M」分组、每行圆形发件人头像 + 发件人名加粗一行 + 主题一行 + 右侧小灰日期（无预览第三行、无未读点卡片、无右箭头）、底部悬浮胶囊 Tab（收件箱带未读红点 / 稍后 / 星标 / 全部邮件 / 搜索，matchedGeometryEffect 滑块 + 轻触觉）、进入时逐行 30ms 错开淡入上移、新邮件行顶部滑入、行点按 0.98 压缩、左右滑动完成（标已读）/稍后（带图标颜色 + 触觉）、详情页 zoom 过渡（`navigationTransition(.zoom)`）、下拉刷新自定义海鸥细线条指示（不用系统菊花）、顶栏随列表上滑淡出。系统 TabView 已去掉，设置挪到顶栏头像，已发送挪到设置页。
- `Features/Inbox/SeagullSkyView.swift`（新）：两只白色/淡色剪影海鸥，`TimelineView` + Canvas 代码绘制（无图片素材），只在顶栏/问候区一条飞，28 秒绕一圈，错开相位、一大一小，扇翅 + 偶尔滑翔，两端淡入淡出；减弱动态效果时静止，低电量模式降帧到 0.25 秒。浅色模式用灰蓝色（纯白在浅色背景上看不见），深色模式用浅色描边。
- `Features/Inbox/SenderAvatarView.swift`（新）：发件人头像，Gravatar（MD5，`d=404`）→ 发件域名 apple-touch-icon/favicon → 首字母 + 按邮箱哈希的稳定配色圆；URLSession 共享缓存 + 内存缓存；设置里可关「加载远程头像」。
- `Features/Inbox/InboxTabBar.swift`（新）：悬浮胶囊 Tab 组件。
- `Core/Mail/MessageClassification.swift`（新）：订阅判定启发式（发件人本地部分 noreply/no-reply/notify/newsletter/mailer 等），规则集中在这里；命中不确定默认算来信。
- `Core/Mail/MailStore.swift`：加 `markRead`（内存 + 缓存一起标已读）。
- `App/MailAppApp.swift`：RootView 去掉系统 TabView，直接放 InboxView。
- `Features/Accounts/AccountsView.swift`：加「名字」输入框（问候区名字，默认「伊森」）、「加载远程头像」开关、已发送入口（sheet 打开 SentView，避免嵌套 NavigationStack）。
- `tasks/TASK-011.md`（新，顺手起草）：v3 搜索，status: todo。

怎么验证的：编译以 PR 的 GitHub Actions 为准（本机 Linux 无 Xcode，无法本地编译）。
已实测：无（本机无 Xcode/模拟器）。
未验证：编译以外的全部——真机效果、浅/深色截图、10 秒录屏（任务验收要的截图和录屏，本机做不了，需 Hark 或伊森在 Mac/真机上补）；自定义下拉刷新的手感、zoom 过渡、海鸥动画实际观感、Gravatar/favicon 真实加载情况。

未按任务原文做的点（请 Hark 定）：
1. 头像来源里的 BIMI 没做：BIMI 标志是 SVG，SwiftUI 没有系统 SVG 渲染，且要先查 DNS TXT 记录；目前顺序是 Gravatar → favicon → 首字母圆。要补 BIMI 需另起任务（DNS 查询 + SVG 渲染方案）。
2. 订阅判定目前只用发件人地址启发式：协议层不取 `List-Unsubscribe` / `List-Id` 头，要按头判定需协议层先取头（以后任务）。
3. 「稍后」只记在本轮内存里（`deferredIds`），重启 App 就丢；持久化需模型加字段，以后任务再做。星标 Tab 是真实筛选（`isStarred` 已有）；搜索 Tab 是占位页，指向 TASK-011。
4. 「完成」滑动目前只标已读；IMAP 归档移走是 TASK-008 的范围。
5. 问候区名字默认写死「伊森」，设置里可改（已做输入框）。

## 阻塞（2026-12-07 01:20，第三次 CI 红后停手）

给 Hark：本任务已按规矩改 blocked，三次 CI 都是单行编译错，每次修完冒出下一个；最后这个已知怎么修，见下。

三次 CI 失败记录：
1. run 47675805970：`InboxView.swift:535` PreferenceKey 的 `static var defaultValue` 在 Swift 6 下不是并发安全的 → 已修（改 `static let`）。
2. run 47676671721：`InboxView.swift:80` `.navigationTransition(.zoom)` 不能裸用，必须配 `matchedTransitionSource` → 已修（加 `zoomNamespace` + 两处 `matchedTransitionSource`）。
3. run 47677665841：`SeagullSkyView.swift:46` `TimelineView.Animation` 不存在，`generic parameter 'Schedule' could not be inferred` → 未修。

第 3 个的已知修复（下一轮直接改，不用再查）：把 `TimelineView(TimelineView.Animation(minimumInterval: ...))` 改回 `TimelineView(.animation(minimumInterval: ...))`。动画 schedule 的类型是 `TimelineSchedule.animation(...)` 那个静态方法，不是有 `TimelineView.Animation` 这个嵌套类型；最初那版 `.animation(...)` 是对的，是我多此一举改显式类型改错的。第一次 CI 只报了 PreferenceKey 的错，说明当时 `.animation(...)` 那行是能过的。

## 恢复（2026-12-07 01:22 新一轮）

按上一轮留下的已知修复改了一行（SeagullSkyView.swift:46 改回 `.animation(...)`），状态改回 doing，重新推 CI。若这次再红，按规矩停手等 Hark。
