import Foundation

/// 邮件协议层抽象。UI 只依赖这个协议，不依赖具体实现。
protocol MailProvider: Sendable {
    func fetchInbox() async throws -> [MailMessage]
    func fetchBody(id: UUID) async throws -> String

    /// 按页取收件箱元数据（TASK-016）：page 从 0 起，每页 pageSize 封，
    /// 只取信头（发件人、主题、摘要、日期、标记），不取正文。
    /// 默认实现只给第 0 页（老行为），第 1 页起返回空；真实实现按
    /// 序列号范围分页，Mock 按内存列表切片。
    func fetchInboxPage(page: Int, pageSize: Int) async throws -> [MailMessage]

    /// 服务器补查（TASK-048）：本地搜不到时向 IMAP 服务器 SEARCH，
    /// 只返回元数据（不取正文、不标已读）。失败抛错，调用方静默
    /// 只显示本地结果。默认实现返回空（Mock / 不支持 SEARCH 的
    /// 实现不用改）。
    func searchServer(query: String) async throws -> [MailMessage]
}

extension MailProvider {
    func fetchInboxPage(page: Int, pageSize: Int) async throws -> [MailMessage] {
        guard page == 0 else { return [] }
        return try await fetchInbox()
    }

    func searchServer(query: String) async throws -> [MailMessage] {
        return []
    }
}
