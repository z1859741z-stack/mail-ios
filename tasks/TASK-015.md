status: review

# TASK-015 最低版本改为 iOS 26，删掉 18–25 回退

> 伊森 2026-12-07 01:50 定；02:01 真机截图显示底栏仍是自绘胶囊，不是系统液态玻璃，伊森很不满意。**最高优先级，TASK-013 合并后立刻做。**优先级：TASK-013 合并后立刻做，排在 TASK-014 之前（它会动很多文件，避免和别的 PR 冲突，做的时候不要并行别的界面任务）。

1. project.yml 两处 deploymentTarget 改 26.0，重新生成工程。
2. 删除所有 `#available(iOS 26, *)` 分支里的旧版回退；`Core/UI/AdaptiveGlass.swift` 简化为直接 `.glassEffect` / `.buttonStyle(.glass)`，或删掉封装改原生调用。
3. **底部导航必须换成 iOS 26 系统原生 `TabView`**（`Tab` + `Tab(role: .search)` + `.tabBarMinimizeBehavior(.onScrollDown)` + 收件箱 `.badge(未读数)`），删掉自绘的 InboxTabBar。玻璃和下滑缩小由系统提供，别自己画。顺序：收件箱/稍后/星标/已处理/搜索（第 4 个是「已处理」，不是「全部邮件」）。
4. 不改功能和样式；CI 绿，不加依赖。

## 汇报

给 Hark：无。最低 iOS 26 是伊森 2026-12-07 01:50 已定、ARCHITECTURE.md 已写明，本 PR 只是落实，不需另行拍板；不改架构、不加依赖。按 README「不互等」流程，CI 绿后自合并。

改了哪些文件：
- `project.yml`：两处 deploymentTarget 由 18.0 改 26.0。
- `Core/UI/AdaptiveGlass.swift`：删掉 `#available(iOS 26, *)` 分支和 18–25 回退，直接 `.glassEffect` / `.buttonStyle(.glass)`（补了 `@ViewBuilder`，否则两分支 `some View` 类型不一致编不过）。
- `Features/Inbox/InboxTabBar.swift`：删除（自绘底栏 + 旧 `InboxTab` 枚举）。
- `Features/Inbox/InboxView.swift`：底栏换成 iOS 26 原生 `TabView`（收件箱/稍后/星标/已处理/搜索，`.tabBarMinimizeBehavior(.onScrollDown)`，收件箱 `.badge(未读数)`）；每个 Tab 各自一个 `NavigationStack`；第 4 个 Tab 由「全部邮件」改为「已处理」（本轮内存记 `doneIds`，IMAP 归档是 TASK-008 的范围）；去掉了给自绘底栏留的底部 84pt 占位。
- `tasks/TASK-019.md`：原先顺手起草的是 v3 小组件；rebase 时 Hark 已在 main 上把 TASK-019 定为开屏动画（ee9c033），取了他的版本，本 PR 不再起草新任务，小组件以后再单独立任务。

注意一个 API 坑：光写 `Tab(role: .search)` 时它的 TabValue 是 Never，和带 value 的 Tab 混用编不过（`buildExpression requires MainTab and Never be equivalent`）；改成 `Tab(value: .search, role: .search)` 才通过，role 仍让系统渲染成右侧圆形玻璃按钮。

怎么验证的：
- 编译已通过（PR #10 的 GitHub Actions，macOS 模拟器编译，不签名不出包；运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47687505640/job/146202269660），真机未验证。
- 回归自查：R4（源码已无 InboxTabBar，已有 tabBarMinimizeBehavior）、R5（MinimumOSVersion 由 project.yml 的 26.0 生成）对照通过；R6 由 TASK-017（PR #11）补。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。

未验证（须 Hark 在 Mac 模拟器上补或伊森真机验证）：底栏玻璃外观、列表下滑时底栏缩成小胶囊、上滑恢复、未读角标显示/隐藏、搜索 Tab 点按表现（目前仍是「搜索即将上线」占位页，真正搜索是 TASK-011）、已处理 Tab 的完成/取消行为、横竖屏与深浅色下的底栏。

已知限制：`doneIds` 只记在本轮内存里，重启 App 就丢，持久化 + IMAP 归档等 TASK-008；`.badge(0)` 时系统不显示角标。
