import Foundation
import SwiftData

/// 已添加的真实账号元数据（只存元数据，凭据只进 Keychain）。
@Model
final class StoredAccount {
    @Attribute(.unique) var id: UUID
    var displayName: String
    var emailAddress: String
    var typeRaw: String
    var createdAt: Date
    /// 同步开关（TASK-012）：默认开；关掉后不再拉取该账号，
    /// 已缓存的邮件仍显示。SwiftData 轻量迁移自动补 true。
    var syncEnabled: Bool = true

    init(id: UUID = UUID(), displayName: String, emailAddress: String, type: Account.AccountType, createdAt: Date = Date()) {
        self.id = id
        self.displayName = displayName
        self.emailAddress = emailAddress
        self.typeRaw = type.rawValue
        self.createdAt = createdAt
    }

    convenience init(account: Account) {
        self.init(id: account.id, displayName: account.displayName, emailAddress: account.emailAddress, type: account.type)
    }

    var type: Account.AccountType {
        Account.AccountType(rawValue: typeRaw) ?? .gmail
    }
}
