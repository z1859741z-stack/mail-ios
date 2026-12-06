status: doing
# TASK-019 开屏 + 入场动画（第 4 版，伊森 2026-12-07 02:52 批准）

参考代码：docs/reference/launch/（.swift.txt，防止被编进工程）（另一个 AI 写的，只作参考，按下面改动后接入，不要原样照抄）。
在 TASK-015 合并后做（要改根视图，别和 015 冲突）。

必须改：
1. **大 bug**：`LaunchCoverView` 里 `.allowsHitTesting(!isPresented)` 写反了，开屏淡出后透明覆盖层会挡住全屏所有点击。改为 `.allowsHitTesting(isPresented)`。
2. 图标别用 SF Symbol `envelope.fill`，用 App 自己的图标（新建 imageset 放图标图片，或复用 AppIcon 的 PNG），避免系统启动屏和开屏图标不一致闪一下。
3. 停留时间 0.65 秒改为 0.3 秒；退场 0.45 秒保持；reduceMotion 时 0.1 秒。
4. 底部 Tab 的入场动画去掉：底栏是系统原生 TabView，不能加偏移/缩放（REGRESSIONS 底栏规则）。
5. 只在冷启动播一次；从后台回来不播。
6. 根视图按现有工程合并，不要新建第二个 RootView，不碰 TabView 结构。
7. 演示模式（TASK-017）下同样生效。

其余（入场幅度 ≤6pt、0.985–1 缩放、行延迟 0.03 最多 12 行、问候区 0.06）照参考 README。
