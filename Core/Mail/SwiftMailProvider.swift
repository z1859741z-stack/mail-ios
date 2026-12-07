import CryptoKit
import Foundation
import SwiftMail

/// SwiftMail 1.18.0 的 `StoreData.StoreType`（.add / .remove / .replace）没声明
/// Sendable，传进 actor `IMAPServer` 的 `store` 会被 Swift 6 拦住
/// （`sending 'operation' risks causing data races`）。
/// 它只是三个无关联值的 case，跨 actor 传值是安全的，这里补一个追溯一致性。
/// 注意：SwiftMail 钉住了提交 3b09f6e，若以后升级库版本自带了 Sendable，
/// 这里会报重复一致性，到时删掉这段即可。
/// 注意 2：追溯一致性必须写 `@unchecked`，写 `Sendable` 会被编译器拒
/// （`conformance to 'Sendable' must occur in the same source file`）。
extension StoreData.StoreType: @unchecked Sendable {}

/// 真实 IMAP 收信（SwiftMail 1.18.0，Hark 2026-12-06 定）。
/// QQ / Gmail / 网易走 993 隐式 TLS + 密码登录；Outlook 走 993 + OAuth2 XOAUTH2，
/// token 过期自动刷新（OutlookTokenStore）。网易登录后发 IMAP ID 命令
/// （网易要求，否则 SELECT 报 Unsafe Login，见 applyNetEaseIdentification）。
/// 凭据每次现取现用，只进 Keychain，不写日志、不进缓存。
actor SwiftMailProvider: MailProvider {
    enum RealMailError: Error {
        case noCredential
        case unsupportedAccountType
        case messageNotFound
        case loginFailed
        case tokenExpired
        case networkFailed(String)
        /// 归档失败：服务器上找不到归档文件夹（TASK-008：调用方只标已读）。
        case noArchiveFolder
    }

    let account: Account

    /// 附件分块下载的块大小（TASK-041）：256KB。块越小进度越平滑、
    /// 取消响应越快；每块是一次 IMAP FETCH，同一连接上顺序发，
    /// 不另开连接。
    private static let attachmentChunkBytes = 256 * 1024

    /// 抓列表时记下的信头：正文按 id / UID 取，不用再列一次。
    private var infosById: [UUID: MessageInfo] = [:]
    private var infosByUID: [UInt32: MessageInfo] = [:]

    init(account: Account) {
        self.account = account
    }

    /// 各家 IMAP 入口，都是 993 隐式 TLS。
    /// 网易按邮箱后缀连各自服务器（TASK-043）：@163.com → imap.163.com，
    /// @126.com → imap.126.com，@yeah.net → imap.yeah.net；映射只在
    /// NeteaseHosts 里写一份，这里只调它。emailAddress 为空时默认 163。
    static func serverSettings(for type: Account.AccountType, emailAddress: String? = nil) -> (host: String, port: Int)? {
        switch type {
        case .qq: return ("imap.qq.com", 993)
        case .gmail: return ("imap.gmail.com", 993)
        case .outlook: return ("outlook.office365.com", 993)
        case .netease: return NeteaseHosts.imap(for: emailAddress ?? "")
        }
    }

    /// 保存账号前只验证一次：连通 + 登录 + 能进 INBOX。不保存任何东西。
    /// 只给密码登录的 QQ / Gmail / 网易用；Outlook 走下面的 verifyOutlook。
    static func verify(emailAddress: String, type: Account.AccountType, password: String) async throws {
        guard type != .outlook, let settings = serverSettings(for: type, emailAddress: emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            if type == .netease {
                await Self.applyNetEaseIdentification(to: server)
            }
            try await server.login(username: emailAddress, password: password)
            _ = try await server.selectMailbox("INBOX")
        } catch {
            throw mapError(error)
        }
    }

    /// Outlook 保存账号前只验证一次：用刚换到的 access token 连通 + 能进 INBOX。
    /// 不保存任何东西，token 由调用方存 Keychain。
    static func verifyOutlook(emailAddress: String, accessToken: String) async throws {
        let server = IMAPServer(host: "outlook.office365.com", port: 993)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await server.authenticateXOAUTH2(email: emailAddress, accessToken: accessToken)
            _ = try await server.selectMailbox("INBOX")
        } catch {
            throw mapError(error)
        }
    }

    /// 按账号类型登录：QQ / Gmail / 网易用密码；Outlook 用 XOAUTH2，
    /// token 现取现刷，认证成功后换成动态取 token 的提供方，
    /// 这样 SwiftMail 内部重连时拿到的永远是有效 token。
    private func login(server: IMAPServer) async throws {
        if account.type == .netease {
            await Self.applyNetEaseIdentification(to: server)
        }
        switch account.type {
        case .outlook:
            let token = try await OutlookTokenStore.shared.validAccessToken(accountId: account.id)
            try await server.authenticateXOAUTH2(email: account.emailAddress, accessToken: token)
            let accountId = account.id
            let email = account.emailAddress
            await server.setXOAUTH2AccessTokenProvider(email: email) {
                try await OutlookTokenStore.shared.validAccessToken(accountId: accountId)
            }
        case .qq, .gmail, .netease:
            guard let password = try? KeychainStore.fetch(accountId: account.id, kind: .password) else {
                throw RealMailError.noCredential
            }
            try await server.login(username: account.emailAddress, password: password)
        }
    }

    /// 网易要求登录后发 IMAP `ID` 命令（RFC 2971，带 name/version/vendor），
    /// 否则 SELECT 报 Unsafe Login。SwiftMail 1.18.0 原生支持，不用 fork 库：
    /// `IMAPServer.setClientIdentification` 会把身份存在连接上，认证成功后
    /// 自动在每条连接（主连接、IDLE、内部重连）上补发 ID；服务器没通告 ID
    /// 能力时不会发，拒绝 ID（NO/BAD）也不会让认证失败。
    /// 只对网易账号设置，其他家不动。support-email 没加：项目没有客服邮箱，
    /// 见任务汇报问 Hark。
    static func applyNetEaseIdentification(to server: IMAPServer) async {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        await server.setClientIdentification(Identification(
            name: "MailApp",
            version: version,
            vendor: "MailApp"
        ))
    }

    /// 列出服务器文件夹并按角色映射（TASK-013，供归档/已发送同步等后续任务用）。
    /// SPECIAL-USE 属性优先，中文名兜底（见 MailboxFolders）。
    /// 注意：App 目前只读 INBOX，这里暂无调用方。
    func fetchFolderNames() async throws -> [MailboxRole: String] {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            // 全量列表自己映射：SwiftMail 的 listSpecialUseMailboxes 只返回
            // 带 SPECIAL-USE 属性的文件夹，中文名文件夹可能不在其中；
            // server.mailboxes 是 actor 隔离属性，外部读不到，直接用
            // listMailboxes 的返回值。
            let mailboxes = try await server.listMailboxes()
            return Self.folderNames(from: mailboxes)
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 文件夹列表 → 角色映射（QQ / 网易中文名、Gmail [Gmail]/Trash 等都认）。
    private static func folderNames(from mailboxes: [Mailbox.Info]) -> [MailboxRole: String] {
        var result: [MailboxRole: String] = [:]
        for mailbox in mailboxes {
            if let role = MailboxFolders.role(for: mailbox), result[role] == nil {
                result[role] = mailbox.name
            }
        }
        return result
    }

    /// 把一封邮件移到服务器「已删除」文件夹（TASK-014：删除的 5 秒撤销窗口过后才调）。
    /// 文件夹名按上面的角色映射取（QQ / Gmail / 网易各自的文件夹名），
    /// 映射不到时退到 SwiftMail 内置的 moveToTrash（SPECIAL-USE \Trash，兜底 "Trash"）。
    /// 服务器不支持 MOVE 时 SwiftMail 自动退到 COPY + 删原信 + EXPUNGE。
    func moveToTrash(uid: UInt32) async throws {        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            let mailboxes = try await server.listMailboxes()
            let set = UIDSet(UID(uid))
            if let trash = Self.folderNames(from: mailboxes)[.trash] {
                try await server.move(messages: set, to: trash)
            } else {
                try await server.moveToTrash(messages: set)
            }
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 把一封邮件移到服务器归档文件夹（TASK-008：点「完成」）。
    /// Gmail：\All（All Mail）就是归档，移进去即移出 INBOX；
    /// 其他家：\Archive 或中文「已归档/归档」文件夹。
    /// 找不到归档文件夹时抛 noArchiveFolder，调用方只标已读。
    /// 服务器不支持 MOVE 时 SwiftMail 自动退到 COPY + 删原信 + EXPUNGE。
    func moveToArchive(uid: UInt32) async throws {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            let mailboxes = try await server.listMailboxes()
            guard let archive = Self.folderNames(from: mailboxes)[.archive] else {
                throw RealMailError.noArchiveFolder
            }
            try await server.move(messages: UIDSet(UID(uid)), to: archive)
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 把一封已发出的邮件 APPEND 到服务器已发送文件夹（TASK-028）。
    /// 映射不到已发送文件夹时什么都不做，不报错。APPEND 失败抛错，
    /// 调用方只轻提示，不影响发信结果、不重试。已发送里的那封标已读。
    func appendToSent(email: Email) async throws {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            let mailboxes = try await server.listMailboxes()
            guard let sent = Self.folderNames(from: mailboxes)[.sent] else { return }
            try await server.append(email: email, to: sent, flags: [.seen])
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 已读 / 星标同步到服务器（TASK-022）：给一封邮件加 / 去 flag。
    /// SwiftMail 1.18.0（钉住的提交 3b09f6e）实测 API：
    /// `server.store(flags:on:operation:)`，operation 是
    /// `StoreData.StoreType`（.add / .remove / .replace），
    /// flag 是 `Flag`（.seen / .flagged 等）。先 selectMailbox("INBOX")，
    /// 与 moveToTrash 同一套路。
    func setFlags(uid: UInt32, flags: [Flag], operation: StoreData.StoreType) async throws {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            try await server.store(flags: flags, on: UIDSet(UID(uid)), operation: operation)
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 收件箱第 0 页（老接口，调下面的分页实现）。
    func fetchInbox() async throws -> [MailMessage] {
        try await fetchInboxPage(page: 0, pageSize: 30)
    }

    /// 按页取收件箱元数据（TASK-016）：每页 pageSize 封，只取信头。
    /// 用序列号范围取第 page 页（最新一页是 page 0），取数选项用
    /// `.slim`（信封 + 日期 + 标记 + 大小，不取 BODYSTRUCTURE 和
    /// 全文头——SwiftMail 文档：比 `.default` 轻约 25 倍；正文、
    /// 附件进详情才按 UID 取，不在这里下载）。
    /// 序列号在删信/移信时会变，分页只保证“当时那一页”的内容，
    /// 跨页去重由调用方按 id 做。
    func fetchInboxPage(page: Int, pageSize: Int) async throws -> [MailMessage] {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            let selection = try await server.selectMailbox("INBOX")
            guard selection.messageCount > 0 else { return [] }
            let end = selection.messageCount - page * pageSize
            guard end >= 1 else { return [] }
            let start = max(1, end - pageSize + 1)
            let range = SequenceNumber(UInt32(start))...SequenceNumber(UInt32(end))
            let infos = try await server.fetchMessageInfos(
                sequenceRange: range, options: .slim,
                // TASK-037 + TASK-039：顺带取订阅判定要的三个头
                //（BODY.PEEK[HEADER.FIELDS]，不标已读；SwiftMail 文档：
                // 每封约 200 字节），用来判订阅。只取这三个头，不取
                // List-Unsubscribe-Post / Auto-Submitted 等。
                headerFields: ["List-Unsubscribe", "List-Id", "Precedence"]
            )
            var result: [MailMessage] = []
            for info in infos {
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

    /// 服务器补查（TASK-048）：本地搜不到时向服务器 SEARCH。
    /// 只搜主题 / 发件人（HEADER criteria），不搜正文 TEXT
    ///（正文搜索慢、有的服务器不支持，等 Hark 定，见任务汇报）。
    /// extendedSearch（不传 sortCriteria）有 ESEARCH 用 ESEARCH，
    /// 没有退到普通 SEARCH，不要求服务器支持 SORT；
    /// 取到的信头再按日期排，调用方合并时还会再排一次。
    /// 匹配 ≤ 50 封时一次 FETCH 全取信头；超过 50 封只取最新的
    /// 10 封（UID 越大越新，逐封取，免得一次拉几千封信头），
    /// 剩下的用户换更精确的词再搜。只取信头（.slim + 订阅判定
    /// 三头，与 fetchInboxPage 同款），不取正文、不标已读。
    /// 任何一步失败都抛错，调用方静默只显示本地结果。
    func searchServer(query: String) async throws -> [MailMessage] {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            let criteria: [SearchCriteria] = [.or(.subject(query), .from(query))]
            let result: ExtendedSearchResult<UID> = try await server.extendedSearch(criteria: criteria)
            guard let uidSet = result.all, !uidSet.isEmpty else { return [] }
            let headerFields = ["List-Unsubscribe", "List-Id", "Precedence"]
            let infos: [MessageInfo]
            if uidSet.count <= 50 {
                infos = try await server.fetchMessageInfosBulk(
                    using: uidSet, options: .slim, headerFields: headerFields
                )
            } else {
                // 匹配太多：只取最新的 10 封（UID 越大越新），逐封取信头。
                let newest = uidSet.toArray().sorted { $0.value > $1.value }.prefix(10)
                var list: [MessageInfo] = []
                for uid in newest {
                    if let info = try await server.fetchMessageInfo(
                        for: uid, options: .slim, headerFields: headerFields
                    ) {
                        list.append(info)
                    }
                }
                infos = list
            }
            var messages: [MailMessage] = []
            for info in infos {
                let message = Self.mailMessage(from: info, accountId: account.id)
                infosById[message.id] = info
                if let uid = info.uid {
                    infosByUID[uid.value] = info
                }
                messages.append(message)
            }
            return messages.sorted { $0.date > $1.date }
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

    /// 按 UID 取正文：字典里没有时先按 UID 向服务器补取信头（TASK-044），
    /// App 重启后字典为空也能取；只在服务器上确实没有这封时才报错。
    func fetchBody(uid: UInt32) async throws -> String {
        let info = try await resolveInfo(uid: uid)
        return try await fetchBody(info: info)
    }

    /// 字典里没有时按 UID 向服务器补取一条信头（TASK-044）：
    /// App 重启后 infosByUID / infosById 都是空的，缓存里只剩 UID，
    /// 之前直接抛 messageNotFound，缓存邮件打不开。
    /// 只发一次 UID FETCH（.slim + List-Unsubscribe 头，不标已读），
    /// 不拉一遍收件箱；服务器上确实没有（已删/已移走）才抛
    /// messageNotFound。取到的信头记回两个字典，后续同 UID 不再重复取，
    /// 顺带把按 id 取的路径也修好（id 是账号 id + UID 的稳定哈希）。
    private func resolveInfo(uid: UInt32) async throws -> MessageInfo {
        if let info = infosByUID[uid] { return info }
        guard let settings = Self.serverSettings(for: account.type) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            guard let info = try await server.fetchMessageInfo(
                for: UID(uid), options: .slim,
                // TASK-044 补取信头时也带上订阅判定的三个头（TASK-039），
                // 和 fetchInboxPage 一致；否则重启后补取的邮件丢订阅标记。
                headerFields: ["List-Unsubscribe", "List-Id", "Precedence"]
            ) else {
                throw RealMailError.messageNotFound
            }
            infosByUID[uid] = info
            infosById[Self.mailMessage(from: info, accountId: account.id).id] = info
            return info
        } catch {
            throw Self.mapError(error)
        }
    }

    private func fetchBody(info: MessageInfo) async throws -> String {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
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

    /// 取详情页要的整套数据（TASK-008，TASK-033 改为按需取附件）：
    /// 先只取 BODYSTRUCTURE（不取任何 part 的数据），再只取正文 part
    /// 和内嵌图片 part 的数据；附件只留元数据（文件名、大小、类型、
    /// part 号、编码），点开才按 section 单取（fetchAttachmentData）。
    /// 内嵌图片的 data 由调用方按需用（cid 替换成 data URL）。
    func fetchMessageDetail(id: UUID) async throws -> MessageDetail {
        guard let info = infosById[id] else {
            throw RealMailError.messageNotFound
        }
        return try await fetchMessageDetail(info: info)
    }

    /// 按 UID 取详情：字典里没有时先按 UID 向服务器补取信头（TASK-044），
    /// App 重启后字典为空也能取；只在服务器上确实没有这封时才报错。
    func fetchMessageDetail(uid: UInt32) async throws -> MessageDetail {
        let info = try await resolveInfo(uid: uid)
        return try await fetchMessageDetail(info: info)
    }

    private func fetchMessageDetail(info: MessageInfo) async throws -> MessageDetail {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            // TASK-033：BODYSTRUCTURE 只给结构不给数据；正文 part 和
            // 内嵌图片 part 再单取（BODY.PEEK，不标已读），附件不动。
            // 这样大附件不会在打开详情时就整封下下来占内存。
            var parts = try await fetchStructure(server: server, info: info)
            try await fillDisplayParts(server: server, info: info, parts: &parts)
            let message = Message(header: info, parts: parts)
            // 内嵌图片：contentId 去掉尖括号，与 HTML 里 `cid:xxx` 的 xxx 对齐；
            // 没数据的 part 跳过（详情页留原引用，加载失败显示占位）。
            let inlineImages = message.cids.compactMap { part -> MessageDetail.InlineImage? in
                guard let cid = part.contentId, let data = part.decodedData() else { return nil }
                let cleanId = cid.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
                return MessageDetail.InlineImage(
                    contentId: cleanId,
                    mimeType: Self.baseMimeType(part.contentType),
                    data: data
                )
            }
            let attachments = message.attachments.map { part in
                MailAttachment(
                    filename: part.suggestedFilename,
                    size: part.size,
                    mimeType: Self.baseMimeType(part.contentType),
                    data: nil,
                    section: part.section.description,
                    encoding: part.encoding
                )
            }
            // TASK-047：退订入口用 List-Unsubscribe 原始值；info 是列表拉取
            // 或 resolveInfo 时取到的信头（.slim + headerFields），不用
            // 再为这一个头多发一次请求；值为空当没有该头。
            let rawUnsubscribe = info.additionalFields?["list-unsubscribe"]?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return MessageDetail(
                htmlBody: message.htmlBody,
                plainText: message.textBody ?? message.preview(),
                inlineImages: inlineImages,
                attachments: attachments,
                to: message.to,
                cc: message.cc,
                listUnsubscribe: (rawUnsubscribe?.isEmpty == false) ? rawUnsubscribe : nil
            )
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 按需取一个附件的数据（TASK-033）：只取这一个 MIME part
    ///（BODY.PEEK，不标已读），按 part 的编码解码后返回；
    /// 不经过整封下载。section 是 MailAttachment.section（"2"、"1.2"），
    /// encoding 是它的 Content-Transfer-Encoding。
    /// TASK-041：改成分块取（见私有方法），每取完一块调一次
    /// onProgress（已取原始字节数，总原始字节数；总数取不到时为 nil）。
    /// totalBytes 是 BODYSTRUCTURE 报的编码后大小（MailAttachment.size），
    /// 与分块取回的原始字节数同一口径，可做进度分母。
    func fetchAttachmentData(
        id: UUID, section: String, encoding: String?,
        totalBytes: Int? = nil,
        onProgress: (@Sendable @MainActor (Int, Int?) -> Void)? = nil
    ) async throws -> Data {
        guard let info = infosById[id] else {
            throw RealMailError.messageNotFound
        }
        return try await fetchAttachmentData(
            info: info, section: section, encoding: encoding,
            totalBytes: totalBytes, onProgress: onProgress)
    }

    /// 按 UID 取附件：字典里没有时先按 UID 向服务器补取信头（TASK-044），
    /// App 重启后字典为空也能取；只在服务器上确实没有这封时才报错。
    func fetchAttachmentData(
        uid: UInt32, section: String, encoding: String?,
        totalBytes: Int? = nil,
        onProgress: (@Sendable @MainActor (Int, Int?) -> Void)? = nil
    ) async throws -> Data {
        let info = try await resolveInfo(uid: uid)
        return try await fetchAttachmentData(
            info: info, section: section, encoding: encoding,
            totalBytes: totalBytes, onProgress: onProgress)
    }

    /// 取一封邮件的列表摘要（TASK-045）：只取正文前 300 字节，
    /// BODY.PEEK 不标已读，整封正文不下载。
    /// 先取 BODYSTRUCTURE 找第一个正文 part（text/plain 优先，
    /// 其次 text/html；附件不要），再按 section 分段取前 300 字节，
    /// 按 part 的编码解码；HTML 去标签、空白折叠、截到 100 字
    ///（与 MailStore.snippet(from:) 同款口径）。
    /// 任何一步失败返回 ""，调用方不显示摘要行、不占空白。
    /// 注意：解码后的字节按 UTF-8 读，非 UTF-8 编码（如 GBK）的
    /// 正文取不到摘要，返回 ""；300 字节边界切断多字节字符时，
    /// 末尾的替换符会去掉，不留乱码。
    func fetchSnippet(uid: UInt32) async -> String {
        guard let settings = Self.serverSettings(for: account.type) else { return "" }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            let parts = try await server.fetchStructure(UID(uid))
            guard let part = Self.snippetPart(from: parts) else { return "" }
            let raw = try await server.fetchPart(section: part.section, of: UID(uid), offset: 0, count: 300)
            var partWithData = part
            partWithData.data = raw
            guard let decoded = partWithData.decodedData() else { return "" }
            let text = String(decoding: decoded, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return "" }
            let plain = Self.baseMimeType(part.contentType) == "text/html" ? Self.stripHTML(text) : text
            let collapsed = plain.components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }.joined(separator: " ")
                .replacingOccurrences(of: "\u{FFFD}", with: "")
            return String(collapsed.prefix(100))
        } catch {
            return ""
        }
    }

    /// 摘要用的正文 part：text/plain 优先，其次 text/html；附件不要。
    private static func snippetPart(from parts: [MessagePart]) -> MessagePart? {
        let isText: (MessagePart, String) -> Bool = { part, prefix in
            Self.baseMimeType(part.contentType).lowercased().hasPrefix(prefix)
                && part.disposition?.lowercased() != "attachment"
        }
        return parts.first { isText($0, "text/plain") }
            ?? parts.first { isText($0, "text/html") }
    }

    /// TASK-041：分块取一个附件的原始数据（BODY.PEEK[section]<offset.count>，
    /// 不标已读），每块 256KB；取完拼起来一次解码后返回。
    /// 块边界不影响解码（解码只看拼好的完整数据，与原来整取一次解码等价）。
    /// 总数已知时按总数封顶，不往总数之外取；未知时取到短块/空块为止。
    /// 每取完一块调一次 onProgress；取消在块之间检查，不再取下一块，
    /// 已取的块直接丢掉（不写临时文件）。
    private func fetchAttachmentData(
        info: MessageInfo, section: String, encoding: String?,
        totalBytes: Int? = nil,
        onProgress: (@Sendable @MainActor (Int, Int?) -> Void)? = nil
    ) async throws -> Data {
        guard let settings = Self.serverSettings(for: account.type, emailAddress: account.emailAddress) else {
            throw RealMailError.unsupportedAccountType
        }
        let server = IMAPServer(host: settings.host, port: settings.port)
        do {
            try await server.connect()
            defer { Task { try? await server.logout() } }
            try await login(server: server)
            _ = try await server.selectMailbox("INBOX")
            // 只取这一个 part 的原始数据，再按编码解码；
            // MessagePart 只用来带 section + encoding，不取别的。
            let part = MessagePart(
                sectionString: section,
                contentType: "application/octet-stream",
                encoding: encoding
            )
            var raw = Data()
            var offset = 0
            while totalBytes == nil || offset < totalBytes! {
                try Task.checkCancellation()
                let count = totalBytes.map { min(Self.attachmentChunkBytes, $0 - offset) }
                    ?? Self.attachmentChunkBytes
                let chunk: Data
                if let uid = info.uid {
                    chunk = try await server.fetchPart(
                        section: part.section, of: uid, offset: offset, count: count)
                } else {
                    chunk = try await server.fetchPart(
                        section: part.section, of: info.sequenceNumber, offset: offset, count: count)
                }
                if chunk.isEmpty { break }
                raw.append(chunk)
                offset += chunk.count
                await onProgress?(offset, totalBytes)
                if chunk.count < count { break }
            }
            var partWithData = part
            partWithData.data = raw
            guard let decoded = partWithData.decodedData() else {
                throw RealMailError.networkFailed("附件数据解码失败")
            }
            return decoded
        } catch let error as CancellationError {
            // 用户点的取消：原样透传，调用方静默回 idle，别包成网络错。
            throw error
        } catch {
            throw Self.mapError(error)
        }
    }

    /// 只取结构（BODYSTRUCTURE）：有 UID 用 UID，否则用序列号
    ///（与 fetchMessage 同款做法）。
    private func fetchStructure(server: IMAPServer, info: MessageInfo) async throws -> [MessagePart] {
        if let uid = info.uid {
            return try await server.fetchStructure(uid)
        }
        return try await server.fetchStructure(info.sequenceNumber)
    }

    /// 只取正文 part 和内嵌图片 part 的数据（raw，仍带传输编码，
    /// 调用方的 textContent / decodedData() 再解码；附件不动）。
    /// 有 UID 用 UID，否则用序列号。单个 part 取失败不让整封详情挂掉：
    /// 没数据的 part 跳过，正文退到 preview（TASK-008 的老 fallback）。
    private func fillDisplayParts(
        server: IMAPServer, info: MessageInfo, parts: inout [MessagePart]
    ) async throws {
        if let uid = info.uid {
            try await fillDisplayParts(server: server, identifier: uid, parts: &parts)
        } else {
            try await fillDisplayParts(server: server, identifier: info.sequenceNumber, parts: &parts)
        }
    }

    private func fillDisplayParts<T: MessageIdentifier>(
        server: IMAPServer, identifier: T, parts: inout [MessagePart]
    ) async throws {
        for index in parts.indices {
            let part = parts[index]
            guard isDisplayPart(part) else { continue }
            do {
                parts[index].data = try await server.fetchPart(section: part.section, of: identifier)
            } catch let error as CancellationError {
                throw error
            } catch {
                // 单个 part 取失败不让整封详情挂掉：没数据的 part 跳过。
            }
        }
    }

    /// 正文 part（text/plain、text/html，非附件）和内嵌图片 part
    ///（有 Content-ID）：详情页打开就要显示，必须跟着正文一起取。
    /// 其余 part（附件）不动，点开才单取。判定与 Message.bodies / cids 同款。
    private func isDisplayPart(_ part: MessagePart) -> Bool {
        let type = part.contentType.lowercased()
        let isBody = (type.hasPrefix("text/plain") || type.hasPrefix("text/html"))
            && part.disposition?.lowercased() != "attachment"
        return isBody || part.contentId != nil
    }

    /// "text/html; charset=utf-8" → "text/html"。
    private static func baseMimeType(_ contentType: String) -> String {
        contentType.components(separatedBy: ";").first?
            .trimmingCharacters(in: .whitespaces) ?? "application/octet-stream"
    }

    // MARK: - 映射

    /// 信头 → MailMessage。id 由账号 id + UID 稳定哈希生成，
    /// 同一封邮件反复同步还是同一个 id，缓存不会重复入库。
    static func mailMessage(from info: MessageInfo, accountId: UUID) -> MailMessage {
        let uid = info.uid?.value ?? 0
        let (senderName, senderAddress) = splitAddress(info.from)
        // TASK-037：SwiftMail 把额外头存进 additionalFields，键是小写；
        // 有 List-Unsubscribe 头（值非空）即订阅信号。
        let listUnsubscribe = info.additionalFields?["list-unsubscribe"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // TASK-039：List-Id 头（值非空即信号）；Precedence 头是 bulk
        //（大小写不敏感，前后空白去掉）即信号。
        let listId = info.additionalFields?["list-id"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let precedence = info.additionalFields?["precedence"]?
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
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
            hasListUnsubscribe: listUnsubscribe.map { !$0.isEmpty } ?? false,
            hasListId: listId.map { !$0.isEmpty } ?? false,
            hasPrecedenceBulk: precedence == "bulk",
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
    /// OAuth 的错先按类型分：tokenExpired / 刷新网络错（-1）单独走，
    /// 其余授权错（刷新被拒等）都算登录过期。
    private static func mapError(_ error: Error) -> RealMailError {
        if let real = error as? RealMailError { return real }
        if let oauth = error as? OutlookOAuthError {
            switch oauth {
            case .tokenExpired:
                return .tokenExpired
            case .tokenRequestFailed(let status) where status == -1:
                return .networkFailed(error.localizedDescription)
            case .tokenRequestFailed:
                return .tokenExpired
            default:
                return .loginFailed
            }
        }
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
            return "该邮箱暂不支持"
        case .messageNotFound:
            return "找不到这封邮件，请重新同步收件箱"
        case .loginFailed:
            return "登录失败：凭据不正确、已过期，或未开启 IMAP"
        case .tokenExpired:
            return "Microsoft 登录已过期，请删除账号后重新添加"
        case .networkFailed:
            return "网络连接失败，请检查网络后重试"
        case .noArchiveFolder:
            return "这个邮箱没有归档文件夹，已标已读"
        }
    }
}
