status: review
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

## 汇报

给 Hark：无。规则全按任务文件和参考 README 做，不改架构、不加依赖、不改最低系统；下面几处拿不准的已列出，Hark 事后审时定。

改了哪些文件：
- `Features/Launch/LaunchCoverView.swift`（新建）：按参考代码接入，改了任务列的 4 点——hitTesting 条件修成按 isPresented 拦截（R10）；图标改用 App 自己的图标（`LaunchIcon` imageset，复用 AppIcon-1024.png）；停留 0.65 秒 → 0.3 秒，退场 0.45 秒不变，reduceMotion 0.1 秒；退场定时器只排一次（`dismissScheduled` 守着），从后台回来不重播。
- `Core/UI/EntranceAnimation.swift`（新建）：按参考代码接入，`entranceAppear`（问候区 0.06 秒）+ `rowEntrance`（行延迟 0.03 秒，最多 12 行），幅度 ≤6pt、缩放 0.985–1，reduceMotion 直接显示终态。
- `App/Assets.xcassets/LaunchIcon.imageset/`（新建）：Contents.json + 复用的 AppIcon-1024.png 副本。
- `App/MailAppApp.swift`：`RootView` 改成 ZStack（收件箱 + 开屏覆盖层），`coverPresented` 是 @State，进程内只建一次；另顺手把 RootView 注释里过时的「不用系统 TabView、底部是悬浮胶囊」改成现状（TASK-015 已是原生 TabView）。
- `Features/Inbox/InboxView.swift`：新增 `entranceAppeared` 参数（默认 true，由根视图的开屏状态控制）；删了原来内部的 `appeared` 状态和 `.onAppear` 自启动；顶栏 + 问候区加 `.entranceAppear(delay: 0.06)`；收件箱行和其他 Tab 的行改用 `.rowEntrance`（原来是 10pt 位移、0.35 秒 easeOut、最多 10 行，现按参考 README 改成 6pt、弹簧 0.5 秒、最多 12 行）。
- `tasks/TASK-023.md`：顺手起草（开屏图标深色模式用深色版，status: todo）。

怎么验证的：
- 编译已通过（PR #13 的 GitHub Actions，macOS 模拟器编译，不签名不出包；运行链接：https://github.com/z1859741z-stack/mail-ios/actions/runs/47697628905），真机未验证。
- 第一轮 CI 曾红过一次：`LaunchCoverView` 里 `let presented = isPresented` 拿到的是 Bool 不是 Binding，报错 `value of type 'Bool' has no member 'wrappedValue'`；已改成 `let presented = $isPresented`，重推后 CI 绿。这是本任务第一次失败，未到两次改 blocked 的线。
- 回归自查：R10（开屏遮挡）本任务修——源码里已无写反的那行（ipa.yml 也会 grep 拦）；R4（底栏原生）本任务不动，底栏没加任何入场动画；R1/R2/R3/R5/R6/R7/R8/R9 与本任务无关，没动。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。模拟器截图和 10 秒录屏本机做不了，等 Hark 在 Mac 上补或伊森真机验证。

未验证（须真机/模拟器验证）：开屏图标与系统启动屏是否一致、有无闪一下；0.3 秒停留 + 0.45 秒退场的节奏；问候区/邮件行分层入场的效果；从后台回来确实不重播；reduceMotion 下 0.1 秒退场；深色模式下的开屏；演示模式下开屏同样生效。

不确定的地方（问 Hark）：
1. 参考代码的 RootView 示例对整个 InboxView 加了 `entranceAppear`（首页整体缩放 0.985–1），本任务没采纳：那样会连系统原生 TabView 一起缩放/偏移，违反 REGRESSIONS R4（底栏不能加偏移/缩放）。只对顶栏 + 问候区和邮件行做入场，Tab 栏不动。若想要首页整体入场，请 Hark 定怎么做才不碰底栏。
2. 退场定时器没按参考代码用 `DispatchQueue.main.asyncAfter`，改用 `Task { @MainActor }` + 只抓 `$isPresented` 这个 Binding，Swift 6 严格并发下能编过；行为一致（0.3 秒后翻 false），若 Hark 更想要参考的写法请说一声。
3. `LaunchIcon` 目前只有浅色版（复用 AppIcon-1024.png），深色模式也用同一张；深色版已起草 TASK-023，等排期。
4. 「只在冷启动播一次」靠 RootView @State 进程内只建一次 + 定时器只排一次实现，没接 scenePhase；从后台回来不重播这一点是设计推断，未在真机上验证过。
