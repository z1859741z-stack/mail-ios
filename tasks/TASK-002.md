status: review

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

## 汇报
- 改了哪些文件：
  - `project.yml`：两处 deploymentTarget 从 26.0 改为 18.0（options 和 targets.MailApp）。
  - 新增 `Core/UI/AdaptiveGlass.swift`：`View.adaptiveGlass(in:)`（iOS 26 `.glassEffect(.regular, in:)`，iOS 18–25 `.background(.ultraThinMaterial, in:)`）和 `View.adaptiveGlassButtonStyle(prominent:)`（iOS 26 `.glass` / `.glassProminent`，iOS 18–25 `.borderedProminent`）。全工程唯一的 `if #available(iOS 26, *)` 判断点。
  - `Features/Inbox/InboxView.swift`：写信浮动按钮的 `.buttonStyle(.glass)` 改为 `.adaptiveGlassButtonStyle()`。
  - 新增 `tasks/TASK-003.md`（status: todo，v1 真 IMAP 收信草案）。
- 怎么验证的：全工程 grep，`.glassEffect` / `.buttonStyle(.glass` 只在 `Core/UI/AdaptiveGlass.swift` 出现；其余 iOS 18 之后 API 核查：`Tab` 带内容闭包（iOS 18）、`.translationTask`（iOS 18，Translation 框架不动）、`.topBarLeading/.topBarTrailing`（iOS 17）、`NavigationStack`（iOS 16），均在 iOS 18 底线内，无需回退。
- 已实测：PR #2 的 GitHub Actions 编译通过（macOS 模拟器编译，不签名），运行链接 https://github.com/z1859741z-stack/mail-ios/actions/runs/47656358048。
- 未验证：真机未验证（本机 Linux 无 Xcode，iOS 18 真机和 iOS 26 真机上的玻璃/回退外观都需真机看）。
- 问 Hark：TASK-003 的 IMAP 库选型由 Hark 定（见 TASK-003.md），Muse 未定。
