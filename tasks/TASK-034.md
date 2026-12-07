status: draft

# TASK-034 取消完成：把已归档的邮件移回收件箱（服务器移回）

背景：TASK-026 只做了本地取消完成（`MailStore.cancelDone`，仅限没有
`imapUID` 的演示/示例邮件）。真实邮件点「完成」时已在服务器上归档移出
INBOX，本地只清标记会让它从 App 里消失，所以 `cancelDone` 现在直接拒绝
真实邮件，已处理 Tab 里真实邮件也没有「取消完成」入口。

## 要做（等 Hark 在 TASK-026 汇报里定方案再动手，本任务先别领）

1. 定方案：归档文件夹里的 UID 和 INBOX 里的 UID 不是同一个，怎么找到要
   移回的那封（按 Message-ID 搜归档文件夹？还是完成时记下归档后的 UID？），
   移回的目标永远是 INBOX 吗，Gmail / QQ 各家归档文件夹怎么取（复用
   `MailboxFolders` 的 `.archive` 映射）。
2. `MailStore.cancelDone` 接上服务器移回：本地先清完成标记，移回失败则
   回滚（与 `completeMessage` 归档失败回滚同一套做法）+ 轻提示。
3. 已处理 Tab 里真实邮件也给「取消完成」左滑入口。
4. CI 绿，不加依赖；凭据只走 Keychain。

## 验收

- 真实账号：已处理 Tab 里取消完成，邮件回到收件箱，网页端 INBOX 里也有。
- 移回失败不卡界面、不丢邮件（本地完成标记回滚，仍在已处理 Tab）。
- 演示模式下不发起任何网络请求。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。
