import Foundation

/// 邮件协议层抽象。UI 只依赖这个协议，不依赖具体实现。
protocol MailProvider: Sendable {
    func fetchInbox() async throws -> [MailMessage]
    func fetchBody(id: UUID) async throws -> String
}
