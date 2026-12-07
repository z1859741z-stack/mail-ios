status: review

# TASK-061 已发送详情页：显示附件个数

背景：TASK-058 只在已发送列表行上加了回形针 + 附件个数；点进详情页
（SentDetailView）还看不到这封带了几个附件，想确认只能回列表翻。

## 要做
1. 已发送详情页（SentDetailView）里，有附件时显示回形针图标 + 附件个数
   （如「2 个附件」），和列表行同一套写法；没附件的不显示。
2. 只记个数，不记附件数据、不记文件名、不进日志（沿用 TASK-058 的
   `SentMessage.attachmentCount`）。
3. CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准
- 带附件发出去的信，点进已发送详情能看到回形针 + 个数；不带附件的没有。
- 老的已发送记录（attachmentCount 为 0）正常显示，不丢、不崩。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无

改了什么：
- `Features/Compose/SentView.swift`：`SentDetailView` 里日期行下面加了附件
  标记，有附件时显示「N 个附件」+ 回形针（`Label`，和列表行同一套写法，
  `sent.attachmentCount > 0` 才显示）；没附件的不显示。
- `tasks/TASK-064.md`：起草的下一个任务（已发送详情页显示抄送/密送）。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 未验证（须真机）：带附件发出去的信，点进已发送详情能看到回形针 +
  个数；不带附件的没有；老的已发送记录（attachmentCount 为 0）正常显示。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的
  GitHub Actions 结果为准。
