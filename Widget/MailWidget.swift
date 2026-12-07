import SwiftUI
import WidgetKit

@main
struct MailWidgetBundle: WidgetBundle {
    var body: some Widget {
        MailWidget()
    }
}

struct MailWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MailWidget", provider: MailWidgetProvider()) { entry in
            MailWidgetView(entry: entry)
        }
        .configurationDisplayName("邮箱")
        .description("未读数和最近的邮件。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// 小组件视图：只读不写，点开进 App（TASK-027）。
/// 颜色/字号用 Theme.swift 的设计令牌（docs/design/SPEC.md），不引入新样式。
private struct MailWidgetView: View {
    let entry: MailWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch entry.state {
            case .demo:
                emptyView(title: "演示模式", subtitle: "打开 App 可看演示邮件")
            case .empty:
                emptyView(title: "没有未读邮件", subtitle: "新邮件会显示在这里")
            case .content:
                if family == .systemSmall {
                    smallView
                } else {
                    mediumView
                }
            }
        }
        .containerBackground(Color.pageBackground, for: .widget)
    }

    // MARK: - 空状态

    private func emptyView(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "envelope")
                .font(.title3)
                .foregroundStyle(Color.weakText)
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.primaryText)
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .widgetURL(WidgetDeepLink.inbox.url)
    }

    // MARK: - 小号：未读数 + 最近 1 封主题

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(entry.unreadCount)")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Color.unreadBadge)
                Text("封未读")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.secondaryText)
            }
            if let first = entry.messages.first {
                Divider()
                Link(destination: WidgetDeepLink.message(first.id).url) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(first.senderName)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.primaryText)
                            .lineLimit(1)
                        Text(first.subject.isEmpty ? "（无主题）" : first.subject)
                            .font(.system(size: 14))
                            .foregroundStyle(first.isRead ? Color.readTitle : Color.primaryText)
                            .fontWeight(first.isRead ? .regular : .semibold)
                            .lineLimit(2)
                    }
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .widgetURL(WidgetDeepLink.inbox.url)
    }

    // MARK: - 中号：未读数 + 最近 3 封（发件人 + 主题 + 时间）

    private var mediumView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(entry.unreadCount) 封未读")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.primaryText)
                Spacer()
                Text("邮箱")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
            }
            ForEach(entry.messages) { message in
                Link(destination: WidgetDeepLink.message(message.id).url) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(message.senderName)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.primaryText)
                                .lineLimit(1)
                            Text(message.subject.isEmpty ? "（无主题）" : message.subject)
                                .font(.system(size: 14))
                                .foregroundStyle(message.isRead ? Color.readTitle : Color.primaryText)
                                .fontWeight(message.isRead ? .regular : .semibold)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(Self.timeText(for: message.date))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.weakText)
                    }
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .widgetURL(WidgetDeepLink.inbox.url)
    }

    /// 时间格式与收件箱行一致（InboxView.timeText）：今天 HH:mm，其余 MM-dd。
    private static func timeText(for date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MM-dd"
            return formatter.string(from: date)
        }
    }
}
