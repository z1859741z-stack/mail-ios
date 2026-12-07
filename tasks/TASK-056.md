status: todo

# TASK-056 搜索：服务器补查增加正文 TEXT 搜索（等 Hark 定）

背景：TASK-048 的服务器补查只搜主题 / 发件人（HEADER），没搜正文 TEXT。
用户搜正文里的词时，服务器上没同步下来的旧邮件还是搜不到。

## 要做
1. 等 Hark 在 TASK-048 汇报里定：正文 TEXT 搜索要不要加（慢、有的服务器不支持）。
2. 如果定加：在 SwiftMailProvider.searchServer 的 criteria 里加上 `.text(query)`（与 subject / from 用 `.or` 并起来），或单独发一次 TEXT 搜索再合并去重；注意正文搜索在有的服务器上很慢，补查失败仍静默只显示本地结果。
3. 如果定不加：把本任务改成 blocked / 关闭，理由写进汇报。

## 验收标准
- Hark 定了加：搜正文关键词时服务器上的旧邮件能出现在结果里。
- Hark 定了不加：本任务关闭，不留尾巴。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
