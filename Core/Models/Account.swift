import Foundation
import SwiftUI

/// 邮箱账号（TASK-001 先用普通 struct，SwiftData 留到后面任务）。
struct Account: Identifiable {
    enum AccountType: String {
        case qq
        case gmail
        case outlook
        case netease

        /// 列表圆点颜色：按类型固定，不存库。
        var color: Color {
            switch self {
            case .qq: return .red
            case .gmail: return .blue
            case .outlook: return .orange
            case .netease: return .green
            }
        }

        var displayName: String {
            switch self {
            case .qq: return "QQ 邮箱"
            case .gmail: return "Gmail"
            case .outlook: return "Outlook"
            case .netease: return "网易邮箱"
            }
        }
    }

    let id: UUID
    let displayName: String
    let emailAddress: String
    let type: AccountType
    let color: Color
    /// 同步开关（TASK-012）：关掉后不再拉取该账号。
    let syncEnabled: Bool

    init(
        id: UUID, displayName: String, emailAddress: String,
        type: AccountType, color: Color, syncEnabled: Bool = true
    ) {
        self.id = id
        self.displayName = displayName
        self.emailAddress = emailAddress
        self.type = type
        self.color = color
        self.syncEnabled = syncEnabled
    }
}

extension Account {
    /// 从 SwiftData 的 StoredAccount 还原。放 extension 里，
    /// 不压掉成员初始化器（Mock 还在用它）。
    init(stored: StoredAccount) {
        self.id = stored.id
        self.displayName = stored.displayName
        self.emailAddress = stored.emailAddress
        self.type = stored.type
        self.color = stored.type.color
        self.syncEnabled = stored.syncEnabled
    }
}
