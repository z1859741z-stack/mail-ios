status: doing

# TASK-015 最低版本改为 iOS 26，删掉 18–25 回退

> 伊森 2026-12-07 01:50 定；02:01 真机截图显示底栏仍是自绘胶囊，不是系统液态玻璃，伊森很不满意。**最高优先级，TASK-013 合并后立刻做。**优先级：TASK-013 合并后立刻做，排在 TASK-014 之前（它会动很多文件，避免和别的 PR 冲突，做的时候不要并行别的界面任务）。

1. project.yml 两处 deploymentTarget 改 26.0，重新生成工程。
2. 删除所有 `#available(iOS 26, *)` 分支里的旧版回退；`Core/UI/AdaptiveGlass.swift` 简化为直接 `.glassEffect` / `.buttonStyle(.glass)`，或删掉封装改原生调用。
3. **底部导航必须换成 iOS 26 系统原生 `TabView`**（`Tab` + `Tab(role: .search)` + `.tabBarMinimizeBehavior(.onScrollDown)` + 收件箱 `.badge(未读数)`），删掉自绘的 InboxTabBar。玻璃和下滑缩小由系统提供，别自己画。顺序：收件箱/稍后/星标/已处理/搜索（第 4 个是「已处理」，不是「全部邮件」）。
4. 不改功能和样式；CI 绿，不加依赖。
