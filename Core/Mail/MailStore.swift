import Foundation
import SwiftData
import SwiftMail
import SwiftUI
import UserNotifications
import WidgetKit

/// App 级状态：真实账号（SwiftData 存元数据）+ 各家 IMAP 拉取 +
/// SwiftData 缓存。没加真实账号时，收件箱用 MockMailProvider 顶着。
@MainActor
@Observable
final class MailStore {
    private let container: ModelContainer
    private var context: ModelContext { container.mainContext }
    private let mockProvider = MockMailProvider()
    private var realProviders: [UUID: SwiftMailProvider] = [:]

    var accounts: [Account] = []
    /// 演示模式（TASK-017）：默认开。开着时只显示虚构邮件，
    /// 不连网、不读 SwiftData 里的真实缓存。关掉才显示真实邮件。
    /// 没存过时默认 true（App 启动时也 register(defaults:) 兜底）。
    var demoMode: Bool {
        UserDefaults.standard.object(forKey: "demoMode") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "demoMode")
    }
    /// 列表和筛选用的账号：演示模式下用虚构的 3 个示例账号；
    /// 非演示模式、没加真实账号时也用它们顶着，
    /// 这样示例邮件的圆点颜色和筛选还能对上。
    var displayAccounts: [Account] {
        if demoMode { return mockProvider.accounts }
        return accounts.isEmpty ? mockProvider.accounts : accounts
    }
    var messages: [MailMessage] = []
    /// 点通知进详情（TASK-018）：通知代理把邮件 id 写这里，
    /// InboxView 看到后打开对应详情，再清掉。
    var pendingDeepLinkMessageId: UUID?
    /// 小组件点空白处进收件箱（TASK-027）：MailAppApp 的 onOpenURL 写这里，
    /// InboxView 看到后切回收件箱 Tab，再清掉。
    var pendingOpenInbox = false
    /// 已发送的本地记录，按时间倒序。
    var sentMessages: [SentMessage] = []
    /// 待删除：本地已移出、5 秒撤销窗口内还没提交到服务器的邮件（TASK-014）。
    var pendingDeletion: MailMessage?
    /// 删除提交到服务器失败时的轻提示；界面显示后自动清除。
    var deleteError: String?
    /// 归档提交到服务器失败时的轻提示（TASK-008）；界面显示后自动清除。
    var archiveError: String?
    /// 已读 / 星标同步到服务器失败时的轻提示（TASK-022）；5 秒后自动清除。
    var flagError: String?
    /// 演示模式下删掉的虚构邮件 id（本轮内存里记着，刷新不再出现）。
    private var deletedMockIds: Set<UUID> = []
    /// 已提交到服务器的删除 id：防重复提交（取消任务与立即提交两条路
    /// 可能在同一瞬间都走到 commitDeletion，只提交一次）。
    private var committedDeletions: Set<UUID> = []
    private var deletionTask: Task<Void, Never>?
    /// 最近一次同步的中文错误；nil 表示没错。
    var lastSyncError: String?
    var isLoading = false
    /// 分页（TASK-016）：每页 30 封；loadedPages 是已从服务器取过的页数。
    static let inboxPageSize = 30
    /// 上一页是不是满页（满页才可能还有下一页）。
    private(set) var hasMorePages = false
    private(set) var isLoadingMore = false
    private var loadedPages = 0
    /// 上次同步完成的时间：回前台 60 秒内不重复拉；收件箱顶栏显示
    /// （TASK-054）。只在同步成功后更新，失败不更新。
    var lastSyncAt: Date?
    /// 上次真正推给系统的角标数（TASK-032）：只在 setBadgeCount 成功后
    /// 更新；授权没开时不记，免得用户之后在设置里开了角标却不再推。
    private var lastAppliedBadgeCount: Int?
    /// 上次翻页开始的时间：1 秒内重复触发只算一次。
    private var lastLoadMoreAt: Date?
    /// 指数退避重试（TASK-016）：连续网络失败次数 + 待重试任务。
    private var syncRetryCount = 0
    private var syncRetryTask: Task<Void, Never>?

    init(container: ModelContainer) {
        self.container = container
        loadAccounts()
        loadSent()
    }

    // MARK: - 账号

    func loadAccounts() {
        let descriptor = FetchDescriptor<StoredAccount>(sortBy: [SortDescriptor(\.createdAt)])
        let stored = (try? context.fetch(descriptor)) ?? []
        accounts = stored.map { Account(stored: $0) }
        realProviders = Dictionary(
            uniqueKeysWithValues: accounts
                .filter { SwiftMailProvider.serverSettings(for: $0.type) != nil }
                .map { ($0.id, SwiftMailProvider(account: $0)) }
        )
    }

    /// 加账号：先连 IMAP 验证，通过才存账号元数据 + Keychain 凭据。
    /// 返回 nil 表示成功，否则是中文错误。
    func addAccount(emailAddress: String, type: Account.AccountType, password: String) async -> String? {
        do {
            try await SwiftMailProvider.verify(emailAddress: emailAddress, type: type, password: password)
        } catch {
            return Self.chineseError(error)
        }
        let account = Account(
            id: UUID(),
            displayName: type.displayName,
            emailAddress: emailAddress,
            type: type,
            color: type.color
        )
        context.insert(StoredAccount(account: account))
        do {
            try context.save()
        } catch {
            return "保存账号失败，请重试"
        }
        do {
            try KeychainStore.save(secret: password, accountId: account.id, kind: .password)
        } catch {
            // 凭据没存上：账号不能留，整个回滚。
            if let stored = fetchStoredAccount(id: account.id) {
                context.delete(stored)
                try? context.save()
            }
            return "凭据保存失败，请重试"
        }
        loadAccounts()
        await fetchInbox()
        return nil
    }

    /// 加 Outlook 账号：先走 Microsoft OAuth2 登录拿 token，再连 IMAP 验证，
    /// 通过才存账号元数据 + Keychain 里的 token。返回 nil 表示成功，否则是中文错误。
    /// 未配置 Client ID 时 authorize 直接报 notConfigured，不会打开登录页。
    func addOutlookAccount(emailAddress: String) async -> String? {
        let tokens: OutlookTokens
        do {
            tokens = try await OutlookOAuth.authorize()
        } catch {
            return Self.chineseError(error)
        }
        do {
            try await SwiftMailProvider.verifyOutlook(emailAddress: emailAddress, accessToken: tokens.accessToken)
        } catch {
            return Self.chineseError(error)
        }
        let account = Account(
            id: UUID(),
            displayName: Account.AccountType.outlook.displayName,
            emailAddress: emailAddress,
            type: .outlook,
            color: Account.AccountType.outlook.color
        )
        context.insert(StoredAccount(account: account))
        do {
            try context.save()
        } catch {
            return "保存账号失败，请重试"
        }
        do {
            try await OutlookTokenStore.shared.save(tokens: tokens, accountId: account.id)
        } catch {
            // token 没存上：账号不能留，整个回滚。
            if let stored = fetchStoredAccount(id: account.id) {
                context.delete(stored)
                try? context.save()
            }
            return "凭据保存失败，请重试"
        }
        loadAccounts()
        await fetchInbox()
        return nil
    }

    func deleteAccount(_ account: Account) {
        if let stored = fetchStoredAccount(id: account.id) {
            context.delete(stored)
        }
        let accountId = account.id
        if let cached = try? context.fetch(
            FetchDescriptor<CachedMessage>(predicate: #Predicate { $0.accountId == accountId })
        ) {
            for row in cached { context.delete(row) }
        }
        try? context.save()
        try? KeychainStore.deleteAll(accountId: account.id)
        // 待同步队列（TASK-024）：这个账号的操作作废（账号都没了），一起清掉。
        pendingSyncOps.removeAll { $0.accountId == account.id }
        loadAccounts()
        messages.removeAll { $0.accountId == account.id }
        refreshAppBadge()
    }

    /// 同步开关（TASK-012）：改 StoredAccount 里的 syncEnabled 并重载
    /// 账号与 provider；已缓存的邮件仍显示，只是不再拉取该账号。
    func setSyncEnabled(_ account: Account, enabled: Bool) {
        guard let stored = fetchStoredAccount(id: account.id) else { return }
        stored.syncEnabled = enabled
        try? context.save()
        loadAccounts()
    }

    /// 标已读：内存 + 缓存一起改；真实邮件后台把 \Seen 同步到服务器
    /// （TASK-022），失败回滚本地 + 轻提示。演示/示例邮件不同步
    /// （没有 imapUID 或没有真实 provider，自然跳过）。
    /// 已是已读时不重复同步：详情页每次打开都会调这里（TASK-022 第 4 条）。
    /// TASK-048：服务器补查到的邮件还没进 messages，先在补查列表里找；
    /// 找到就只改内存里的已读标记（不写缓存、不算角标），再走同一条
    /// \Seen 同步路；两个列表都没有就不管。
    func markRead(_ message: MailMessage) {
        if let index = messages.firstIndex(where: { $0.id == message.id }) {
            guard !messages[index].isRead else { return }
            messages[index].isRead = true
            if let row = fetchCachedMessage(id: message.id) {
                row.isRead = true
                try? context.save()
            }
            refreshAppBadge()
        } else if let index = serverSearchMessages.firstIndex(where: { $0.id == message.id }) {
            guard !serverSearchMessages[index].isRead else { return }
            serverSearchMessages[index].isRead = true
        } else {
            return
        }
        guard let uid = message.imapUID,
              let provider = realProviders[message.accountId],
              !demoMode else { return }
        Task {
            do {
                try await provider.setFlags(uid: uid, flags: [.seen], operation: .add)
                // 成功：队列里同类的旧操作作废（用户又点了一次，以这次为准）。
                self.removePendingOps(messageId: message.id, kind: .seen)
            } catch {
                // 失败不回滚：本地保持已读，操作记进待同步队列，
                // 下次联网成功后自动重试；成功不打扰用户（TASK-024）。
                self.enqueuePendingOp(.setSeen(
                    messageId: message.id, accountId: message.accountId, uid: uid, add: true
                ))
            }
        }
    }

    /// 标为未读（TASK-008：详情「更多」菜单）：内存 + 缓存一起改。
    /// 服务器 \Seen 同步是 TASK-022 的范围，这里只改本地。
    func markUnread(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].isRead = false
        if let row = fetchCachedMessage(id: message.id) {
            row.isRead = false
            try? context.save()
        }
        refreshAppBadge()
        // 用户最新的操作为准：队列里没补发的标已读作废（TASK-024），
        // 否则重试会把这封又标回已读。
        removePendingOps(messageId: message.id, kind: .seen)
    }

    // MARK: - 完成（TASK-008：标已读 + 从收件箱移走）

    /// 完成：本地先标已读 + 记进已处理（内存 + 缓存，杀进程还在），
    /// 再后台把服务器上的原信归档（Gmail 移出 INBOX，QQ 移到已归档）。
    /// 归档失败：本地完成回滚，只留已读 + 轻提示（任务文件原话）。
    /// 演示/示例邮件没有服务器，只做本地完成。
    func completeMessage(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        // 幂等（TASK-026）：已完成的再点「完成」（已处理 Tab / 详情页）
        // 不能重走归档——服务器上它已不在 INBOX，再移一次会失败，
        // 失败分支会把完成回滚掉，邮件就从 App 里消失了。
        guard !messages[index].isCompleted else { return }
        messages[index].isRead = true
        messages[index].isCompleted = true
        messages[index].doneAt = Date()
        if let row = fetchCachedMessage(id: message.id) {
            row.isRead = true
            row.isCompleted = true
            row.doneAt = Date()
        } else {
            var copy = message
            copy.isRead = true
            copy.isCompleted = true
            copy.doneAt = Date()
            context.insert(CachedMessage(message: copy))
        }
        try? context.save()
        // 已完成的邮件不再留在「稍后」里。
        cancelDefer(message)
        refreshAppBadge()
        guard let uid = message.imapUID, let provider = realProviders[message.accountId] else { return }
        Task {
            do {
                try await provider.moveToArchive(uid: uid)
            } catch {
                // 回滚完成，只留已读；归档失败不卡界面。
                if let idx = messages.firstIndex(where: { $0.id == message.id }) {
                    messages[idx].isCompleted = false
                    messages[idx].doneAt = nil
                }
                if let row = fetchCachedMessage(id: message.id) {
                    row.isCompleted = false
                    row.doneAt = nil
                    try? context.save()
                }
                refreshAppBadge()
                archiveError = Self.chineseError(error)
                let shown = archiveError
                Task {
                    try? await Task.sleep(for: .seconds(5))
                    if archiveError == shown { archiveError = nil }
                }
            }
        }
    }

    /// 取消完成（TASK-026）：只清本地完成标记（内存 + 缓存），
    /// 邮件回到收件箱。只对本地完成的邮件有效（没有 imapUID 的
    /// 演示/示例邮件）：真实邮件点「完成」时已在服务器上归档移出
    /// INBOX，本地只清标记会让它从 App 里消失（服务器同步不再返回
    /// 它，applyCachedCompletion 也只补 isCompleted 的行）；把它移回
    /// 收件箱要另起任务，等 Hark 定方案（见 TASK-026 汇报）。
    /// 已读状态不动：取消完成只是回收件箱，不是标未读。
    func cancelDone(_ message: MailMessage) {
        guard message.imapUID == nil else { return }
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        guard messages[index].isCompleted else { return }
        messages[index].isCompleted = false
        messages[index].doneAt = nil
        if let row = fetchCachedMessage(id: message.id) {
            row.isCompleted = false
            row.doneAt = nil
            try? context.save()
        }
        refreshAppBadge()
    }

    /// 星标切换：内存 + 缓存一起改；真实邮件后台把 \Flagged 同步到
    /// 服务器（TASK-022，开 → 加 \Flagged，关 → 去掉），失败回滚本地
    /// + 轻提示。演示/示例邮件不同步。
    func toggleStar(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].isStarred.toggle()
        let starred = messages[index].isStarred
        if let row = fetchCachedMessage(id: message.id) {
            row.isStarred = starred
            try? context.save()
        }
        guard let uid = message.imapUID,
              let provider = realProviders[message.accountId],
              !demoMode else { return }
        Task {
            do {
                try await provider.setFlags(
                    uid: uid, flags: [.flagged], operation: starred ? .add : .remove
                )
                // 成功：队列里同类的旧操作作废（用户又点了一次，以这次为准）。
                self.removePendingOps(messageId: message.id, kind: .flagged)
            } catch {
                // 失败不回滚：本地保持新状态，操作记进待同步队列，
                // 下次联网成功后自动重试；成功不打扰用户（TASK-024）。
                self.enqueuePendingOp(.setFlagged(
                    messageId: message.id, accountId: message.accountId, uid: uid, add: starred
                ))
            }
        }
    }

    /// 已读/星标同步失败的轻提示，5 秒后自动消失（与 deleteError 同一套做法）。
    private func showFlagError(_ text: String) {
        flagError = text
        let shown = flagError
        Task {
            try? await Task.sleep(for: .seconds(5))
            if flagError == shown { flagError = nil }
        }
    }

    // MARK: - 稍后（TASK-025：持久化 + 到点回收件箱）

    /// 稍后：内存 + 缓存一起记稍后时间。演示/虚构邮件没有缓存行时也建一行
    /// （只为存稍后时间，id 是 Mock 里写死的稳定 UUID），杀进程重进后
    /// fetchInbox 再贴回来。不发起任何网络请求。
    func deferMessage(_ message: MailMessage, until: Date) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].snoozedUntil = until
        // 再稍后就不是「刚回来」了，回流标记一起清掉（TASK-067）。
        messages[index].snoozedReturnedAt = nil
        if let row = fetchCachedMessage(id: message.id) {
            row.snoozedUntil = until
            row.snoozedReturnedAt = nil
        } else {
            var copy = message
            copy.snoozedUntil = until
            copy.snoozedReturnedAt = nil
            context.insert(CachedMessage(message: copy))
        }
        try? context.save()
    }

    /// 取消稍后：内存 + 缓存一起清掉稍后时间，邮件回到收件箱。
    /// 手动取消不是到点回流，回流标记也清掉（TASK-067）。
    func cancelDefer(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages[index].snoozedUntil = nil
        messages[index].snoozedReturnedAt = nil
        if let row = fetchCachedMessage(id: message.id) {
            row.snoozedUntil = nil
            row.snoozedReturnedAt = nil
            try? context.save()
        }
    }

    /// 到点的稍后回到收件箱：内存 + 缓存一起清掉已过期的稍后时间，
    /// 同时记下回来的时间（TASK-067，v2 稿：收件箱行标「稍后回来」、
    /// 排到组顶；点开详情后清掉，见 clearSnoozedReturned）。
    /// 启动、回前台、每次同步后都调一次，不连网。
    func returnDueMessages() {
        let now = Date()
        for i in messages.indices {
            if let until = messages[i].snoozedUntil, until <= now {
                messages[i].snoozedUntil = nil
                messages[i].snoozedReturnedAt = now
            }
        }
        let descriptor = FetchDescriptor<CachedMessage>(
            predicate: #Predicate { $0.snoozedUntil != nil }
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        var changed = false
        for row in rows {
            if let until = row.snoozedUntil, until <= now {
                row.snoozedUntil = nil
                row.snoozedReturnedAt = now
                changed = true
            }
        }
        if changed { try? context.save() }
        // 到点的稍后回到收件箱，未读数变了，角标跟着变（syncInbox 里
        // 的 defer 也会再算一次，数量没变就是空操作）。
        refreshAppBadge()
    }

    /// 清掉「稍后回来」标记（TASK-067）：点开详情看过就不再标，
    /// 内存 + 缓存一起清。不连网。
    func clearSnoozedReturned(_ message: MailMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        guard messages[index].snoozedReturnedAt != nil else { return }
        messages[index].snoozedReturnedAt = nil
        if let row = fetchCachedMessage(id: message.id) {
            row.snoozedReturnedAt = nil
            try? context.save()
        }
    }

    /// 把缓存里的完成状态贴回刚拉到的邮件上，并把已归档（服务器已无）的
    /// 完成邮件补回列表（TASK-008）：真实账号拉取是全新结构体，
    /// 本地才有的完成状态不会跟着回来；归档后服务器不再返回这封邮件，
    /// 不补回来已处理 Tab 同步后就空了。
    /// 演示模式的虚构邮件也一样（TASK-025 的稍后同款做法）。
    private func applyCachedCompletion(to list: inout [MailMessage]) {
        let descriptor = FetchDescriptor<CachedMessage>(
            predicate: #Predicate { $0.isCompleted == true }
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        guard !rows.isEmpty else { return }
        var map: [UUID: CachedMessage] = [:]
        for row in rows { map[row.id] = row }
        for i in list.indices {
            if let row = map[list[i].id] {
                list[i].isCompleted = true
                list[i].doneAt = row.doneAt
            }
        }
        let existing = Set(list.map(\.id))
        for row in rows where !existing.contains(row.id) {
            list.append(row.asMailMessage)
        }
    }

    /// 把缓存里的稍后时间贴回刚拉到的邮件上：真实账号拉取是全新结构体，
    /// 本地才有的稍后时间不会跟着回来；演示模式的虚构邮件也一样。
    /// TASK-067：回流标记（snoozedReturnedAt）也一起贴，不然同步后
    /// 「稍后回来」标签会丢；谓词把只有回流标记的行也捞进来。
    private func applyCachedSnooze(to list: inout [MailMessage]) {
        let descriptor = FetchDescriptor<CachedMessage>(
            predicate: #Predicate { $0.snoozedUntil != nil || $0.snoozedReturnedAt != nil }
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        guard !rows.isEmpty else { return }
        let snoozeMap = Dictionary(
            uniqueKeysWithValues: rows.compactMap { row in
                row.snoozedUntil.map { (row.id, $0) }
            }
        )
        let returnedMap = Dictionary(
            uniqueKeysWithValues: rows.compactMap { row in
                row.snoozedReturnedAt.map { (row.id, $0) }
            }
        )
        for i in list.indices {
            if let until = snoozeMap[list[i].id] { list[i].snoozedUntil = until }
            if let returnedAt = returnedMap[list[i].id] { list[i].snoozedReturnedAt = returnedAt }
        }
    }

    // MARK: - 删除（TASK-014：本地先移出 + 5 秒撤销，超时后才提交到服务器）

    /// 删除：无确认框。本地先移出（真实邮件同时删缓存行），
    /// 5 秒内可撤销；超时后真实邮件才 IMAP 移到服务器已删除文件夹，
    /// 演示/示例邮件只删本地（没有服务器）。
    /// 5 秒内又删另一封：上一封不等满 5 秒，立即提交。
    /// TASK-048：服务器补查到的邮件还没进本地列表，详情页的删除
    /// 不能走这里——否则会真的删服务器上的邮件、撤销又把它塞进
    /// 收件箱列表；等它同步进本地列表后再删。
    func deleteMessage(_ message: MailMessage) {
        guard messages.contains(where: { $0.id == message.id }) else { return }
        deletionTask?.cancel()
        deletionTask = nil
        if let pending = pendingDeletion {
            pendingDeletion = nil
            Task { await commitDeletion(pending) }
        }
        messages.removeAll { $0.id == message.id }
        if message.imapUID != nil {
            if let row = fetchCachedMessage(id: message.id) {
                context.delete(row)
                try? context.save()
            }
        } else {
            deletedMockIds.insert(message.id)
            // 虚构邮件也可能因稍后建过缓存行（TASK-025），一起清掉，
            // 免得杀进程重进后孤儿行还留着。
            if let row = fetchCachedMessage(id: message.id) {
                context.delete(row)
                try? context.save()
            }
        }
        pendingDeletion = message
        deletionTask = Task {
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            await commitDeletion(message)
        }
        refreshAppBadge()
    }

    /// 撤销删除：取消提交，把邮件放回列表（真实邮件同时恢复缓存行）。
    func undoDelete() {
        guard let message = pendingDeletion else { return }
        deletionTask?.cancel()
        deletionTask = nil
        pendingDeletion = nil
        deletedMockIds.remove(message.id)
        committedDeletions.remove(message.id)
        messages.append(message)
        messages.sort { $0.date > $1.date }
        if message.imapUID != nil {
            upsertCache(message)
            try? context.save()
        }
        refreshAppBadge()
    }

    /// 把一封已移出的邮件提交到服务器已删除文件夹；只由删除流程调。
    /// 失败回滚：本地恢复 + 轻提示（不抛错，不卡界面）。
    private func commitDeletion(_ message: MailMessage) async {
        if pendingDeletion?.id == message.id { pendingDeletion = nil }
        guard !committedDeletions.contains(message.id) else { return }
        committedDeletions.insert(message.id)
        guard let uid = message.imapUID,
              let provider = realProviders[message.accountId] else { return }
        do {
            try await provider.moveToTrash(uid: uid)
            // 删成功了：队列里这封邮件的 flag 操作作废（已进废纸篓，不用再同步）。
            removePendingOps(messageId: message.id, kind: .seen)
            removePendingOps(messageId: message.id, kind: .flagged)
        } catch {
            committedDeletions.remove(message.id)
            // 失败不回滚：本地保持已删除，操作记进待同步队列，
            // 下次联网成功后自动重试；成功不打扰用户（TASK-024）。
            enqueuePendingOp(.delete(
                messageId: message.id, accountId: message.accountId, uid: uid
            ))
        }
    }

    // MARK: - 待同步队列（TASK-024）

    /// 失败的删除提交 / flag 同步记在这里，下次联网成功后自动重试一次。
    /// 只放内存，不持久化（任务定的范围；是否持久化等 Hark 定）。
    private var pendingSyncOps: [PendingSyncOp] = []

    /// 待同步的操作：操作类型、邮件 id、UID、账号。
    private enum PendingSyncOp {
        case delete(messageId: UUID, accountId: UUID, uid: UInt32)
        case setSeen(messageId: UUID, accountId: UUID, uid: UInt32, add: Bool)
        case setFlagged(messageId: UUID, accountId: UUID, uid: UInt32, add: Bool)

        /// 同类操作：标已读 / 星标各算一类，删除单独一类。
        enum Kind: Equatable { case delete, seen, flagged }

        var messageId: UUID {
            switch self {
            case .delete(let id, _, _), .setSeen(let id, _, _, _), .setFlagged(let id, _, _, _):
                return id
            }
        }
        var accountId: UUID {
            switch self {
            case .delete(_, let accountId, _), .setSeen(_, let accountId, _, _),
                 .setFlagged(_, let accountId, _, _):
                return accountId
            }
        }
        var uid: UInt32 {
            switch self {
            case .delete(_, _, let uid), .setSeen(_, _, let uid, _),
                 .setFlagged(_, _, let uid, _):
                return uid
            }
        }
        var kind: Kind {
            switch self {
            case .delete: return .delete
            case .setSeen: return .seen
            case .setFlagged: return .flagged
            }
        }
    }

    /// 待同步队列里记着的删除 id：同步时先别把这些带回来。
    private var pendingDeleteIds: Set<UUID> {
        Set(pendingSyncOps.filter { $0.kind == .delete }.map(\.messageId))
    }

    /// 记一条待同步操作：同一封邮件的新操作顶掉旧的（用户最新的为准）；
    /// 删除顶掉该邮件的全部旧操作（删了就不用再同步它的 flag）。
    private func enqueuePendingOp(_ op: PendingSyncOp) {
        if op.kind == .delete {
            pendingSyncOps.removeAll { $0.messageId == op.messageId }
        } else {
            pendingSyncOps.removeAll { $0.messageId == op.messageId && $0.kind == op.kind }
        }
        pendingSyncOps.append(op)
    }

    /// 去掉某封邮件某类待同步操作（手动又改了一次，或服务器已同步成功）。
    private func removePendingOps(messageId: UUID, kind: PendingSyncOp.Kind) {
        pendingSyncOps.removeAll { $0.messageId == messageId && $0.kind == kind }
    }

    /// 待同步队列重试：fetchInbox 成功后调（说明联网已通），
    /// 每条最多重试一次；仍失败就从队列去掉并轻提示一次，不无限重试。
    /// 成功不打扰用户。
    private func retryPendingOps() async {
        guard !pendingSyncOps.isEmpty else { return }
        let ops = pendingSyncOps
        pendingSyncOps.removeAll()
        for op in ops {
            guard let provider = realProviders[op.accountId] else {
                continue  // 账号已删，操作作废，静默丢弃。
            }
            do {
                switch op {
                case .delete(_, _, let uid):
                    try await provider.moveToTrash(uid: uid)
                case .setSeen(_, _, let uid, let add):
                    try await provider.setFlags(uid: uid, flags: [.seen], operation: add ? .add : .remove)
                case .setFlagged(_, _, let uid, let add):
                    try await provider.setFlags(uid: uid, flags: [.flagged], operation: add ? .add : .remove)
                }
            } catch {
                rollbackPendingOp(op)
                showRetryError(for: op)
            }
        }
    }

    /// 重试失败的回滚：flag 改回操作前的值（只在用户之后没再改过时才回滚，
    /// 否则会把用户最新的操作冲掉）；删除不回滚——内容已不在本地，
    /// 下次同步会从服务器带回来（服务器为准）。
    private func rollbackPendingOp(_ op: PendingSyncOp) {
        switch op {
        case .delete:
            break
        case .setSeen(let messageId, _, _, let add):
            if let i = messages.firstIndex(where: { $0.id == messageId }),
               messages[i].isRead == add {
                messages[i].isRead = !add
            }
            if let row = fetchCachedMessage(id: messageId), row.isRead == add {
                row.isRead = !add
                try? context.save()
            }
        case .setFlagged(let messageId, _, _, let add):
            if let i = messages.firstIndex(where: { $0.id == messageId }),
               messages[i].isStarred == add {
                messages[i].isStarred = !add
            }
            if let row = fetchCachedMessage(id: messageId), row.isStarred == add {
                row.isStarred = !add
                try? context.save()
            }
        }
    }

    /// 待同步队列：把队列里的已读/星标意图贴到刚同步回来的列表上
    ///（本地为准，直到重试成功或丢弃）。
    private func applyPendingFlagOps(to list: inout [MailMessage]) {
        guard !pendingSyncOps.isEmpty else { return }
        for op in pendingSyncOps {
            guard let i = list.firstIndex(where: { $0.id == op.messageId }) else { continue }
            switch op {
            case .setSeen(_, _, _, let add):
                list[i].isRead = add
            case .setFlagged(_, _, _, let add):
                list[i].isStarred = add
            case .delete:
                break
            }
        }
    }

    /// 重试失败的轻提示：只提示一次，不重复；5 秒后自动消失。
    private func showRetryError(for op: PendingSyncOp) {
        switch op.kind {
        case .delete:
            deleteError = "删除同步失败，邮件会在下次同步后重新出现"
            let shown = deleteError
            Task {
                try? await Task.sleep(for: .seconds(5))
                if deleteError == shown { deleteError = nil }
            }
        case .seen, .flagged:
            showFlagError("同步失败，状态没有保存到服务器")
        }
    }

    // MARK: - 发信

    /// 逗号分隔的地址串拆成数组（收件人/抄送/密送共用，TASK-057）。
    private static func parseAddresses(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 发一封邮件，可带附件。返回 nil 表示成功，否则是中文错误。
    /// 成功后在本地记一条已发送（服务器已发送箱同步以后再说）。
    /// 演示模式下不发：不发起任何 SMTP 请求。
    /// 附件数据只过内存：不进 SwiftData（SentMessage 不记附件）、不进日志。
    /// 抄送/密送（TASK-064，改了 TASK-057 的口径）：抄送和密送地址记进
    /// 本地 SentMessage，只在自己已发送详情页里显示；密送不写进信头、
    /// 不进日志、不显示在列表/小组件/别处。小组件不读已发送记录。
    /// 服务器已发送箱那份 APPEND 副本自带 Cc 头（Bcc 头只在发件人
    /// 自己的已发送箱里），见 SwiftMailSender 的注释。
    func sendMail(from account: Account, toText: String, ccText: String = "", bccText: String = "", subject: String, body: String, attachments: [Attachment] = []) async -> String? {
        if demoMode {
            return "演示模式已开启，关闭演示模式后才能发送邮件"
        }
        let recipients = Self.parseAddresses(toText)
        let cc = Self.parseAddresses(ccText)
        let bcc = Self.parseAddresses(bccText)
        guard !recipients.isEmpty else {
            return "请先填写收件人"
        }
        do {
            let email = try await SwiftMailSender.send(from: account, to: recipients, cc: cc, bcc: bcc, subject: subject, body: body, attachments: attachments)
            // TASK-028：SMTP 成功后，把同一封 APPEND 到服务器已发送文件夹。
            // Gmail 跳过：SMTP 发信后服务器自动存一份到 [Gmail]/Sent Mail，再 APPEND
            // 会重复（真机核实见任务汇报）。映射不到已发送文件夹时不 APPEND，
            // 只留本地记录，不报错。APPEND 失败不影响发信结果，只轻提示一次，不重试。
            if account.type != .gmail, let provider = realProviders[account.id] {
                do {
                    try await provider.appendToSent(email: email)
                } catch {
                    showFlagError("已发送同步到服务器失败，网页端已发送里暂时看不到这封")
                }
            }
        } catch {
            return Self.chineseError(error)
        }
        context.insert(SentMessage(
            accountId: account.id,
            fromAddress: account.emailAddress,
            toAddresses: recipients,
            subject: subject,
            body: body,
            attachmentCount: attachments.count,
            ccAddresses: cc,
            bccAddresses: bcc
        ))
        try? context.save()
        loadSent()
        return nil
    }

    func loadSent() {
        let descriptor = FetchDescriptor<SentMessage>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        sentMessages = (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - 收件箱（TASK-016：缓存先行 + 分页 + 指数退避重试）

    /// 同步第 0 页：先显示缓存（冷启动秒开），再后台同步服务器。
    /// 手动触发的同步（启动、下拉刷新、回前台）都走这里：取消待重试、
    /// 重试计数归零。
    func fetchInbox() async {
        syncRetryTask?.cancel()
        syncRetryTask = nil
        syncRetryCount = 0
        await syncInbox()
        // TASK-027：同步完刷新小组件 timeline（系统按策略刷新，不轮询）。
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// 回前台刷新（TASK-016）：正在同步、或 60 秒内刚同步过就跳过，
    /// 免得启动时的 .task 同步和 scenePhase .active 各拉一次。
    func refreshIfNeeded() {
        guard !isLoading, !isLoadingMore else { return }
        if let last = lastSyncAt, Date().timeIntervalSince(last) < 60 { return }
        Task { await fetchInbox() }
    }

    /// 加载下一页（TASK-016）：滚到底时调。1 秒内重复触发只算一次，
    /// 免得列表重绘时 .task 反复跑把所有页都拉下来。
    func loadMore() async {
        guard canLoadMore else { return }
        if let last = lastLoadMoreAt, Date().timeIntervalSince(last) < 1 { return }
        lastLoadMoreAt = Date()
        isLoadingMore = true
        defer { isLoadingMore = false }
        // TASK-032：翻页也可能带回未读邮件，同步完重算角标。
        defer { refreshAppBadge() }
        let page = await fetchPageFromServer(page: loadedPages)
        let fresh = page.messages.filter {
            $0.id != pendingDeletion?.id && !pendingDeleteIds.contains($0.id)
        }
        if fresh.isEmpty {
            hasMorePages = false
            if let error = page.errors.first { lastSyncError = error }
            return
        }
        let existing = Set(messages.map(\.id))
        let new = fresh.filter { !existing.contains($0.id) }
        guard !new.isEmpty else {
            hasMorePages = false
            return
        }
        messages.append(contentsOf: new)
        messages.sort { $0.date > $1.date }
        cache(messages: new)
        // TASK-045：翻页带回的新邮件也后台补摘要。
        fillSnippets(for: new)
        applyCachedSnooze(to: &messages)
        applyCachedCompletion(to: &messages)
        loadedPages += 1
        hasMorePages = page.perAccountCounts.contains { $0 >= Self.inboxPageSize }
        if let error = page.errors.first { lastSyncError = error }
    }

    /// 还能不能往下翻：非演示、有真实账号、上一页是满页、且没在加载。
    var canLoadMore: Bool {
        !demoMode && !accounts.isEmpty && hasMorePages && !isLoadingMore && !isLoading
    }

    /// 同步第 0 页的实际工作（重试走这里，不重置重试计数）。
    private func syncInbox() async {
        isLoading = true
        defer { isLoading = false }
        // TASK-032：任何出口（演示/没账号/全挂/成功）都重算一次角标；
        // 演示模式和数量没变时 refreshAppBadge 内部直接返回。
        defer { refreshAppBadge() }
        if demoMode {
            // 演示模式：只用虚构数据，不连网、不读真实缓存。
            // 本轮删掉的虚构邮件不再出现（deletedMockIds）。
            messages = ((try? await mockProvider.fetchInbox()) ?? [])
                .filter { !deletedMockIds.contains($0.id) }
            applyCachedSnooze(to: &messages)
        applyCachedCompletion(to: &messages)
            returnDueMessages()
            lastSyncError = nil
            loadedPages = 0
            hasMorePages = false
            lastSyncAt = Date()
            return
        }
        guard !accounts.isEmpty else {
            messages = ((try? await mockProvider.fetchInbox()) ?? [])
                .filter { !deletedMockIds.contains($0.id) }
            applyCachedSnooze(to: &messages)
        applyCachedCompletion(to: &messages)
            returnDueMessages()
            lastSyncError = nil
            loadedPages = 0
            hasMorePages = false
            lastSyncAt = Date()
            return
        }
        // 1. 先显示缓存：冷启动不等网络。
        if messages.isEmpty {
            let cached = allCachedMessages()
            if !cached.isEmpty {
                messages = cached
                applyCachedSnooze(to: &messages)
        applyCachedCompletion(to: &messages)
                returnDueMessages()
            }
        }
        // 2. 后台同步第 0 页；失败的账号用缓存顶着（fetchPageFromServer 里做）。
        let page = await fetchPageFromServer(page: 0)
        if page.messages.isEmpty && !page.errors.isEmpty {
            // 全挂了且没东西可看：同步失败，不更新上次同步时间（TASK-054），
            // 界面仍显示上一次成功的时间；只在网络错时指数退避重试（最多 3 次）；
            // 登录错不重试（重试也登不上）。
            lastSyncError = page.errors.joined(separator: "；")
            if page.allFailedWithNetworkError { scheduleSyncRetry() }
            return
        }
        // 同步成功（至少有一个账号拉到了东西，或本来就没东西可拉）才更新时间。
        lastSyncAt = Date()
        syncRetryCount = 0
        // 3. 合并：服务器为准；5 秒撤销窗口内的待删邮件不 resurrect
        //（本地待提交操作优先，见 ARCHITECTURE「冲突规则」）。
        var merged = page.messages.filter { $0.id != pendingDeletion?.id }
        // 待同步队列（TASK-024）：队列里记着的删除还没补发，服务器上
        // 还在收件箱，这次同步先别把它带回来，等重试成功后再消失；
        // 重试失败丢弃后，下次同步自然带回来（服务器为准）。
        merged.removeAll { pendingDeleteIds.contains($0.id) }
        // 同步关掉的账号：不拉取，但把它的缓存并进来（TASK-012），
        // 否则下面全量替换会让它已缓存的邮件从列表里消失。
        for account in accounts where !account.syncEnabled {
            merged.append(contentsOf: cachedMessages(accountId: account.id))
        }
        merged.sort { $0.date > $1.date }
        // 待同步队列（TASK-024）：队列里记着的已读/星标还没补发，
        // 刚同步回来的状态按队列里的意图贴回去，否则这次同步会把
        // 用户刚点的状态冲回服务器的旧值。
        applyPendingFlagOps(to: &merged)
        messages = merged
        cache(messages: merged)
        // TASK-045：列表先显示，摘要后台补取、逐行填。
        fillSnippets(for: merged)
        applyCachedSnooze(to: &messages)
        applyCachedCompletion(to: &messages)
        returnDueMessages()
        lastSyncError = page.errors.isEmpty ? nil : page.errors.joined(separator: "；")
        loadedPages = 1
        hasMorePages = page.perAccountCounts.contains { $0 >= Self.inboxPageSize }
        // 待同步队列（TASK-024）：这次同步通了（不是全员网络错），
        // 说明联网已通，按顺序重试队列里的操作。
        if !page.allFailedWithNetworkError {
            await retryPendingOps()
        }
        if page.allFailedWithNetworkError { scheduleSyncRetry() }
    }

    /// 指数退避重试（TASK-016）：只对网络错、最多 3 次（2 / 4 / 8 秒）。
    /// 重试走 syncInbox（不重置计数）；用户手动刷新（fetchInbox）取消待重试。
    private func scheduleSyncRetry() {
        guard syncRetryCount < 3 else { return }
        syncRetryCount += 1
        let delaySeconds = 1 << syncRetryCount
        syncRetryTask = Task {
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await syncInbox()
        }
    }

    /// 从服务器取一页（多账号并行）。某账号失败时第 0 页用它的缓存顶着
    ///（老行为）；翻页失败不顶缓存（缓存不分页），只报错误。
    private func fetchPageFromServer(page: Int) async -> PageFetchResult {
        var all: [MailMessage] = []
        var errors: [String] = []
        var counts: [Int] = []
        var networkFailures = 0
        var attempted = 0
        await withTaskGroup(of: (UUID, Result<[MailMessage], Error>).self) { group in
            for account in accounts {
                // 同步关掉的账号不拉取（TASK-012）；已缓存的邮件仍在内存里显示。
                guard account.syncEnabled else { continue }
                guard let provider = realProviders[account.id] else { continue }
                attempted += 1
                group.addTask {
                    do {
                        return (account.id, .success(try await provider.fetchInboxPage(
                            page: page, pageSize: Self.inboxPageSize
                        )))
                    } catch {
                        return (account.id, .failure(error))
                    }
                }
            }
            for await (accountId, result) in group {
                switch result {
                case .success(let list):
                    all.append(contentsOf: list)
                    counts.append(list.count)
                case .failure(let error):
                    errors.append(Self.chineseError(error))
                    counts.append(0)
                    if let real = error as? SwiftMailProvider.RealMailError,
                       case .networkFailed = real {
                        networkFailures += 1
                    }
                    if page == 0 {
                        all.append(contentsOf: cachedMessages(accountId: accountId))
                    }
                }
            }
        }
        return PageFetchResult(
            messages: all,
            errors: errors,
            perAccountCounts: counts,
            allFailedWithNetworkError: attempted > 0
                && errors.count == attempted && networkFailures == attempted
        )
    }

    // MARK: - 正文

    /// 取详情页要的整套数据（TASK-008）：HTML、内嵌图片、附件、收件人。
    /// 演示模式：虚构正文本来就在内存里，不连网。
    /// 真实账号取失败时退到纯文本（缓存/列表里的正文），详情页照常显示。
    func fetchMessageDetail(id: UUID) async -> MessageDetail {
        // TASK-048：服务器补查到的邮件还没进 messages，也按 imapUID
        // 走 uid 路径取（TASK-044 的 resolveInfo 会向服务器补取信头）。
        guard let message = messages.first(where: { $0.id == id })
            ?? serverSearchMessages.first(where: { $0.id == id }) else {
            return .plainOnly("")
        }
        if demoMode {
            return .plainOnly(message.body)
        }
        if let provider = realProviders[message.accountId] {
            do {
                if let uid = message.imapUID {
                    return try await provider.fetchMessageDetail(uid: uid)
                }
                return try await provider.fetchMessageDetail(id: id)
            } catch {
                lastSyncError = Self.chineseError(error)
            }
        }
        if let cached = fetchCachedMessage(id: id), !cached.body.isEmpty {
            return .plainOnly(cached.body)
        }
        return .plainOnly(message.body)
    }

    /// 按需取一个附件的数据（TASK-033）：只下这一个 part，不整封取。
    /// 演示模式没有附件（plainOnly），不会走到这里；没接真实账号时抛错。
    /// TASK-041：分块取，每取完一块调一次 onProgress（已取原始字节数，
    /// 总原始字节数；总数取不到时为 nil），调用方据此显示真实百分比。
    func fetchAttachmentData(
        message: MailMessage, attachment: MailAttachment,
        onProgress: (@Sendable @MainActor (Int, Int?) -> Void)? = nil
    ) async throws -> Data {
        guard let provider = realProviders[message.accountId] else {
            throw SwiftMailProvider.RealMailError.messageNotFound
        }
        if let uid = message.imapUID {
            return try await provider.fetchAttachmentData(
                uid: uid, section: attachment.section, encoding: attachment.encoding,
                totalBytes: attachment.size, onProgress: onProgress)
        }
        return try await provider.fetchAttachmentData(
            id: message.id, section: attachment.section, encoding: attachment.encoding,
            totalBytes: attachment.size, onProgress: onProgress)
    }

    /// 先走网络取，失败再读缓存，最后才用列表里已有的正文（Mock 才有）。
    /// 演示模式：虚构正文本来就在内存里，不连网、不读缓存。
    func fetchBody(id: UUID, fallback: String) async -> String {
        // TASK-048：服务器补查到的邮件还没进 messages，也按 imapUID
        // 走 uid 路径取（TASK-044 的 resolveInfo 会向服务器补取信头）。
        guard let message = messages.first(where: { $0.id == id })
            ?? serverSearchMessages.first(where: { $0.id == id }) else {
            return fallback
        }
        if demoMode {
            return message.body.isEmpty ? fallback : message.body
        }
        if let provider = realProviders[message.accountId] {
            do {
                let text: String
                if let uid = message.imapUID {
                    text = try await provider.fetchBody(uid: uid)
                } else {
                    text = try await provider.fetchBody(id: id)
                }
                // 摘要生成放后台（TASK-016）：HTML 解析已在协议层 actor
                // 里做完，这里只剩 100 字截取，放 detached 任务里，
                // 不占主线程。
                let snippet = await Task.detached(priority: .userInitiated) {
                    Self.snippet(from: text)
                }.value
                updateBody(id: id, body: text, snippet: snippet)
                return text
            } catch {
                lastSyncError = Self.chineseError(error)
            }
        }
        if let cached = fetchCachedMessage(id: id), !cached.body.isEmpty {
            return cached.body
        }
        if !message.body.isEmpty { return message.body }
        return fallback
    }

    // MARK: - 搜索补查（TASK-048）

    /// 服务器补查到的邮件：只放内存，不进 SwiftData 缓存、不进
    /// messages（不污染收件箱列表）。详情/正文按 imapUID 走
    /// TASK-044 的 uid 路径取；搜索词一变调用方就清掉。
    var serverSearchMessages: [MailMessage] = []

    /// 服务器补查（TASK-048）：本地结果少时向服务器 SEARCH。
    /// 多账号并行；选了账号只查该账号；同步关掉的账号不查
    ///（与拉取同款口径）。演示模式 / 没真实账号时不发起任何
    /// 网络请求。单个账号失败静默跳过（只显示本地结果），不抛错。
    func searchServer(query: String, accountId: UUID?) async -> [MailMessage] {
        guard !demoMode, !accounts.isEmpty else { return [] }
        var all: [MailMessage] = []
        await withTaskGroup(of: [MailMessage].self) { group in
            for account in accounts {
                guard account.syncEnabled else { continue }
                if let selected = accountId, account.id != selected { continue }
                guard let provider = realProviders[account.id] else { continue }
                group.addTask {
                    (try? await provider.searchServer(query: query)) ?? []
                }
            }
            for await list in group {
                all.append(contentsOf: list)
            }
        }
        return all.sorted { $0.date > $1.date }
    }

    // MARK: - 缓存

    private func cache(messages list: [MailMessage]) {
        for message in list {
            upsertCache(message)
        }
        try? context.save()
    }

    private func upsertCache(_ message: MailMessage) {
        if let row = fetchCachedMessage(id: message.id) {
            row.senderName = message.senderName
            row.senderAddress = message.senderAddress
            row.subject = message.subject
            row.date = message.date
            row.isRead = message.isRead
            row.isStarred = message.isStarred
            // 稍后时间只从有值的那边贴：刚拉取的新结构体里 snoozedUntil 是 nil，
            // 直接覆盖会把已存的稍后时间冲掉；清稍后只走 cancelDefer / returnDueMessages。
            if let until = message.snoozedUntil { row.snoozedUntil = until }
            // 回流标记同理（TASK-067）：只从有值的那边贴，清标记只走
            // clearSnoozedReturned / deferMessage / cancelDefer。
            if let returnedAt = message.snoozedReturnedAt { row.snoozedReturnedAt = returnedAt }
            // 已完成同理：只从有值的那边贴，服务器同步回来的新结构体里
            // isCompleted 是 false，直接覆盖会把已存的完成冲掉；
            // 归档失败回滚只走 completeMessage 里的失败分支。
            if message.isCompleted { row.isCompleted = true }
            if let doneAt = message.doneAt { row.doneAt = doneAt }
            row.imapUID = message.imapUID.map(Int.init) ?? 0
            if !message.snippet.isEmpty { row.snippet = message.snippet }
            if !message.body.isEmpty { row.body = message.body }
        } else {
            context.insert(CachedMessage(message: message))
        }
    }

    private func updateBody(id: UUID, body: String, snippet: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index] = MailMessage(
            id: messages[index].id, accountId: messages[index].accountId,
            senderName: messages[index].senderName, senderAddress: messages[index].senderAddress,
            subject: messages[index].subject, snippet: snippet, body: body,
            date: messages[index].date, isRead: messages[index].isRead,
            isStarred: messages[index].isStarred,
            snoozedUntil: messages[index].snoozedUntil,
            snoozedReturnedAt: messages[index].snoozedReturnedAt,
            isCompleted: messages[index].isCompleted,
            doneAt: messages[index].doneAt,
            // TASK-049：hasListUnsubscribe 也要带上，不然调一次 fetchBody
            // 就丢了订阅标记，邮件会从「订阅」分组掉出来。
            hasListUnsubscribe: messages[index].hasListUnsubscribe,
            // TASK-039：新加的两个订阅标记要带上，不然调一次 fetchBody
            // 就丢了。hasListUnsubscribe 见上面 TASK-049 的传值。
            hasListId: messages[index].hasListId,
            hasPrecedenceBulk: messages[index].hasPrecedenceBulk,
            imapUID: messages[index].imapUID
        )
        if let row = fetchCachedMessage(id: id) {
            row.body = body
            row.snippet = snippet
            try? context.save()
        }
    }

    /// 只改摘要（TASK-045）：后台补取摘要后逐行刷新，内存 + 缓存都写；
    /// 其余字段原样保留，尤其 hasListUnsubscribe 要传（别学 updateBody
    /// 把它丢掉——见任务汇报）。
    private func updateSnippet(id: UUID, snippet: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        guard messages[index].snippet.isEmpty else { return }
        let old = messages[index]
        messages[index] = MailMessage(
            id: old.id, accountId: old.accountId,
            senderName: old.senderName, senderAddress: old.senderAddress,
            subject: old.subject, snippet: snippet, body: old.body,
            date: old.date, isRead: old.isRead, isStarred: old.isStarred,
            snoozedUntil: old.snoozedUntil, snoozedReturnedAt: old.snoozedReturnedAt,
            isCompleted: old.isCompleted,
            doneAt: old.doneAt, hasListUnsubscribe: old.hasListUnsubscribe,
            // TASK-039：新加的两个订阅标记要带上，不然摘要一填就丢了。
            hasListId: old.hasListId, hasPrecedenceBulk: old.hasPrecedenceBulk,
            imapUID: old.imapUID
        )
        if let row = fetchCachedMessage(id: id) {
            row.snippet = snippet
            try? context.save()
        }
    }

    /// 后台补取摘要（TASK-045）：列表先显示，摘要随后逐行填。
    /// 只补没摘要的真实邮件（有 imapUID）；演示邮件自带摘要不走这里。
    /// 取到了写内存 + 缓存，下次启动直接显示，不再补取；
    /// 取不到（""）的不写，下次同步再试。失败静默，不弹错、不卡列表。
    /// 各轮不互相取消：重复补取是幂等的（updateSnippet 只写空摘要），
    /// 快翻页时也不会把上一页没取完的摘要饿死。
    private func fillSnippets(for list: [MailMessage]) {
        let targets = list.filter { $0.snippet.isEmpty && $0.imapUID != nil }
        guard !targets.isEmpty else { return }
        Task {
            await withTaskGroup(of: Void.self) { group in
                var index = 0
                let limit = min(4, targets.count)
                while index < limit {
                    let message = targets[index]
                    index += 1
                    group.addTask { await self.fillSnippet(for: message) }
                }
                while await group.next() != nil {
                    if Task.isCancelled { break }
                    if index < targets.count {
                        let message = targets[index]
                        index += 1
                        group.addTask { await self.fillSnippet(for: message) }
                    }
                }
            }
        }
    }

    /// 补一封邮件的摘要：取到了就写，没取到（""）不写。
    private func fillSnippet(for message: MailMessage) async {
        guard let uid = message.imapUID,
              let provider = realProviders[message.accountId] else { return }
        let snippet = await provider.fetchSnippet(uid: uid)
        guard !snippet.isEmpty else { return }
        updateSnippet(id: message.id, snippet: snippet)
    }

    /// 纯文本 → 列表摘要（前 100 字）：nonisolated，后台可调（TASK-016）。
    nonisolated static func snippet(from body: String) -> String {
        String(body.replacingOccurrences(of: "\n", with: " ").prefix(100))
    }

    /// 后台刷新用（TASK-018）：已缓存的邮件 id 快照；同步后对比出新邮件。
    /// 只读 SwiftData 缓存，不连网。
    func cachedMessageIds() -> Set<UUID> {
        let descriptor = FetchDescriptor<CachedMessage>()
        let rows = (try? context.fetch(descriptor)) ?? []
        return Set(rows.map(\.id))
    }

    // MARK: - App 图标角标（TASK-032）

    /// 按 SwiftData 缓存里的未读数更新桌面角标，口径与小组件/收件箱一致：
    /// 未读、未完成、没稍后。演示模式不碰角标（不把虚构邮件数写上去）；
    /// 数量没变时不调系统 API。setBadgeCount 是 iOS 17+ API，
    /// 最低 iOS 26，可直接用；没开通知授权时会抛错，静默跳过。
    func refreshAppBadge() {
        guard !demoMode else { return }
        let count = cachedUnreadCount()
        guard count != lastAppliedBadgeCount else { return }
        Task {
            do {
                try await UNUserNotificationCenter.current().setBadgeCount(count)
                lastAppliedBadgeCount = count
            } catch {
                // 授权没开（比如用户在设置里关了角标）：不记，
                // 下次数量一变就再推，授权恢复后自动跟上。
            }
        }
    }

    /// 缓存里的未读数：未读、未完成、没稍后（与 MailWidgetProvider 同口径）。
    private func cachedUnreadCount() -> Int {
        let descriptor = FetchDescriptor<CachedMessage>(
            predicate: #Predicate { !$0.isRead && !$0.isCompleted && $0.snoozedUntil == nil })
        return (try? context.fetchCount(descriptor)) ?? 0
    }

    private func cachedMessages(accountId: UUID) -> [MailMessage] {
        let descriptor = FetchDescriptor<CachedMessage>(
            predicate: #Predicate { $0.accountId == accountId },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        return rows.map { $0.asMailMessage }
    }

    /// 全部账号的缓存（日期倒序）：冷启动先显示用（TASK-016）。
    private func allCachedMessages() -> [MailMessage] {
        let descriptor = FetchDescriptor<CachedMessage>(
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let rows = (try? context.fetch(descriptor)) ?? []
        return rows.map { $0.asMailMessage }
    }

    private func fetchCachedMessage(id: UUID) -> CachedMessage? {
        let descriptor = FetchDescriptor<CachedMessage>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func fetchStoredAccount(id: UUID) -> StoredAccount? {
        let descriptor = FetchDescriptor<StoredAccount>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    /// 给界面看的中文错误。凭据本身绝不出现在这里。
    static func chineseError(_ error: Error) -> String {
        if let real = error as? SwiftMailProvider.RealMailError {
            return real.localizedDescription
        }
        if error is SwiftMailSender.SendError {
            return error.localizedDescription
        }
        if error is OutlookOAuthError {
            return error.localizedDescription
        }
        let text = error.localizedDescription.lowercased()
        if text.contains("auth") || text.contains("login") || text.contains("credential")
            || text.contains("password") || text.contains("invalid") {
            return "登录失败：凭据不正确、已过期，或未开启 IMAP"
        }
        if text.contains("network") || text.contains("connection") || text.contains("timeout")
            || text.contains("timed out") || text.contains("offline") {
            return "网络连接失败，请检查网络后重试"
        }
        return "同步失败：\(error.localizedDescription)"
    }
}

/// 一页同步的结果（TASK-016）：各账号取到的邮件、各账号取到的
/// 封数（满页 = 可能还有下一页）、中文错误、是否全是网络错。
private struct PageFetchResult {
    var messages: [MailMessage]
    var errors: [String]
    var perAccountCounts: [Int]
    var allFailedWithNetworkError: Bool
}
