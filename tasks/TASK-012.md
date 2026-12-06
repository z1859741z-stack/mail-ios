status: review

# TASK-012 写信页和设置页按 SPEC 打磨

> 总规范见 docs/design/SPEC.md 第 3、4 节。排在 TASK-007、TASK-008 之后。

1. 写信页：收件人联想（从已收邮件提取联系人）+ 胶囊 token、发件账号切换、草稿自动保存、发送动画与失败重试，风格与收件箱一致。
2. 设置：顶栏头像进入的 sheet；账号列表/添加、同步开关、外观（跟随系统/浅/深）、远程图片、远程头像、减弱动画开关，存 UserDefaults。
3. CI 绿，不加依赖。

## 汇报

给 Hark：退格键删胶囊没做——标准 token 输入框里输入框空着时按退格删最后一个胶囊，需要自定义 UITextField 包装，本轮没做；胶囊上的 × 可以移除。若想要这手感，请说一声，我另开任务做（不堵本轮合并）。

改了哪些文件：
- `Features/Compose/ComposeView.swift`：写信页重写。收件人联想取自已收邮件的发件人（按地址去重，姓名/地址包含匹配，前 5 条），点联想或回车（含 @ 才）进胶囊，胶囊点 × 移除；草稿自动保存到 UserDefaults（`composeDraft`，JSON，只存收件人/主题/正文/发件账号，不含凭据），输入防抖 0.5 秒，打开写信页恢复草稿，发送成功后清除，工具栏垃圾桶可丢弃草稿；发送成功播纸飞机上滑动画（0.7 秒）再退出，不再弹「已发送」框；发送失败显示中文错误 +「重试」按钮；列表换成与收件箱一致的 plain 风格 + `ThemeBackgroundSpots` 背景。发件账号切换沿用原来的 Picker。
- `Features/Accounts/AccountsView.swift`：设置页新增外观分段切换（跟随系统/浅色/深色）、减弱动画开关、每账号「同步」开关。
- `Core/Models/StoredAccount.swift`：新增 `syncEnabled`（默认 true，SwiftData 轻量迁移自动补）。
- `Core/Models/Account.swift`：跟进加 `syncEnabled`（默认 true），`init(stored:)` 映射它；另修了一处本轮引入的编译错：加显式初始化器时漏了 struct 的右大括号。
- `Core/Mail/MailStore.swift`：`fetchPageFromServer` 跳过同步关掉的账号；`syncInbox` 第 0 页合并时把关同步账号的缓存并进来（否则全量替换会让它的已缓存邮件从列表消失）；新增 `setSyncEnabled`。
- `Core/UI/Theme.swift`：新增 `AppAppearance`（跟随系统/浅色/深色）。
- `App/MailAppApp.swift`：根视图按设置读 `appearance` 定 `preferredColorScheme`。
- `Core/UI/EntranceAnimation.swift`：入场动画同时看 App 内减弱动画开关（与系统设置是「或」）。
- `tasks/TASK-031.md`：顺手起草（回复/全部回复/转发，status: todo）。

怎么验证的：
- 编译已通过（PR #21 的 GitHub Actions，运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47715675708），真机未验证。第一轮 CI 红过一次：`Account.swift` 漏右大括号，已补上重推才绿。
- 回归自查（docs/REGRESSIONS.md）：R1–R10 都没碰——图标、Info.plist、原生 TabView（`tabBarMinimizeBehavior` 还在）、demoMode 默认 true、问候语、海鸥布局、账号胶囊、开屏覆盖层都没动；`sendMail` 签名没变，发送路径没改。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须真机验证）：
- 真机上：收件人联想与胶囊、草稿关掉重进还在、发送动画、发送失败重试、外观三档切换、减弱动画开关、每账号同步开关（关掉后不再拉取、已缓存邮件仍显示）。
- SwiftData 轻量迁移：老库加 `syncEnabled` 属性后自动补 true、老数据不丢——须真机上已有账号的机器验证，模拟器全新安装看不出来。

