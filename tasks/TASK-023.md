status: review

# TASK-023 开屏图标深色模式用深色版

背景：TASK-019 的开屏图标用 `LaunchIcon` imageset（复用 AppIcon-1024.png，
浅色版），深色模式下开屏底色是黑的，浅色图标也能看，但和系统启动屏
（深色模式显示深色版 AppIcon）不一致，会闪一下。

## 要做

1. `App/Assets.xcassets/LaunchIcon.imageset/` 里加深色变体（复用
   `AppIcon-1024-Dark.png`，appearances luminosity dark），浅色继续用
   `AppIcon-1024.png`。
2. `LaunchCoverView` 不改逻辑，只确认深色模式下显示的是深色版图标
   （imageset 变体由系统按外观自动选）。
3. CI 编译通过；不加依赖。

## 验收

- 浅色 / 深色模式下开屏图标分别与系统启动屏的图标一致，不闪。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无。

改了哪些文件：
- `App/Assets.xcassets/LaunchIcon.imageset/LaunchIcon-1024-Dark.png`（新增，与
  `AppIcon.appiconset/AppIcon-1024-Dark.png` 逐字节相同，1024×1024）。
- `App/Assets.xcassets/LaunchIcon.imageset/Contents.json`：加第二条
  `{"appearances": [{"appearance": "luminosity", "value": "dark"}]}`，
  写法与 `AppIcon.appiconset/Contents.json` 的深色条目一致。
- `LaunchCoverView` 未改逻辑：`Image("LaunchIcon")` 由系统按外观自动选图，
  已确认代码里就是这一行（第 43 行），无需改动。
- 顺手起草 `tasks/TASK-025.md`（稍后持久化，status: todo）。

怎么验证的：
- 编译已通过（PR #15 的 GitHub Actions，运行链接：
  https://github.com/z1859741z-stack/mail-ios/actions/runs/47699767882），真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的
  GitHub Actions 结果为准。
- 回归自查（docs/REGRESSIONS.md）：R1 新图在 imageset 内、随 Contents.json
  编进 Assets.car；其余 R2–R10 未碰（没改 Info.plist、TabView、演示模式、
  问候语、布局、hitTesting）。

未验证（须真机验证）：浅色 / 深色模式下开屏图标分别与系统启动屏的图标一致，不闪。
