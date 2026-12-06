# 邮件 App 开屏 + 入场动画（SwiftUI，iOS 26）

只包含开场动画相关代码，不含邮件列表、IMAP、收发信逻辑。可直接放进现有 MailApp 工程。

## 文件结构

```
Sources/
├── Core/UI/
│   └── EntranceAnimation.swift      # 首页 / 列表行入场修饰器
└── Features/Launch/
    ├── LaunchCoverView.swift        # 开屏覆盖层（柔光 + 渐变图标）
    └── RootView+Launch.swift        # 根视图接入口示例
```

## 接入步骤

1. 把 `Sources` 下两个目录复制进 Xcode 工程，保持相对路径。
2. 用 `RootView+Launch.swift` 里的示例替换现有 `RootView`；首页视图名、`MailStore` 按现有工程对应调整。
3. 列表行调用：
   ```swift
   .rowEntrance(appeared: !coverPresented, index: index)
   ```
4. 问候区 / 顶栏调用：
   ```swift
   .entranceAppear(appeared: !coverPresented, delay: 0.06)
   ```
5. 底部胶囊 Tab 调用：
   ```swift
   .entranceAppear(appeared: !coverPresented, delay: 0.18)
   ```

## 动画节奏（对应已定稿的 HTML 原型 v4）

| 阶段 | 时长 / 延迟 | 动作 |
|---|---|---|
| 覆盖层停留 | 0.65 秒 | 图标与柔光静态显示，无旋转、无进度条 |
| 覆盖层退场 | 0.45 秒 easeOut | 透明度 1→0，缩放 1→0.98 |
| 首页整体 | 0.5 秒弹簧 | 缩放 0.985→1、上移 6pt→0、淡入 |
| 问候区 | 延迟 0.06 秒 | 淡入 + 上移 6pt |
| 邮件行 | 每行延迟 0.03 秒 | 最多排到第 12 行，之后不再排队 |
| 底部 Tab | 延迟 0.18 秒 | 淡入 + 上移 |

## 硬性规则（和 iOS 原生手感保持一致）

- **不要转圈、不要进度条、不要应用名字文字**：启动屏只负责静态占位，加载圈属于进首页后的下拉刷新场景。
- **图标用 SF Symbol**（`envelope.fill`），不要用 emoji。
- **退场只用透明度 + 极轻缩放**，不要加 `blur`、`rotation`、大位移。
- **幅度压小**：位移 ≤ 6pt，缩放区间 0.985–1.0；缓动用弹簧收尾，不用大弹性。
- **尊重减弱动态效果**：`reduceMotion` 开启时覆盖层几乎立刻淡出，页面不做位移和缩放（代码已处理，不要在视图里绕过）。
- **覆盖层不要用 `if coverPresented { ... }` 移除**：保留在 ZStack 里淡出，透明度 0 后通过 `allowsHitTesting` 自动不拦截点击。

## 配色（与工程设计令牌一致）

- 图标渐变：`#2B4E7A` → `#1F3A5F`（左上到右下）
- 图标柔光：`rgba(125,176,214,0.35)` 径向渐变
- 投影：`rgba(31,58,95,0.32)`，半径 18，偏移 y 12
- 覆盖层底色：`Color(.systemBackground)`，自动跟随浅 / 深色模式

## 与现有代码的关系

- 不碰 SwiftData、Keychain、IMAP/SMTP、页面导航。
- 网络同步仍在首页 `.task` 里异步执行，动画不阻塞首帧。
- 如果现有工程已有 `RootView`，以示例为准合并状态变量 `coverPresented`，不要重复声明视图。
