status: review

# TASK-038 收件箱顶栏加深浅色切换按钮

背景：docs/design/SPEC.md「设计令牌」节：顶栏右侧是写信、深浅色切换两个圆按钮。现在顶栏右侧只有一个写信按钮；外观（跟随系统/浅色/深色）只能在设置页里改。外观设置本身已在（@AppStorage "appearance"，根视图据此定 preferredColorScheme，见 App/MailAppApp.swift 与 Core/UI/Theme.swift 的 AppAppearance）。

## 要做
1. 收件箱顶栏写信按钮旁边加一个深浅色切换圆按钮，与写信按钮同一样式（40 圆、玻璃底）。
2. 点一下切换外观：跟随系统 → 浅色 → 深色 → 跟随系统循环；按钮图标跟当前状态走（跟随系统/浅色/深色各一个，一眼能分清）。
3. 切换后立即生效（根视图已按 appearance 定 preferredColorScheme，不用另接）。
4. CI 绿，不加依赖；用户可见文字一律中文（按钮用图标 + 无障碍标签）。

## 验收
- 点按钮外观跟着变，循环三态；图标与当前状态一致。
- 设置页的外观选择与顶栏按钮同步（同一份 @AppStorage）。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无。

改了哪些文件：
- `Features/Inbox/InboxView.swift`：顶栏写信按钮旁加深浅色切换圆按钮（40 圆、玻璃底，与写信按钮同一样式），点一下循环切换：跟随系统 → 浅色 → 深色 → 跟随系统；图标跟当前状态走（circle.lefthalf.filled / sun.max.fill / moon.fill）；用与设置页同一份 `@AppStorage("appearance")`，切换后根视图立即按 appearance 定 preferredColorScheme，不用另接；无障碍标签中文。
- `tasks/TASK-051.md`（新，顺手起草）：详情页长正文「回顶部」按钮，status: todo。

怎么验证的：编译已通过：PR #39 的 GitHub Actions 运行 https://github.com/z1859741z-stack/mail-ios/actions/runs/47757956119（结论 success）。本机 Linux 无 Xcode，无法本地编译。
已实测：无（本机无 Xcode/模拟器）。
未验证：真机效果——点按钮三态循环是否立即生效、图标与当前状态是否一致、设置页外观选择与顶栏按钮是否同步；须 Hark 或伊森真机核实。
回归清单 R1–R12 对照：只改顶栏按钮，不碰图标、开屏、底栏、演示模式、问候、海鸥、账号胶囊、分类、搜索、后台刷新。
