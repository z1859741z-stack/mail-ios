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
    /// 抄送地址（TASK-064）：多个用“、”连起来存，和 toAddresses 同一套写法。
    /// 只在自己已发送详情里显示，不写进信头、不进日志。老记录默认空。
    var ccAddresses: String = ""
    /// 密送地址（TASK-064）：同上。只存本地、不进日志、不显示在别处；
    /// 这是对 TASK-057「密送绝不进 SentMessage」的改动，见 MailStore.sendMail 注释。
    var bccAddresses: String = ""

    init(
        id: UUID = UUID(),
        accountId: UUID,
        fromAddress: String,
        toAddresses: [String],
        subject: String,
        body: String,
        date: Date = Date(),
        attachmentCount: Int = 0,
        ccAddresses: [String] = [],
        bccAddresses: [String] = []
    ) {
        self.id = id
        self.accountId = accountId
        self.fromAddress = fromAddress
        self.toAddresses = toAddresses.joined(separator: "、")
        self.subject = subject
        self.body = body
        self.date = date
        self.attachmentCount = attachmentCount
        self.ccAddresses = ccAddresses.joined(separator: "、")
        self.bccAddresses = bccAddresses.joined(separator: "、")
    }
}
