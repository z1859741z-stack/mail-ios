status: review

# TASK-033 附件：大附件按需下载（大小限制 + 可取消）

背景：ARCHITECTURE.md「性能与同步」要求附件按需下载、可取消、限制大小；现在详情页 `fetchMessageDetail` 整封取下，附件数据全在内存里，没有大小限制、不能取消，大附件会卡界面、占内存。

## 要做
1. 附件列表只显示元数据（文件名、大小），点开才下载该附件的数据（SwiftMail 有按 part 取的接口就用，没有就先整封取但只留这一个附件的数据；由实现定，写进汇报）。
2. 下载中显示进度、可取消；超过阈值先弹确认再下（阈值由 Hark 定，写进汇报问）。
3. 附件数据不长期放内存：下载完写临时文件给 Quick Look，用完清理（现在点开写临时文件的做法保留）。
4. CI 绿，不加依赖。

## 验收标准
- 大附件点开才下载、能取消、超大有确认、内存不暴涨。
- CI 绿，不加依赖。

## 汇报

给 Hark：
- 超大附件确认阈值先按 10 MB 做，请定最终值（5 / 10 / 20 MB？）。
- 取消是 UI 层取消等待：SwiftMail 的 `fetchPart` 只在检查点响应取消，底层 FETCH 可能跑完（60 秒超时）才释放连接。是否接受，还是改成分块取（已起草 TASK-041，用 ranged `fetchPart` 分块下，既能真进度又能真取消）。
- 详情页现在只取 BODYSTRUCTURE + 正文/内嵌图片 part；单个正文 part 取失败不让整封详情挂掉（跳过该 part，正文退到 preview）。请确认这个降级可以接受。
- `MailStore.fetchBody`（取列表摘要正文那条路）还是整封下载，没动——它目前没有 UI 调用方，要不要也改请定。

改了哪些文件：
- `Core/Mail/SwiftMailProvider.swift`：`fetchMessageDetail` 改走 `fetchStructure`（BODYSTRUCTURE，只给结构不给数据）+ 只取正文 part 和内嵌图片 part 的数据（`fetchPart`，BODY.PEEK，不标已读），附件只留元数据；新增 `fetchAttachmentData`（id / uid 两路），只取一个 part 并按编码解码；`CancellationError` 原样透传（`mapError` 会把它包成网络错）。SwiftMail 1.18.0（钉住的提交 3b09f6e）有按 part 取的接口，所以没走「整封取只留一个」fallback。
- `Core/Mail/MessageDetail.swift`：`MailAttachment` 加 `section`（part 号，如 "2"、"1.2"）+ `encoding`；`data` 改为按需下载后才有；`id` 改成 section-文件名-大小。
- `Core/Mail/MailStore.swift`：新增 `fetchAttachmentData` 透传。
- `Features/Message/MessageDetailView.swift`：附件行点一下现下（已有数据直接打开）；下载中转圈 + 取消；超 10 MB 先弹确认；下载完写临时文件给 Quick Look，关掉后删文件；下载失败中文提示。
- `tasks/TASK-041.md`：新起草，`status: todo`（附件分块下载 + 真实进度）。

怎么验证的：
- 编译已通过：https://github.com/z1859741z-stack/mail-ios/actions/runs/47741793051/job/146374414111 ，真机未验证。
- 本机是 Linux，没有 Xcode，Swift 代码本地无法编译；编译验证只以 PR 的 GitHub Actions 结果为准。
- 自查 REGRESSIONS.md（R1–R10）：没动图标、启动屏、显示名、底栏、最低版本、演示模式、问候语、海鸥布局、账号胶囊、点击穿透；演示模式详情是 plainOnly、没有附件，不走新下载路。

未验证（须真机）：
- 大附件点开才下载、取消后行回 idle、超 10 MB 弹确认、Quick Look 关掉后临时文件删掉、内存不暴涨（大附件不再整封进内存）。
- 取消后底层连接释放时机（见「给 Hark」第二条）。
- 修过一次 CI 红：裸 `throw` 不能重抛，改成 `throw error`（commit 里有）。
