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
    let imapUID: UInt32?

    init(
        id: UUID, accountId: UUID,
        senderName: String, senderAddress: String,
        subject: String, snippet: String, body: String,
        date: Date, isRead: Bool, isStarred: Bool,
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
        self.imapUID = imapUID
    }
}
