status: doing

# TASK-025 稍后持久化：杀进程不丢，到点回收件箱

背景：`Features/Inbox/InboxView.swift` 的 `deferMessage` 只把邮件 id 记进本轮内存
`deferredIds`（见该文件「持久化以后任务再做」注释），杀进程重进稍后就丢了；
也没有稍后时间，SPEC 要求的「到点自动回到收件箱顶部，行上显示小字『稍后回来』」
都没做。`MailMessage` / `CachedMessage` 目前也没有稍后时间字段。

## 要做

1. `MailMessage` / `CachedMessage` 加稍后时间字段（可空，SwiftData 持久化）；
   `deferMessage` 写缓存，启动时从缓存恢复，稍后 Tab 与现在一致。
2. 左滑「稍后」弹出时间选择（今晚 / 明早 / 下周 / 自选，按 SPEC 第 27 行），
   选完 toast「已稍后至 明早 8:00」可撤销（与删除 toast 同一套做法）。
3. 到点回收件箱：启动和回前台时检查一次，到点的邮件回到收件箱顶部；
   稍后 Tab 里未到点的行显示小字「稍后回来」。
4. 取消稍后保留（现有行为不变）。
5. CI 绿，不加依赖；凭据只走 Keychain。

## 验收

- 杀进程重进，稍后 Tab 里的邮件还在；到点后回前台，邮件回到收件箱顶部。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜（稍后时间是否要同步到服务器：IMAP 没有
  标准稍后字段，本地 only 还是自定义 flag，由 Hark 定）。
