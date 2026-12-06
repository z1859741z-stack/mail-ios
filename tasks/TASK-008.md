status: review

# TASK-008 邮件详情页改成伊森喜欢的款式（参考图 docs/design/ref-detail.jpeg）

> 总规范见 docs/design/SPEC.md，冲突以 SPEC 为准。若 TASK-007 合并时还没做 SPEC「底部导航：液态玻璃 + 滚动缩放」，先补它。然后建 Theme.swift 落地「设计令牌」一节（颜色/字号/尺寸/背景光斑），并把 TASK-007 已合并的收件箱也改用这些令牌。

伊森 2026-12-07：QQ 登录已成功，但「内容显示、图片加载」要打磨。「照着模仿，做出自己的风格，内容显示、发件人头像、小细节小功能都要」。学布局和交互，不照抄。依赖 TASK-007 的头像组件。

## 要做
1. **顶栏**：左边圆形返回按钮；右边一个胶囊工具组：星标、翻译、阅读模式（只看正文，去掉多余样式）、更多（…：回复、全部回复、转发、标为未读、移到废纸篓、复制发件人地址）。iOS 26 用 adaptiveGlass，18–25 回退 material。去掉系统大导航标题。
2. **头部**：主题大字（多行完整显示，支持 emoji）；下面一行圆形发件人头像 + 发件人名 + 右侧时间（今天显示时分，否则月-日）；名字下小灰字「收件人 我 ⌄」，点开展开完整的发件人地址、收件人、抄送、日期。
3. **正文**：HTML 邮件用 WKWebView 渲染，注入统一样式：系统字体、正文 17pt、行高 1.5、左右边距和标题对齐、图片自适应宽度圆角、链接带下划线、深色模式自动反色（图片不反）。纯文本邮件同样排版。远程图片默认加载，设置里可关（防追踪像素）。正文高度自适应，整页一起滚动。
4. **翻译**：点翻译按钮整页切换译文/原文（沿用现有 Apple Translation 逻辑），翻译中有轻量进度提示。
5. **底部悬浮胶囊**：「⏰ 稍后」「✓ 完成」。稍后弹出选项（今晚 / 明天早上 / 下周 / 自选时间），到点重新出现在收件箱顶部（本地通知提醒）；完成 = 标已读并从收件箱移走（IMAP 归档：Gmail 移出 INBOX，QQ 移到「已归档」或对应文件夹，失败则只标已读）。滚动向下时胶囊淡出，向上滚回来出现。
6. **图片加载（伊森真机反馈 QQ 邮件图片显示不好）**：内嵌图片 `cid:` 要从 MIME 附件解析替换成本地 data/file URL；远程 http 图片升级 https 或通过 URLSession 代理加载，WKWebView 设 baseURL 和允许混合内容；懒加载+占位灰底、加载失败显示小图标不留大空白；超宽表格/图片缩放到屏宽，不横向溢出。用伊森 QQ 收件箱里的营销邮件实测。
7. 小细节：打开即标已读；左滑返回手势保留；长按链接系统预览；附件在正文下方以圆角卡片列出（文件名、大小，点开 Quick Look）。

## 验收
- CI 绿；模拟器截图（HTML 邮件浅色+深色各一张）放 PR 描述或 docs/design/screens/。
- 不引入新依赖（WKWebView、QuickLook、UserNotifications 都是系统框架）。

## 汇报

给 Hark：六件事要你定（见下「不确定的地方」）。其余都按任务文件和 SPEC 做了。没有换架构、加依赖、改最低系统、选库，CI 绿后按「不互等」流程自合并。

