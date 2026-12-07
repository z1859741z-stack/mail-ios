status: doing

# TASK-047 详情页：订阅邮件给退订入口（用 List-Unsubscribe 头）

背景：TASK-037 已在列表拉取时取到 List-Unsubscribe 头（只存了有/无的 Bool）；现在详情页对订阅邮件没有任何退订入口，用户想退订只能自己去找邮件里的退订链接。标准做法是读该头的目标：mailto: 就写信退订，http(s): 就在系统浏览器打开退订页。

## 要做
1. 把 List-Unsubscribe 的原始值带到详情页（现在 MailMessage 只存了 hasListUnsubscribe 的 Bool；是改存原始值，还是详情拉取时用 SwiftMail 的 fetchHeaderFields 再取一次，由实现定，写进汇报；只取 List-Unsubscribe 一个头，别多取）。
2. 详情页只在有退订目标的订阅邮件上显示退订入口（位置由实现定，别挡住原有顶栏/底部操作）；没有该头的邮件不显示。
3. mailto: 目标：跳写信页预填收件人（复用 TASK-031 的写信预填，不自动发送）；http(s): 目标：用系统浏览器打开（不走 App 内 WebView，不发凭据）。
4. 演示模式下不出现（演示邮件没有该头）；CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准
- 带 List-Unsubscribe 头的订阅邮件详情页有退订入口，点后按目标类型走写信预填或系统浏览器。
- 没有该头的邮件详情页外观不变。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
