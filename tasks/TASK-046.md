status: review

# TASK-046 列表行按压反馈按 SPEC 改成透明度 0.6

背景：TASK-036 审计时发现，邮件行的点按反馈是 `PressScaleButtonStyle`（按下缩放 0.98），而 docs/design/SPEC.md「设计令牌」写的是「按压透明度 0.6」。现在按下去是缩小，不是变淡，和 SPEC 不一致。

## 要做
1. `PressScaleButtonStyle` 改成按下时透明度 0.6（SPEC 原话）；缩放 0.98 是否保留，由实现定，写进汇报。
2. 只改收件箱 / 稍后 / 星标 / 已处理 / 搜索各 Tab 的邮件行（都走 `PressScaleButtonStyle`），别处不用这个样式的不动。
3. 外观除按压反馈外不变，不动布局、不动文字。
4. CI 绿，不加依赖。

## 验收标准
- 点按邮件行时行变淡（透明度 0.6），松开恢复。
- 其余外观与改前一致（真机看）。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无。

改了哪些文件：
- `Features/Inbox/InboxView.swift`：`PressScaleButtonStyle` 改成 `PressFadeButtonStyle`，按下时透明度 0.6、松开恢复（SPEC 设计令牌原话）；0.98 缩放去掉了，只留变淡——SPEC 只定义了按压透明度，同时保留缩放会是双重反馈，且审计发现的问题本就是「按下去是缩小，不是变淡」。结构名也跟着改了（原来叫 PressScale 再叫它会误导），两处调用点一起改（收件箱行、稍后/搜索行），都是邮件行，别处不用这个样式的不动。

怎么验证的：编译已通过：PR #44 的 GitHub Actions 运行 https://github.com/z1859741z-stack/mail-ios/actions/runs/47771808325（结论 success）。本机 Linux 无 Xcode，无法本地编译。
已实测：无（本机无 Xcode/模拟器）。
未验证：真机效果——点按邮件行时行是不是变淡（透明度 0.6）、松开恢复、其余外观与改前一致；须 Hark 或伊森真机核实。
回归清单 R1–R12 对照：只改邮件行按压反馈的样式，不碰图标、开屏、底栏、演示模式、问候、海鸥、账号胶囊、分类、搜索、后台刷新、网易分流、重启后取信。
