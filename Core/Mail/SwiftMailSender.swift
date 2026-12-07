import Foundation
import SwiftMail

/// 发信（SwiftMail 1.18.0 的 SMTPServer，TASK-003 已定）。
/// QQ / Gmail / 网易走 465 隐式 TLS + 密码登录；Outlook 走 587 STARTTLS + OAuth2 XOAUTH2，
/// token 过期自动刷新（OutlookTokenStore）。凭据每次现取现用，只进 Keychain，不写日志。
enum SwiftMailSender {
    enum SendError: Error {
        case noCredential
        case unsupportedAccountType
        case invalidRecipient(String)
        case invalidCcRecipient(String)
        case invalidBccRecipient(String)
        case senderRejected
        case loginFailed
        case tokenExpired
        case networkFailed
        case unknown
    }

    /// 各家 SMTP 入口：465 隐式 TLS，Outlook 587 STARTTLS。
    /// 网易按邮箱后缀连各自服务器（TASK-043），映射只在 NeteaseHosts 里
    /// 写一份，这里只调它。emailAddress 为空时默认 163。
    static func smtpSettings(for type: Account.AccountType, emailAddress: String? = nil) -> (host: String, port: Int)? {
        switch type {
        case .qq: return ("smtp.qq.com", 465)
        case .gmail: return ("smtp.gmail.com", 465)
        case .outlook: return ("smtp.office365.com", 587)
        case .netease: return NeteaseHosts.smtp(for: emailAddress ?? "")
        }
    }

    /// 发一封纯文本邮件，可带附件。收件人可以多个（逗号分隔后传进来）。
    /// 附件用 SwiftMail 现成的 `Email.attachments` / `Attachment` 拼 MIME，
    /// 不另加发信库、不自己造 MIME 编码。
    /// 抄送/密送（TASK-057）：直接用 SwiftMail 现成的 `Email.ccRecipients` /
    /// `Email.bccRecipients`；SMTP 发送时密送只走 RCPT、不写进信头，
    /// 密送人互相看不到（库已保证）；APPEND 到服务器已发送箱的那份是
    /// 发件人自己留存的副本，库会带 Bcc 头，那是正常行为（Apple Mail 同样）。
    /// 返回组装好的 Email：调用方复用它做服务器已发送同步（TASK-028），别另起一套。
    /// 发之前先定好 Message-ID（发件域名 + UUID），SMTP 和 APPEND 共用同一个，
    /// 这样已发送里的那封就是发出去的那封（SwiftMail 的 Email.messageID 就是为这设计的）。
    static func send(from account: Account, to recipients: [String], cc: [String] = [], bcc: [String] = [], subject: String, body: String, attachments: [Attachment] = []) async throws -> Email {
        guard let settings = smtpSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw SendError.unsupportedAccountType
        }
        // 先本地拦格式错的地址，省一次联网；服务器拒收的由 mapError 再分。
        if let bad = recipients.first(where: { !isValidEmail($0) }) {
            throw SendError.invalidRecipient(bad)
        }
        if let bad = cc.first(where: { !isValidEmail($0) }) {
            throw SendError.invalidCcRecipient(bad)
        }
        if let bad = bcc.first(where: { !isValidEmail($0) }) {
            throw SendError.invalidBccRecipient(bad)
        }
        var email = Email(
            sender: EmailAddress(name: nil, address: account.emailAddress),
            recipients: recipients.map { EmailAddress(name: nil, address: $0) },
            ccRecipients: cc.map { EmailAddress(name: nil, address: $0) },
            bccRecipients: bcc.map { EmailAddress(name: nil, address: $0) },
            subject: subject,
            textBody: body,
            attachments: attachments.isEmpty ? nil : attachments
        )
        let domain = account.emailAddress.split(separator: "@").last.map(String.init) ?? "mailapp.local"
        email.messageID = MessageID.generate(domain: domain)
        // 587 默认走 STARTTLS（SwiftMail 的 .automatic），465 走隐式 TLS。
        let server = SMTPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.disconnect() } }
            switch account.type {
            case .outlook:
                let token = try await OutlookTokenStore.shared.validAccessToken(accountId: account.id)
                try await server.authenticateXOAUTH2(email: account.emailAddress, accessToken: token)
            case .qq, .gmail, .netease:
                guard let password = try? KeychainStore.fetch(accountId: account.id, kind: .password) else {
                    throw SendError.noCredential
                }
                try await server.login(username: account.emailAddress, password: password)
            }
            _ = try await server.sendEmail(email)
            return email
        } catch {
            throw mapError(error)
        }
    }

    /// 够 v1 用：有个 @，@ 后有个点，两边都不空。不做完整 RFC 校验。
    static func isValidEmail(_ address: String) -> Bool {
        let parts = address.split(separator: "@")
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            return false
        }
        return parts[1].contains(".")
    }

    /// 按 SwiftMail 的错误分原因：RCPT 阶段被拒就是收件人问题，
    /// 登录阶段的错按文字启发式区分，见汇报。
    /// OAuth 的错先按类型分：tokenExpired / 刷新网络错（-1）单独走，
    /// 其余授权错（刷新被拒等）都算登录过期。
    private static func mapError(_ error: Error) -> SendError {
        if let sendError = error as? SendError { return sendError }
        if let oauth = error as? OutlookOAuthError {
            switch oauth {
            case .tokenExpired:
                return .tokenExpired
            case .tokenRequestFailed(let status) where status == -1:
                return .networkFailed
            case .tokenRequestFailed:
                return .tokenExpired
            default:
                return .loginFailed
            }
        }
        if let smtpSendError = error as? SMTPSendError {
            switch smtpSendError.phase {
            case .rcptTo:
                return .invalidRecipient("")
            case .mailFrom:
                return .senderRejected
            case .data, .content:
                return .networkFailed
            }
        }
        let text = error.localizedDescription.lowercased()
        if text.contains("auth") || text.contains("login") || text.contains("credential")
            || text.contains("password") || text.contains("invalid")
            || text.contains("535") || text.contains("530")
            || text.contains("用户名") || text.contains("密码") {
            return .loginFailed
        }
        if text.contains("network") || text.contains("connection") || text.contains("timeout")
            || text.contains("timed out") || text.contains("offline")
            || text.contains("connectionlost") || text.contains("connection lost") {
            return .networkFailed
        }
        return .unknown
    }
}

extension SwiftMailSender.SendError: LocalizedError {
    /// 给界面看的中文。凭据本身绝不出现在这里。
    var errorDescription: String? {
        switch self {
        case .noCredential:
            return "账号凭据缺失，请删除后重新添加账号"
        case .unsupportedAccountType:
            return "该邮箱暂不支持发信"
        case .invalidRecipient(let address):
            if address.isEmpty {
                return "收件人地址无效，请检查后重新输入"
            }
            return "收件人 \(address) 无效，请检查后重新输入"
        case .invalidCcRecipient(let address):
            return "抄送地址 \(address) 无效，请检查后重新输入"
        case .invalidBccRecipient(let address):
            return "密送地址 \(address) 无效，请检查后重新输入"
        case .senderRejected:
            return "发件人地址被服务器拒绝，请检查发件账号"
        case .loginFailed:
            return "登录失败：凭据不正确、已过期，或未开启 SMTP"
        case .tokenExpired:
            return "Microsoft 登录已过期，请删除账号后重新添加"
        case .networkFailed:
            return "网络连接失败，请检查网络后重试"
        case .unknown:
            return "发送失败，请稍后再试"
        }
    }
}
