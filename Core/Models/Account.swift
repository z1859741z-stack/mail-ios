import Foundation
import SwiftUI

/// 邮箱账号（TASK-001 先用普通 struct，SwiftData 留到后面任务）。
struct Account: Identifiable {
    enum AccountType: String {
        case qq
        case gmail
        case outlook
    }

    let id: UUID
    let displayName: String
    let emailAddress: String
    let type: AccountType
    let color: Color
}
