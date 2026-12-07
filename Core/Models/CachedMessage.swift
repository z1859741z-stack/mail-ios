import Foundation
import SwiftData

/// 邮件头/正文缓存：离线可看已收邮件。凭据绝不进这里。
/// id 与 MailMessage.id 是同一份（账号 id + IMAP UID 的稳定哈希），
/// 这样同一封邮件反复同步不会重复入库。
@Model
final class CachedMessage {
    @Attribute(.unique) var id: UUID
    var accountId: UUID
    var senderName: String
    var senderAddress: String
    var subject: String
    var snippet: String
    var body: String
    var date: Date
    var isRead: Bool
    var isStarred: Bool
    /// 稍后时间（TASK-025）：nil 表示没稍后。SwiftData 新增可选属性，
    /// 轻量迁移自动补 nil，老库不用动。
    var snoozedUntil: Date?
    /// 稍后回流时间（TASK-067）：到点回到收件箱时记下回来的时间，
    /// 收件箱行标「稍后回来」。新增可选属性，轻量迁移自动补 nil。
    var snoozedReturnedAt: Date?
    /// 已完成（TASK-008）：点过「完成」的邮件。新增 Bool 属性，
    /// 轻量迁移自动补 false，老库不用动。
    var isCompleted: Bool = false
    /// 完成时间（TASK-008，顺带覆盖 TASK-026 的 doneAt 设计）：
    /// 已处理 Tab 按它倒序排。新增可选属性，轻量迁移自动补 nil。
    var doneAt: Date?
    /// IMAP UID（Int 存库，SwiftData 不支持 UInt32 属性）。
    var imapUID: Int

    init(message: MailMessage) {
        self.id = message.id
        self.accountId = message.accountId
        self.senderName = message.senderName
        self.senderAddress = message.senderAddress
        self.subject = message.subject
        self.snippet = message.snippet
        self.body = message.body
        self.date = message.date
        self.isRead = message.isRead
        self.isStarred = message.isStarred
        self.snoozedUntil = message.snoozedUntil
        self.snoozedReturnedAt = message.snoozedReturnedAt
        self.isCompleted = message.isCompleted
        self.doneAt = message.doneAt
        self.imapUID = message.imapUID.map(Int.init) ?? 0
    }

    var asMailMessage: MailMessage {
        MailMessage(
            id: id, accountId: accountId,
            senderName: senderName, senderAddress: senderAddress,
            subject: subject, snippet: snippet, body: body,
            date: date, isRead: isRead, isStarred: isStarred,
            snoozedUntil: snoozedUntil,
            snoozedReturnedAt: snoozedReturnedAt,
            isCompleted: isCompleted,
            doneAt: doneAt,
            imapUID: imapUID > 0 ? UInt32(imapUID) : nil
        )
    }
}
