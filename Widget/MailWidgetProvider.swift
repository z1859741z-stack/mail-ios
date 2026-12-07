import Foundation
import SwiftData
import WidgetKit

/// 小组件的一行：只取显示要的字段，不直接暴露 CachedMessage。
struct MailWidgetRow: Identifiable {
    let id: UUID
    let senderName: String
    let subject: String
    let date: Date
    let isRead: Bool
}

enum MailWidgetState {
    /// 演示模式：只显示空状态，不显示真实邮件（TASK-027 验收）。
    case demo
    /// 没加真实账号 / 缓存空：空状态。
    case empty
    case content
}

struct MailWidgetEntry: TimelineEntry {
    let date: Date
    let unreadCount: Int
    let messages: [MailWidgetRow]
    let state: MailWidgetState
}

struct MailWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> MailWidgetEntry {
        // Widget 画廊里的占位：虚构内容（只在这里出现，不读真实数据）。
        MailWidgetEntry(
            date: .now, unreadCount: 2,
            messages: [
                MailWidgetRow(id: UUID(), senderName: "示例发件人", subject: "欢迎使用邮箱小组件", date: .now, isRead: false),
                MailWidgetRow(id: UUID(), senderName: "示例通讯", subject: "这是一封示例邮件", date: .now.addingTimeInterval(-3600), isRead: true),
            ],
            state: .content)
    }

    func getSnapshot(in context: Context, completion: @escaping (MailWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MailWidgetEntry>) -> Void) {
        // 系统按策略刷新，不自己轮询（TASK-027）；主 App 同步完会调
        // WidgetCenter.reloadAllTimelines() 立即刷新一次。
        completion(Timeline(entries: [loadEntry()], policy: .after(.now.addingTimeInterval(15 * 60))))
    }

    private func loadEntry() -> MailWidgetEntry {
        // 演示模式（默认开，没值也按开算，隐私优先）：不读真实邮件。
        let demo = AppGroup.defaults?.object(forKey: "demoMode") as? Bool ?? true
        guard !demo else {
            return MailWidgetEntry(date: .now, unreadCount: 0, messages: [], state: .demo)
        }
        do {
            let container = try ModelContainer(
                for: StoredAccount.self, CachedMessage.self, SentMessage.self,
                configurations: ModelConfiguration(groupContainer: .identifier(AppGroup.id)))
            let context = ModelContext(container)
            // 收件箱口径（与 InboxView 一致）：未完成、未稍后，按时间倒序，最多 3 封。
            var recentDescriptor = FetchDescriptor<CachedMessage>(
                predicate: #Predicate { !$0.isCompleted && $0.snoozedUntil == nil },
                sortBy: [SortDescriptor(\.date, order: .reverse)])
            recentDescriptor.fetchLimit = 3
            let recent = try context.fetch(recentDescriptor)
            let unreadDescriptor = FetchDescriptor<CachedMessage>(
                predicate: #Predicate { !$0.isRead && !$0.isCompleted && $0.snoozedUntil == nil })
            let unread = try context.fetchCount(unreadDescriptor)
            let rows = recent.map {
                MailWidgetRow(id: $0.id, senderName: $0.senderName, subject: $0.subject, date: $0.date, isRead: $0.isRead)
            }
            let state: MailWidgetState = (rows.isEmpty && unread == 0) ? .empty : .content
            return MailWidgetEntry(date: .now, unreadCount: unread, messages: rows, state: state)
        } catch {
            // 共享库打不开（主 App 正在建库等）：空状态，不崩。
            return MailWidgetEntry(date: .now, unreadCount: 0, messages: [], state: .empty)
        }
    }
}
