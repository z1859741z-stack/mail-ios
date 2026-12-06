status: doing

# TASK-002 最低系统降到 iOS 18，液态玻璃自适应

背景：伊森 2026-12-06 要求最低 iOS 18（以后可能上架 App Store），纯免费。见 ARCHITECTURE.md。

## 要做
1. `project.yml` 两处 deploymentTarget 从 26.0 改为 18.0。
2. 新建 `Core/UI/AdaptiveGlass.swift`，统一封装：
   - `View.adaptiveGlass(in shape:)`：iOS 26 用 `.glassEffect(...)`，iOS 18–25 用 `.background(.ultraThinMaterial, in: shape)`。
   - 玻璃按钮样式：iOS 26 `.buttonStyle(.glass)` / `.glassProminent`，iOS 18–25 `.borderedProminent`。
   - 判断只写在这一个文件里（`if #available(iOS 26, *)`）。
3. 把现有所有直接用 iOS 26 专属 API 的地方换成上面的封装。
4. 其余用到 iOS 18 之后 API 的地方同样包 `#available` 并回退。Translation 框架 iOS 18 可用，不动。
5. CI 编译通过。

## 验收
- deploymentTarget 18.0，CI 绿。
- 全工程 grep 不到裸用的 `.glassEffect` / `.buttonStyle(.glass` （只在 AdaptiveGlass.swift 里出现）。
- 顺手起草 TASK-003（按路线图：v1 真 IMAP 收信，QQ + Gmail，凭据存 Keychain），直接写 `status: todo`。
