status: review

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

## 汇报

给 Hark：无。

改了哪些文件：
- `Core/Mail/MessageDetail.swift`：`MessageDetail` 加 `listUnsubscribe: String?`（List-Unsubscribe 头原始值，nil 表示没有该头；带默认值 nil，`plainOnly` 不用改）。
- `Core/Mail/SwiftMailProvider.swift`：`fetchMessageDetail(info:)` 里从 `info.additionalFields["list-unsubscribe"]` 取原始值传进 `MessageDetail`。没为这一个头多发请求：详情用的 `MessageInfo` 是列表拉取（`.slim` + `headerFields`，含 List-Unsubscribe）或 `resolveInfo` 补取时已取到的信头；App 重启后字典为空走 `resolveInfo` 也一样带这三个头，标记不会丢。
- `Features/Message/MessageDetailView.swift`：详情页头部下方、正文上方加「取消订阅」入口（`bell.slash` 图标 + 文字），只在解析出退订目标时显示，不挡顶栏和底部胶囊。解析 `List-Unsubscribe` 的 `<uri>` 列表（RFC 8058）：http(s) 目标用系统浏览器（Safari）打开，不走 App 内 WebView、不发凭据；mailto 目标跳写信页预填收件人（`?subject=` 有就预填主题），复用 TASK-031 预填，不自动发送。两个目标都有时优先网页链接（一键退订的常规做法）；都解析不出不显示入口。

怎么验证的：编译已通过：PR #45 的 GitHub Actions 运行 https://github.com/z1859741z-stack/mail-ios/actions/runs/47770549158（结论 success）。本机 Linux 无 Xcode，无法本地编译。
已实测：无（本机无 Xcode/模拟器）。
未验证：真机效果——带 List-Unsubscribe 头的订阅邮件详情页有没有退订入口、点后是不是按目标类型走写信预填或系统浏览器、没有该头的邮件外观是否不变；须 Hark 或伊森真机核实。mailto 的 `?subject=` 解析、双目标优先网页链接这两点也没真机验过。
实现说明：演示模式走 `plainOnly`，`listUnsubscribe` 为 nil，不显示入口、不发起任何网络请求；`mailto:` 地址为空或不含 `@` 时当解析失败，不显示入口。
回归清单 R1–R12 对照：只改详情页取数与入口显示，不碰图标、开屏、底栏、演示模式、问候、海鸥、账号胶囊、分类、搜索、后台刷新、网易分流、重启后取信。
