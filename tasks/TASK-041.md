status: doing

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
