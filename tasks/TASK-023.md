status: doing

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
