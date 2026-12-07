status: review

# TASK-048 搜索：本地搜不到时向服务器补查（IMAP SEARCH）

背景：搜索现在只搜本地缓存（InboxView.searchResults，注释写明是任务定的「只搜本地」范围）。没同步下来的旧邮件搜不到，没打开过的邮件正文也搜不到；用户搜一个词没结果，分不清是真没有还是没同步下来。

## 要做
1. 本地无结果（或结果很少，阈值由实现定、写进汇报）时，用 SwiftMail 的 `search(criteria:sortCriteria:)`（IMAP SEARCH，已确认 1.18.0 有这 API）向服务器补查：先查主题 / 发件人（HEADER  criteria）；是否连正文 TEXT 一起搜，由实现定、写进汇报并问 Hark（正文搜索慢，有的服务器不支持）。
2. 服务器结果与本地结果按 id 去重、按日期倒序合并显示；服务器查到的邮件只显示元数据、不自动整批拉正文，点开详情再按 TASK-044 的 uid 路径取。
3. 补查失败（网络错 / 服务器不支持 SEARCH）时静默只显示本地结果，不弹错、不卡搜索框；0.2 秒防抖节流不变。
4. 演示模式不发起任何网络请求。CI 绿，不加依赖；用户可见文字一律中文。

## 验收标准
- 本地搜不到的旧邮件，服务器补查后能出现在结果里。
- 本地已有的结果不重复出现。
- 离线 / 服务器不支持 SEARCH 时搜索框照常用，只显示本地结果。
- CI 绿。
- 不确定的地方写进汇报问 Hark，不要猜。

## 汇报

给 Hark：正文 TEXT 搜索要不要加？本轮只搜主题 / 发件人（HEADER），没搜正文——正文搜索在有的服务器上很慢、有的不支持。如果定加，我已起草 TASK-056（在 SwiftMailProvider.searchServer 的 criteria 里加 .text(query)，或单独发一次 TEXT 搜索再合并去重）；如果定不加，把 TASK-056 关闭即可。

改了哪些文件：
- Core/Mail/MailProvider.swift：协议加 searchServer(query:)，默认实现返回空（Mock / 不支持 SEARCH 的实现不用改）。
- Core/Mail/SwiftMailProvider.swift：searchServer 用 extendedSearch（有 ESEARCH 用 ESEARCH，没有退到普通 SEARCH，不要求服务器支持 SORT），只搜主题 / 发件人；只取信头（.slim + List-Unsubscribe / List-Id / Precedence 三头），不取正文、不标已读；匹配 ≤ 50 封一次取信头，超过 50 封只取最新的 10 封（UID 越大越新）。
- Core/Mail/MailStore.swift：新增 serverSearchMessages（只放内存，不进缓存、不进 messages）；searchServer 多账号并行、选了账号只查该账号、同步关掉的账号不查，单个账号失败静默跳过；markRead / fetchMessageDetail / fetchBody 遇到补查结果也按 imapUID 走 TASK-044 的 uid 路径；deleteMessage 对补查结果直接返回（还没进本地列表，删了会真删服务器邮件、撤销又把它塞回收件箱，等同步进本地后再删）。
- Features/Inbox/InboxView.swift：本地结果少于 5 封（阈值实现定）才触发补查；防抖后的词一变取消旧任务、清掉旧结果；本地 + 服务器结果按 id 去重、按日期倒序合并；本地没结果且补查进行中时显示「正在服务器上查找…」；补查结果行只给点开详情，不给左滑/右滑。演示模式不发起任何网络请求；0.2 秒防抖节流不变。
- tasks/TASK-056.md：起草的下一个任务（等 Hark 定正文 TEXT 搜索）。

怎么验证的：
- 编译已通过（附运行链接），真机未验证。
- 编译运行：https://github.com/z1859741z-stack/mail-ios/actions/runs/47777357234/job/146487711027（build pass，7m21s）
- 已实测：无（本机 Linux，无 Xcode；Swift 代码本地无法编译，编译验证只以 PR 的 GitHub Actions 结果为准）。
- 未验证（须真机 / 真账号）：本地搜不到的旧邮件补查后是否出现在结果里；本地已有结果是否不重复；离线 / 服务器不支持 SEARCH 时搜索框是否照常用、只显示本地结果；补查结果点开详情、正文是否按 uid 路径正常取到。
