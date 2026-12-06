status: review

# TASK-016 性能与同步按 ARCHITECTURE「性能与同步」落实

> 伊森 2026-12-07 01:58 批准。排在 TASK-014 之后、TASK-008 之前（详情页的正文/图片加载要建在这上面）。

1. 收件箱分页拉取（每页 30，滚到底续取），只取元数据；正文延迟到详情。
2. 启动先显示缓存，后台同步；回前台刷新；下拉刷新；去掉多余定时同步。
3. 解析和摘要生成移到后台。
4. 统一图片加载器：内存 + 磁盘缓存、降采样、内存警告清理、磁盘上限。头像改用它。
5. 同步冲突改为服务器为准，5 秒撤销内的待提交操作除外。
6. 失败指数退避重试。
7. 不改界面样式；CI 绿，不加依赖。

## 汇报

给 Hark：三个问题要你定（见下「不确定的地方」）。其余都按任务文件和 ARCHITECTURE 做了。

改了哪些文件：
- `Core/Mail/MailProvider.swift`：协议加 `fetchInboxPage(page:pageSize:)`，默认实现只给第 0 页（老行为）。
- `Core/Mail/SwiftMailProvider.swift`：`fetchInboxPage` 用序列号范围分页（page 0 是最新 30 封），取数选项从 `.default` 改 `.slim`（信封 + 日期 + 标记 + 大小，不取 BODYSTRUCTURE 和全文头；SwiftMail 钉住的提交 3b09f6e 的文档说比 `.default` 轻约 25 倍）。`fetchInbox()` 改成调第 0 页。`fetchBody` 不动（正文、附件仍进详情才按 UID 取）。
- `Core/Mail/MockMailProvider.swift`：`fetchInboxPage` 按内存列表切片，与真实分页同一口径。
- `Core/Mail/MailStore.swift`：`fetchInbox()` 先显示 SwiftData 缓存（冷启动秒开），再后台同步第 0 页；`loadMore()` 滚到底续取（按 id 去重、多账号合并按日期排）；`refreshIfNeeded()` 回前台刷新（正在同步或 60 秒内刚同步过就跳过，免得启动和回前台各拉一次）；网络错全挂时指数退避重试（只对网络错、最多 3 次，2 / 4 / 8 秒，登录错不重试）；合并服务器为准，但 5 秒撤销窗口内的待删邮件不 resurrect；某账号失败时第 0 页用它的缓存顶着（老行为）；`fetchBody` 的摘要截取放 `Task.detached` 后台做（HTML 解析本来就在协议层 actor 里，不在主线程）。定时同步：全仓 grep 没有 Timer，本来就没多余定时，这条是确认无事。
- `Core/UI/ImageLoader.swift`（新增）：统一图片加载器，actor。内存 NSCache（200 张 / 50MB）+ 磁盘缓存（caches/ImageCache，上限 200MB，超了按最久未用删到 80%）、ImageIO 降采样到显示尺寸、内存警告清内存缓存（磁盘不动）、只接受 HTTP 200 且能解成图的响应。
- `Features/Inbox/SenderAvatarView.swift`：头像改用 ImageLoader（Gravatar → 域名 favicon 的 fallback 链不变，降采样到显示尺寸 ×2）。
- `Features/Inbox/InboxView.swift`：回前台调 `refreshIfNeeded()`；列表底加 ProgressView 行，滚进视野触发 `loadMore()`（MailStore 里 1 秒防抖）。其余界面没动。
- `tasks/TASK-027.md`：顺手起草（v3 小组件，status: todo）。

怎么验证的：
- 编译以 PR 的 GitHub Actions 为准（附运行链接），真机未验证。
- SwiftMail 分页 API 是在钉住的提交 3b09f6e 源码上核实的：`Mailbox.Selection.latest`、`fetchMessageInfos(sequenceRange: ClosedRange<SequenceNumber>, options:)`、`FetchMessageInfoOptions.slim`、`.uidFlagsOnly` 都存在；`SequenceNumber(_ value: UInt32)` 是公开构造。
- 回归清单自查：没动图标、Info.plist、TabView、演示模式默认开、问候语、海鸥、开屏覆盖层，R1–R10 都不涉及。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机/真账号验证）：分页实测（QQ / Gmail 各 30 封以上，滚到底续取、顺序不错乱）；冷启动先出缓存再刷新；回前台 60 秒内不重复拉；断网退避重试 2 / 4 / 8 秒、不连续重连；头像磁盘缓存命中、内存警告后不崩；演示模式下不发起任何网络请求。

不确定的地方（问 Hark）：
1. 本地标已读/星标（main 上只改本地 + 缓存，服务器同步是 TASK-022 的范围，目前 blocked 等你定 `@unchecked Sendable`）：下一次同步会按「服务器为准」把本地标记覆盖回去——TASK-022 合进来之前这是预期行为，还是要改合并规则先保留本地标记？没敢自作主张改合并规则。
2. 退避重试只对网络错、最多 3 次（2 / 4 / 8 秒），失败后只留 `lastSyncError` 轻提示；要不要在界面上显示「正在重试」？目前没加。
3. 磁盘缓存上限 200MB、头像进磁盘缓存是否合适？头像本身不含凭据，但 Gravatar 请求会把邮箱 MD5 发出去（TASK-007 已说明，设置里可关）。

