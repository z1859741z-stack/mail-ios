import Foundation

/// App Group（TASK-027）：主 App 与小组件共用，读 SwiftData 缓存的邮件头。
/// 名字目前按 bundle id 派生，等 Hark 在 TASK-027 汇报里定。
/// 注意：真机出包前，Hark 需在 App ID 上开 App Groups 能力并配好
/// 描述文件，否则主 App 启动时建共享库会失败。
enum AppGroup {
    static let id = "group.com.z1859741z.mailapp"

    /// 共享 UserDefaults：只放小组件要读的开关（目前只有 demoMode），
    /// 凭据绝不放这里。
    static var defaults: UserDefaults? { UserDefaults(suiteName: id) }
}

/// 小组件 deep link（TASK-027）：与 Outlook OAuth 回调复用同一个 URL scheme
/// （`msauth.com.z1859741z.mailapp`，见 project.yml），host 固定 `widget`，
/// 与 MSAL 的 `/auth` 回调不冲突（ASWebAuthenticationSession 只在会话
/// 进行中拦截，平时走 App 的 onOpenURL）。
/// 复用还是另起 scheme，等 Hark 在 TASK-027 汇报里定。
enum WidgetDeepLink: Equatable {
    /// 只打开收件箱（点小组件空白处 / 未读数）。
    case inbox
    /// 打开收件箱并进一封邮件的详情（点小组件里的一行）。
    case message(UUID)

    var url: URL {
        switch self {
        case .inbox:
            URL(string: "msauth.com.z1859741z.mailapp://widget/inbox")!
        case .message(let id):
            URL(string: "msauth.com.z1859741z.mailapp://widget/message/\(id.uuidString)")!
        }
    }

    init?(url: URL) {
        guard url.scheme == "msauth.com.z1859741z.mailapp",
              url.host == "widget" else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        switch parts.first {
        case "inbox":
            self = .inbox
        case "message":
            guard parts.count == 2, let id = UUID(uuidString: parts[1]) else { return nil }
            self = .message(id)
        default:
            return nil
        }
    }
}