改了哪些文件：
- `Core/UI/Theme.swift`：设计令牌补齐（页面背景/玻璃底/分隔线/主文字/次要文字/弱化/已读标题/未读角标色、字号、尺寸、4 个背景光斑），新增 `ThemeBackgroundSpots`；原有 4 个颜色不动。
- `Features/Inbox/InboxView.swift`：背景改用令牌（底色 + 光斑，替代原来的两段线性渐变）；收件箱排除已完成（之前已完成的邮件还留在收件箱里）；已处理改走 `isCompleted`（删掉本轮内存的 `doneIds`，按完成时间倒序）；`markDone` 改走 `store.completeMessage`；`deferSheet` 抽成共用的 `SnoozeSheet`；归档失败的轻提示接到 toast 上。
- `Features/Inbox/SnoozeSheet.swift`（新增）：稍后时间选择，收件箱和详情页共用。
- `Features/Message/MessageDetailView.swift`（重写）：顶栏圆形返回 + 胶囊工具组（星标/翻译/阅读模式/更多）；主题 23 半粗；头像 44 + 发件人名 + 右侧时间（今天时分、否则月-日）；「收件人 我 ⌄」展开（发件人地址、收件人、抄送、日期）；正文 `MailBodyWebView`；附件圆角卡片 + Quick Look；底部悬浮「稍后 / 完成」胶囊，下滑淡出、上滑回来；打开即标已读（主线之前没做，行点进详情不标已读）。
- `Features/Message/MailBodyWebView.swift`（新增）：WKWebView 正文渲染 + `MailHTML` 加工。统一样式（系统字体、16pt、行高 1.65、图片自适应宽度圆角、链接下划线）；`cid:` 换成本地 data URL；远程图片 http 升 https；远程图片关掉时 http(s) 的 `<img>` 换成占位块；懒加载 + 加载失败显示小占位；超宽表格/图片缩到屏宽；深色模式整页 invert + 图片再反一次；高度自适应、整页跟外层 ScrollView 一起滚；正文链接点开去系统浏览器。
- `Core/Mail/MessageDetail.swift`（新增）：`MessageDetail`（HTML 正文、纯文本、内嵌图片、附件、收件人/抄送）+ `MailAttachment`（文件名、大小、类型、数据）。
- `Core/Mail/SwiftMailProvider.swift`：新增 `fetchMessageDetail(id/uid:)`（整封取下，`Message.attachments` / `cids` / `htmlBody` / `textBody` / `to` / `cc` 都是 SwiftMail 1.18.0 钉住的提交 3b09f6e 上核实存在的 API）；新增 `moveToArchive(uid:)`（Gmail 移进 `\All` 的 All Mail 即移出 INBOX，其他家走 `\Archive` 或中文「已归档/归档」文件夹；找不到归档文件夹抛 `noArchiveFolder`）。
- `Core/Mail/MailboxFolders.swift`：`MailboxRole` 加 `.archive`（SPECIAL-USE `\Archive` 优先，Gmail `\All` 也算归档，中文名「已归档/归档」兜底）。
- `Core/Mail/MailStore.swift`：新增 `fetchMessageDetail(id:)`（演示模式不连网，失败退纯文本）；`completeMessage`（本地先标已读 + 记完成，后台归档；归档失败回滚完成、只留已读 + 轻提示）；`markUnread`；`archiveError` 轻提示；`applyCachedCompletion`（已归档的邮件服务器不再返回，同步后从缓存补回列表，不然已处理 Tab 同步后就空了）；`upsertCache` / `updateBody` 保留 `isCompleted` / `doneAt`。
- `Core/Models/MailMessage.swift` / `Core/Models/CachedMessage.swift`：加 `isCompleted` + `doneAt`（轻量迁移自动补 false / nil，老库不用动）。
- `Features/Accounts/AccountsView.swift`：设置「显示」区加「加载远程图片」开关（默认开，关掉防追踪像素）。
- `tasks/TASK-028.md`：顺手起草（发完的邮件同步到服务器已发送文件夹，status: todo）。

怎么验证的：
- 编译已通过（PR #18 的 GitHub Actions，运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47709821369），真机未验证。
- SwiftMail API 是在钉住的提交 3b09f6e 源码上核实的：`Message.htmlBody` / `textBody` / `attachments` / `cids`、`MessagePart.contentId` / `filename` / `size` / `decodedData()` / `suggestedFilename`、`Mailbox.Info.Attributes.archive` / `.all`、`server.move(messages:to:)` 都存在；`fetchMessage` 整封取下，各 part 的 data 都在。
- 回归清单自查：没动图标、Info.plist、TabView、演示模式默认开、问候语、海鸥、开屏覆盖层，R1–R10 都不涉及；`onScrollGeometryChange` 第一次 CI 红过一次（`in:` 参数不存在），已按编译器报错去掉，第二次绿。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机/真账号验证）：QQ 营销邮件图片显示（cid 内嵌图、远程图、超宽表格）；深色模式正文反色效果；附件点开 Quick Look；稍后/完成手势与归档（QQ 已归档文件夹是否存在、Gmail 移进 All Mail 是否即归档）；模拟器截图（HTML 邮件浅色+深色）本机做不了，等 Hark 在 Mac 上补或伊森真机验证；演示模式下不发起任何网络请求；已处理杀进程不丢。

不确定的地方（问 Hark）：
1. 回复 / 全部回复 / 转发还没接：要等 TASK-012 给写信加预填（收件人/主题/引用正文），本 PR 的「更多」菜单只有标为未读、移到废纸篓、复制发件人地址。是否就按这个拆分，还是这轮就把 ComposeView 的预填一起做了？
2. 正文 17pt / 行高 1.5（任务文件第 3 条）与 SPEC 设计令牌 16pt / 行高 1.65 冲突，按任务文件「冲突以 SPEC 为准」用了 16 / 1.65，对吗？
3. TASK-026（完成持久化）已被本 PR 覆盖：`isCompleted` + `doneAt` 已进 SwiftData，已处理按完成时间排、杀进程不丢。请确认后把 TASK-026 改 done，还是留着当复核任务？
4. 深色模式正文反色用 invert + hue-rotate 尽力而为，个别带底色的邮件可能偏色；远程图片关闭时 srcset 里的远程地址暂没处理。能接受吗，还是要换更稳的做法？
5. 归档失败回滚：完成回滚、只留已读 + 轻提示（任务文件原话）。已处理 Tab 里已归档的邮件如果用户在网页端又移回 INBOX，下次同步会重新出现（本地完成状态还在，applyCachedCompletion 会把它贴回已处理）——要不要清掉这种？目前没处理。
6. TASK-022 的 `@unchecked Sendable` 问题（blocked 等你定）与本 PR 无关，但详情页打开即标已读只改本地，服务器 `\Seen` 同步仍等 TASK-022。
