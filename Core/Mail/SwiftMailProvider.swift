import CryptoKit
import Foundation
import SwiftMail

/// 真实 IMAP 收信（SwiftMail 1.18.0，Hark 2026-12-06 定）。
/// QQ / Gmail，走 993 隐式 TLS；Outlook 要 OAuth2，v2 再接。
/// 凭据每次现取现用，只进 Keychain，不写日志、不进缓存。
actor SwiftMailProvider: MailProvider {
    enum RealMailError: Error {
        case noCredential
        case unsupportedAccountType
        case messageNotFound
        case loginFailed
        case networkFailed(String)
    }

    let account: Account

    /// 抓列表时记下的信头：正文按 id / UID 取，不用再列一次。
    private var infosById: [UUID: MessageInfo] = [:]
    private var infosByUID: [UInt32: MessageInfo] = [:]

    init(account: Account) {
        self.account = account
    }

    /// 各家 IMAP 入口。Outlook 返回 nil：密码登录已被微软关掉，v2 再说。
    static func serverSettings(for type: Account.AccountType) -> (host: String, port: Int)? {
        switch type {
        case .qq: return ("imap.qq.com", 993)
        case .gmail: return ("imap.gmail.com", 993)
        case .outlook: return nil
        }
    }

    /// 保存账号前只验证一次：连通 + 登录 + 能进 INBOX。不保存任何东西。
    static func verify(emailAddress: String, type: Account.AccountType, password: String) async throws {
        guard let settings = serverSettings(for: type) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await server.login(username: emailAddress, password: password)
            _ = try await server.selectMailbox("INBOX")
        } catch {
            throw mapError(error)
        }
    }

    func fetchInbox() async throws -> [MailMessage] {
        guard let settings = Self.serverSettings(for: account.type) else {
            throw RealMailError.unsupportedAccountType
        }
        guard let password = try? KeychainStore.fetch(accountId: account.id, kind: .password) else {
            throw RealMailError.noCredential
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await server.login(username: account.emailAddress, password: password)
            let selection = try await server.selectMailbox("INBOX")
            guard selection.messageCount > 0, let set = selection.latest(50) else {
                return []
            }
            var result: [MailMessage] = []
            for try await info in server.fetchMessageInfos(using: set) {
                let message = Self.mailMessage(from: info, accountId: account.id)
                infosById[message.id] = info
                if let uid = info.uid {
                    infosByUID[uid.value] = info
                }
                result.append(message)
            }
            return result.sorted { $0.date > $1.date }
        } catch {
            throw Self.mapError(error)
        }
    }

    func fetchBody(id: UUID) async throws -> String {
        guard let info = infosById[id] else {
            throw RealMailError.messageNotFound
        }
        return try await fetchBody(info: info)
    }

    /// 按 UID 取正文：App 重启后内存里的 id 映射没了，缓存里还留着 UID，
    /// 用这个接着取。
    func fetchBody(uid: UInt32) async throws -> String {
        guard let info = infosByUID[uid] else {
            throw RealMailError.messageNotFound
        }
        return try await fetchBody(info: info)
    }

    private func fetchBody(info: MessageInfo) async throws -> String {
        guard let settings = Self.serverSettings(for: account.type) else {
            throw RealMailError.unsupportedAccountType
        }
        guard let password = try? KeychainStore.fetch(accountId: account.id, kind: .password) else {
            throw RealMailError.noCredential
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await server.login(username: account.emailAddress, password: password)
            _ = try await server.selectMailbox("INBOX")
            let message = try await server.fetchMessage(from: info)
            if let text = message.textBody, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text
            }
            if let html = message.htmlBody, !html.isEmpty {
                let stripped = Self.stripHTML(html)
                if !stripped.isEmpty { return stripped }
            }
            return message.preview()
        } catch {
            throw Self.mapError(error)
        }
    }

    // MARK: - 映射

    /// 信头 → MailMessage。id 由账号 id + UID 稳定哈希生成，
    /// 同一封邮件反复同步还是同一个 id，缓存不会重复入库。
    static func mailMessage(from info: MessageInfo, accountId: UUID) -> MailMessage {
        let uid = info.uid?.value ?? 0
        let (senderName, senderAddress) = splitAddress(info.from)
        return MailMessage(
            id: deterministicId(accountId: accountId, uid: uid),
            accountId: accountId,
            senderName: senderName,
            senderAddress: senderAddress,
            subject: info.subject ?? "（无主题）",
            snippet: "",
            body: "",
            date: info.date ?? info.internalDate ?? Date(),
            isRead: info.flags.contains(.seen),
            isStarred: info.flags.contains(.flagged),
            imapUID: uid > 0 ? uid : nil
        )
    }

    static func deterministicId(accountId: UUID, uid: UInt32) -> UUID {
        let input = "\(accountId.uuidString):\(uid)"
        let bytes = Array(SHA256.hash(data: Data(input.utf8)).prefix(16))
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    /// "张三 <zhangsan@qq.com>" → （张三， zhangsan@qq.com）；
    /// 只有地址时名字就用地址。
    static func splitAddress(_ text: String?) -> (name: String, address: String) {
        guard let text, !text.isEmpty else {
            return ("未知发件人", "")
        }
        if let lt = text.firstIndex(of: "<"),
           let gt = text.firstIndex(of: ">"), lt < gt {
            let name = text[..<lt]
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            let address = String(text[text.index(after: lt)..<gt])
            return (name.isEmpty ? address : name, address)
        }
        return (text, text)
    }

    private static func stripHTML(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// SwiftMail 的错误不分登录失败还是网络失败，按文字启发式区分，
    /// 界面好给中文提示。启发式规则见汇报。
    private static func mapError(_ error: Error) -> RealMailError {
        if let real = error as? RealMailError { return real }
        let text = error.localizedDescription.lowercased()
        if text.contains("auth") || text.contains("login") || text.contains("credential")
            || text.contains("password") || text.contains("invalid")
            || text.contains("用户名") || text.contains("密码") {
            return .loginFailed
        }
        return .networkFailed(error.localizedDescription)
    }
}

extension SwiftMailProvider.RealMailError: LocalizedError {
    /// 给界面看的中文。凭据本身绝不出现在这里。
    var errorDescription: String? {
        switch self {
        case .noCredential:
            return "账号凭据缺失，请删除后重新添加账号"
        case .unsupportedAccountType:
            return "该邮箱暂不支持（Outlook 需 OAuth2，后续版本再接）"
        case .messageNotFound:
            return "找不到这封邮件，请重新同步收件箱"
        case .loginFailed:
            return "登录失败：授权码/应用专用密码不正确，或未开启 IMAP"
        case .networkFailed:
            return "网络连接失败，请检查网络后重试"
        }
    }
}
