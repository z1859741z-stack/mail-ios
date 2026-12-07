status: doing

# TASK-027 v3 小组件：未读数 + 最近邮件（WidgetKit）

背景：ARCHITECTURE.md 路线图 v3 打磨项之一。主 App 已有统一收件箱、稍后、星标，桌面小组件只读不写：显示未读数和最近几封邮件，点开进 App。

## 要做
1. 新建 Widget Extension（WidgetKit + SwiftUI，系统框架，不加依赖）：小号（未读数 + 最近 1 封主题）、中号（未读数 + 最近 3 封：发件人 + 主题 + 时间）。
2. 数据来源：主 App 和组件共用 App Group，读 SwiftData 缓存的邮件头（不直接连 IMAP、不读 Keychain、不碰凭据）。演示模式下小组件只显示虚构内容或空状态，不显示真实邮件。
3. 刷新：主 App 同步完后调 `WidgetCenter.shared.reloadAllTimelines()`；组件 timeline 按系统策略刷新，不自己轮询。
4. 点组件打开主 App 对应页面（收件箱；点一封进详情用 deep link，App 内接住，没接住就只打开收件箱）。
5. CI 绿，不加依赖；界面按 SPEC 设计令牌（颜色/字号），不引入新样式。

## 验收
- CI 绿；模拟器截图（小号 + 中号，浅色各一张）放 PR 描述或 docs/design/screens/。
- 演示模式下不显示真实邮件；没加真实账号时显示空状态，不崩。
- 不确定的地方写进汇报问 Hark，不要猜（App Group 名字、deep link scheme 是否复用 Outlook 回调那个）。
