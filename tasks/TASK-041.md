status: review

# TASK-041 附件下载改分块取，显示真实进度

背景：TASK-033 的附件下载是一次 `fetchPart` 等整个 part 回来，SwiftMail 不给字节进度，界面只能转圈；取消也只是 UI 层不再等，底层 FETCH 可能跑完（60 秒超时）才释放连接。SwiftMail 1.18.0 有按字节范围取的接口 `fetchPart(section:of:offset:count:)`（`BODY.PEEK[section]<offset.count>`，不标已读）。

## 要做
1. `SwiftMailProvider.fetchAttachmentData` 改成分块取：按固定块大小（例如 256KB 或 1MB，由实现定，写进汇报）循环取，拼成完整数据再解码；块大小写进汇报。
2. 下载进度回调到详情页附件行：显示真实百分比（已下字节 / BODYSTRUCTURE 报的大小）；大小未知时退回转圈。
3. 取消时停止取下一块，已下的块丢掉，不写临时文件。
4. 其余行为不变：超大先确认、下载完写临时文件给 Quick Look、用完清理。
5. CI 绿，不加依赖；失败提示中文。

## 验收标准
- 大附件下载时行上显示真实百分比，数字随下载走。
- 点取消立刻停，不再继续取块，行回 idle。
- 下完能正常打开 Quick Look。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：无。

改了哪些文件：
- `Core/Mail/SwiftMailProvider.swift`：`fetchAttachmentData`（id / uid 两个入口 + 私有实现）改成分块取：每块 256KB，同一 IMAP 连接上顺序发 `BODY.PEEK[section]<offset.count>`（不标已读），取完拼起来一次解码（`MessagePart.decodedData()`，块边界不影响解码，与原来整取一次解码等价）；每取完一块调一次 `onProgress`（已取原始字节数，总原始字节数）；总数已知时按总数封顶，不往总数之外取，未知时取到短块/空块为止；取消在块之间检查，不再取下一块，已取的块直接丢掉。`info.uid` 本身就是 SwiftMail 的 `UID` 类型，直接当 `MessageIdentifier` 用，不用再包一层（CI 修过一次）。解码失败抛 `networkFailed("附件数据解码失败")`。
- `Core/Mail/MailStore.swift`：`fetchAttachmentData` 接 `onProgress` 透传，`totalBytes` 传 `MailAttachment.size`（BODYSTRUCTURE 报的编码后大小，与取回的原始字节数同一口径，可做进度分母）。
- `Features/Message/MessageDetailView.swift`：新增 `downloadFractions`（附件 id → 0…1）；下载中行上显示真实百分比（状态文案「正在下载… 42%」+ 确定进度条 + 百分比数字），总数未知时退回转圈；取消/下载结束时清掉进度；`downloadStatusText(for:)` 抽成函数（ForEach 的 ViewBuilder 里写 if 赋值编译器推断失败，CI 修过一次）。

怎么验证的：编译已通过：PR #42 的 GitHub Actions 运行 https://github.com/z1859741z-stack/mail-ios/actions/runs/47764561634（结论 success）。本机 Linux 无 Xcode，无法本地编译。
已实测：无（本机无 Xcode/模拟器）。
未验证：真机效果——大附件下载时行上百分比是否随下载走；点取消是否立刻停、行回 idle；下完能否正常打开 Quick Look；须 Hark 或伊森真机核实。另需真机确认：分块取在 QQ / Gmail / 网易 / Outlook 上是否都正常（各家对 `BODY.PEEK[section]<offset.count>` 的支持程度未逐一验证）。
实现说明：块大小定 256KB（任务给的 256KB / 1MB 二选一，取小的：进度更平滑、取消响应更快；每块一次 IMAP FETCH，10 MB 附件约 40 次，都在同一连接上顺序发，不另开连接）。进度分母用 BODYSTRUCTURE 报的编码后大小；个别服务器报数与实际取回字节数有出入时百分比会略有偏差（已按 1.0 封顶）。解码失败时界面显示通用文案「网络连接失败，请检查网络后重试」（`networkFailed` 的中文文案是共用的，没单独为解码失败加一种），如需区分请 Hark 定。
回归清单 R1–R12 对照：只改附件下载路径与详情页附件行，不碰图标、开屏、底栏、演示模式、问候、海鸥、账号胶囊、分类、搜索、后台刷新、网易分流、重启后取信（uid 入口仍走 `resolveInfo`，R12 不受影响）。
