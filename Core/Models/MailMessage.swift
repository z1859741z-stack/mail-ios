import Foundation

/// 一封邮件（TASK-001 先用普通 struct，SwiftData 留到后面任务）。
/// imapUID：真实账号的邮件才有，Mock 没有；用来按 UID 取正文、做缓存去重。
struct MailMessage: Identifiable, Hashable {
    let id: UUID
    let accountId: UUID
    let senderName: String
    let senderAddress: String
    let subject: String
    let snippet: String
    let body: String
    let date: Date
    var isRead: Bool
    var isStarred: Bool
    /// 稍后时间（TASK-025）：nil 表示没稍后；到点后清掉，回到收件箱。
    /// 只存本地，不同步到服务器（IMAP 没有标准稍后字段）。
    var snoozedUntil: Date?
    /// 稍后回流时间（TASK-067，v2 Snooze 稿）：到点回到收件箱时记下
    /// 回来的时间，收件箱行标「稍后回来」并排到组顶；点开详情后清掉。
    /// 只存本地缓存，不同步到服务器。
    var snoozedReturnedAt: Date?
    /// 已完成（TASK-008）：点过「完成」的邮件。只存本地缓存，
    /// 服务器上对应的是「已移出 INBOX」（归档）；失败回滚时清掉。
    var isCompleted: Bool
    /// 完成时间（TASK-008，顺带覆盖 TASK-026 的 doneAt 设计）：
    /// 已处理 Tab 按它倒序排；nil 表示没完成过。
    var doneAt: Date?
    /// 是否带 List-Unsubscribe 头（TASK-037）：有该头的邮件基本是
    /// 订阅/营销类。只在内存里，列表拉取时随信封一起取
    ///（`.slim` + `headerFields: ["List-Unsubscribe"]`），
    /// 缓存（CachedMessage）不存它，下次同步重新取。
    var hasListUnsubscribe: Bool
    /// 是否带 List-Id 头（TASK-039）：同上，只在内存里，缓存不存。
    var hasListId: Bool
    /// Precedence 头是不是 bulk（TASK-039）：同上，只在内存里，缓存不存。
    var hasPrecedenceBulk: Bool
    let imapUID: UInt32?

    init(
        id: UUID, accountId: UUID,
        senderName: String, senderAddress: String,
        subject: String, snippet: String, body: String,
        date: Date, isRead: Bool, isStarred: Bool,
        snoozedUntil: Date? = nil,
        snoozedReturnedAt: Date? = nil,
        isCompleted: Bool = false,
        doneAt: Date? = nil,
        hasListUnsubscribe: Bool = false,
        hasListId: Bool = false,
        hasPrecedenceBulk: Bool = false,
        imapUID: UInt32? = nil
    ) {
        self.id = id
        self.accountId = accountId
        self.senderName = senderName
        self.senderAddress = senderAddress
        self.subject = subject
        self.snippet = snippet
        self.body = body
        self.date = date
        self.isRead = isRead
        self.isStarred = isStarred
        self.snoozedUntil = snoozedUntil
        self.snoozedReturnedAt = snoozedReturnedAt
        self.isCompleted = isCompleted
        self.doneAt = doneAt
        self.hasListUnsubscribe = hasListUnsubscribe
        self.hasListId = hasListId
        self.hasPrecedenceBulk = hasPrecedenceBulk
        self.imapUID = imapUID
    }
}
