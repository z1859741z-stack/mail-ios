status: review

# TASK-014 左滑三键 + 删除撤销 + 空状态页 + 头像进设置

> 依据 docs/design/SPEC.md「交互与状态变化」新增四条（伊森 2026-12-07 01:50 批准）。视觉参考 docs/design/prototype.html 的 .swipe-* / .empty 样式，只取视觉，不取假数据。

1. 收件箱行左滑：星标 / 稍后 / 删除三个圆角按钮（颜色见 SPEC），allowsFullSwipe 关；右滑仍是「完成」。
2. 删除：无确认框；本地先移出 + toast「已删除 · 撤销」5 秒；超时后 IMAP 移到服务器已删除文件夹（QQ/Gmail/163 各自文件夹名），失败回滚并轻提示。
3. 空状态组件：稍后、星标、已处理、搜索无结果四处复用；支持深浅色和减弱动态效果。
4. 收件箱顶栏头像点击打开设置 sheet（设置页内容若未做，先放账号列表占位，TASK-012 再补）。
5. 顶栏账号筛选改成单个「全部」胶囊 + 点开菜单（见 SPEC），删掉平铺的「QQ」等。
6. 问候语按时间段（见 SPEC；凌晨 2 点现在显示「早上好」是错的）。
7. 海鸥不能压在文字上（02:01 截图里海鸥线条压住了「来信」头像行），只在问候语上方空白处飞。
8. 尽量不改 TASK-013 在动的文件；CI 绿，不加依赖。

## 汇报

给 Hark：无。规则全按 SPEC「交互与状态变化」和设计令牌做，不改架构、不加依赖；下面几处拿不准的已列出，Hark 事后审时定。

改了哪些文件：
- `Core/UI/Theme.swift`（新建）：SPEC 设计令牌落成语义色——星标金 #D9A441/#E0B55C、稍后绿 #6E9A82/#8FB8A0、删除红 #E2554F、完成灰 #9AA0A6/#8E9296（浅/深两套）。SPEC 说颜色写进 Theme.swift，但仓库里原来没有这个文件，本任务新建。
- `Features/Inbox/EmptyStateView.swift`（新建）：空状态组件——圆角玻璃图标块 + 标题 + 一行灰字，安静无动画；稍后/星标/已处理/收件箱空四处复用，搜索无结果的变体已备好（图标+文案可直接传），搜索页本身是 TASK-011 的，暂未接入。
- `Features/Inbox/InboxView.swift`：左滑三键（星标/稍后/删除，`allowsFullSwipe: false`；按 Apple 文档先声明的最靠右，声明顺序是删除/稍后/星标，视觉从左到右是星标/稍后/删除）；右滑「完成」（颜色改用 SPEC 令牌里的完成灰，之前是绿色）；稍后 Tab 里的左滑第二键是「取消稍后」；顶栏账号筛改成单个「全部」胶囊 + Menu（Picker，全部/QQ/Gmail/Outlook/网易，只列已添加的账号）；问候语按时段（5–11 早上好、11–13 中午好、13–18 下午好、18–23 晚上好、23–5 夜深了）；海鸥改到顶栏上方的 64pt 空白条里飞，不再盖在顶栏/问候文字上；删除后底部 toast「已删除 · 撤销」（玻璃胶囊，盖在 Tab 栏上方）。
- `Core/Mail/MailStore.swift`：新增 `toggleStar`（星标切换，内存 + 缓存，星标 Tab 实时增减）；删除流程 `deleteMessage` / `undoDelete` / `commitDeletion`：本地先移出（真实邮件同时删缓存行），5 秒撤销窗口，超时后真实邮件才 IMAP 移到服务器已删除文件夹，演示/示例邮件只删本地；5 秒内又删另一封，上一封立即提交；提交失败回滚（本地恢复 + 轻提示「删除失败，已恢复这封邮件」，5 秒后自动消失）；`committedDeletions` 防重复提交；演示模式下删掉的虚构邮件记进 `deletedMockIds`，刷新不再出现。
- `Core/Mail/SwiftMailProvider.swift`：新增 `moveToTrash(uid:)`，用 SwiftMail 1.18.0 的 `move`（服务器不支持 MOVE 时自动退 COPY + 删原信 + EXPUNGE）；已删除文件夹名按 TASK-013 的 `MailboxFolders` 映射取（QQ/163 中文名、Gmail `[Gmail]/Trash` 等），映射不到退到 SwiftMail 内置 `moveToTrash`（SPECIAL-USE \Trash，兜底 "Trash"）；`fetchFolderNames` 的映射循环抽成共用的 `folderNames(from:)`。
- `tasks/TASK-022.md`：顺手起草（已读/星标状态同步到服务器，status: todo）。注：本轮 rebase 时 Hark 在 main 上新建了 TASK-021（小组件，later），本任务的跟进草稿顺延为 TASK-022，Hark 的 TASK-021 原样保留、未动。

怎么验证的：
- 编译已通过（PR #12 的 GitHub Actions，macOS 模拟器编译，不签名不出包；运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47694603925），真机未验证。
- 回归自查：R7（问候语时段）本任务修；R8（海鸥压字）本任务修；R9（顶栏平铺账号）本任务修；R4/R5/R6 由 TASK-015/017 已修，本任务不动；R10（开屏遮挡）是 TASK-019 的范围，本任务不动。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。模拟器截图和 10 秒录屏本机做不了，等 Hark 在 Mac 上补或伊森真机验证。

未验证（须真机/模拟器验证）：左滑三键的视觉顺序（星标/稍后/删除从左到右）和颜色、右滑完成、删除后 toast 出现和点撤销恢复、5 秒后真实邮件进服务器已删除文件夹（QQ/Gmail/163 各一家）、删除失败回滚提示、空状态四处显示、账号胶囊菜单切换、凌晨问候语显示「夜深了」、海鸥只在顶部空白条飞。

不确定的地方（问 Hark）：
1. 任务描述说视觉参考 prototype.html 的 `.swipe-*` / `.empty` 样式，但 prototype.html 里实际没有这两个样式（全文 grep 无匹配）；本任务只取了它的颜色令牌（星标金/稍后绿）和玻璃质感，样式按 SPEC 文字版做的。若原型另有版本，请 Hark 指一下。
2. 星标切换、标已读目前只改本地内存 + 缓存，不同步服务器 `\Flagged` / `\Seen`；已起草 TASK-022 跟进（用 SwiftMail 现成的 `store(flags:on:operation:)`，已核实 API 存在）。
3. 「完成」的右滑颜色：之前代码是绿色，本任务改用 SPEC 设计令牌里的完成灰 #9AA0A6；若想要绿色，请 Hark 定。
4. 第 4 条「头像点开设置 sheet」：TASK-007 已接好（头像按钮 → AccountsView sheet），本任务验证无改动；设置页内容（外观/同步开关等）是 TASK-012 的范围。
5. 第 8 条「尽量不改 TASK-013 在动的文件」：TASK-013 已结案（done）；本任务只复用了它的 `MailboxFolders`，没改那个文件。
6. 演示模式下删除虚构邮件：只记在本轮内存里，App 重启后虚构邮件会回来（因为 Mock 数据是每次现生成的）；真机上是否接受，请 Hark 定。
