import Foundation
import SwiftData

/// 已发送的本地记录：发完先记一条，服务器已发送箱同步以后再说。
/// 凭据绝不进这里。
@Model
final class SentMessage {
    @Attribute(.unique) var id: UUID
    var accountId: UUID
    var fromAddress: String
    /// 收件人，多个用“、”连起来存。
    var toAddresses: String
    var subject: String
    var body: String
    var date: Date
    /// 附件个数（TASK-058）：只记个数，不记附件数据、不记文件名、不进日志。
    /// 老记录没有这个字段，默认 0。
    var attachmentCount: Int = 0

    init(
        id: UUID = UUID(),
        accountId: UUID,
        fromAddress: String,
        toAddresses: [String],
        subject: String,
        body: String,
        date: Date = Date(),
        attachmentCount: Int = 0
    ) {
        self.id = id
        self.accountId = accountId
        self.fromAddress = fromAddress
        self.toAddresses = toAddresses.joined(separator: "、")
        self.subject = subject
        self.body = body
        self.date = date
        self.attachmentCount = attachmentCount
    }
}
