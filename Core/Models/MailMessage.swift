import Foundation

/// 一封邮件（TASK-001 先用普通 struct，SwiftData 留到后面任务）。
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
}
