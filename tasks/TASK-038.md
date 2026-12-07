status: doing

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
