status: doing

# TASK-044 重启后打开缓存邮件不再报「找不到邮件」

背景：`SwiftMailProvider.fetchBody(uid:)` 依赖内存字典 `infosByUID`。App 重启后字典为空，缓存里有 UID 也会抛 `messageNotFound`（注释说能用，实际不行）。附件下载等按 UID 取的地方同理请一并检查。

## 要做
1. 字典里没有时，直接按 UID 向服务器取（UID FETCH，正文用 BODY.PEEK 不标已读），或从缓存补齐必要信息；不要求先拉一遍收件箱。
2. 只在 UID 在服务器上确实不存在（已删/已移走）时才报错，报错文案中文、不崩。
3. 在 docs/REGRESSIONS.md 登记一行。
4. CI 绿，不加依赖。

## 验收
- 杀进程重开、不下拉刷新，直接点缓存里的真实邮件能打开正文（写测试或说明验证方式）。
- 演示模式不受影响。
