status: review

# TASK-010 v3 分类：人 / 通知 / 推广

背景：按 ARCHITECTURE.md 路线图 v3 打磨，搜索（TASK-009）之后的下一项是分类。只做本地规则分类，不调任何服务器端接口、不加依赖。

## 要做
1. 收件箱顶部加分类切换（人 / 通知 / 推广 / 全部），默认全部；分类结果只影响列表显示，不动缓存和同步。
2. 分类规则先走本地启发式：发件人在通讯录/已回复过的地址算“人”；发件域名是银行、运营商、电商订单/物流、系统通知类算“通知”；其余营销、订阅、广告类算“推广”。规则写在一个地方（`Core/Mail/` 下单独文件），别散在 UI 里。
3. 规则命中不确定时默认归“人”，别把正常邮件扔进推广。
4. CI 编译通过；最低 iOS 26.0（见 TASK-015），直接用原生液态玻璃，不写回退。

## 验收
- 四个分类切换后列表只显示对应邮件，无结果给中文空状态。
- 正常往来邮件不被分进推广。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：任务第 2 条说「发件人在通讯录/已回复过的地址算人」，但 App 里没有通讯录数据源（没接 Contacts，也没申请权限），我只用了后半句——「已回复过的地址」取自已发送记录的收件人（`SentMessage.toAddresses`）；通讯录以后要接请另开任务。另外：分类只筛收件箱列表（来信/订阅两个分组），星标、稍后、已处理三个 Tab 不筛；若想要全局筛，请说一声。

改了哪些文件：
- `Core/Mail/MessageClassification.swift`：新增 `MailCategory`（全部/人/通知/推广）与 `MailMessage.category(repliedAddresses:)`，规则集中在这一个文件。判定顺序：已回复过的地址 → 人；营销类本地部分（newsletter、marketing、promo、offers、digest…）→ 推广；系统通知类本地部分（noreply、notify、verify、security…）→ 通知；银行/运营商/电商订单物流/系统通知类域名 → 通知；其余群发地址（原 `isSubscriptionSender`）→ 推广；都不命中 → 人。`gmail.com` / `qq.com` 这类个人邮箱域名不在通知表里，真人用它们发来的仍算人。
- `Features/Inbox/InboxView.swift`：收件箱顶部问候区下加分段切换（人/通知/推广/全部，默认全部）；分类只影响列表显示，不动缓存和同步；无结果时中文空状态「这个分类下没有邮件」。
- `tasks/TASK-030.md`：顺手起草（仅看未读开关，status: todo）。

怎么验证的：
- 编译已通过（PR #20 的 GitHub Actions，运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47712503116），真机未验证。
- 回归自查（docs/REGRESSIONS.md）：只加了分类规则与收件箱顶部分段切换，R1–R10 都没碰——图标、Info.plist、原生 TabView（`tabBarMinimizeBehavior` 还在）、demoMode 默认 true、问候语、海鸥布局、账号胶囊、开屏覆盖层都没动；原有的 `isSubscription` 判定原样保留，来信/订阅分组逻辑没变。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机验证）：
- 真机上四个分类切换：列表只显示对应邮件、无结果空状态、正常往来邮件不被分进推广。
- 边界提醒：`newsletter@银行域名` 这类地址会判推广（营销本地部分优先于域名）；`noreply@非通知域名` 判通知（本地部分规则）。若 Hark 想调顺序，请说一声。

