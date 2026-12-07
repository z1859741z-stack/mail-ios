import SwiftUI

/// 已发送：本地记的已发邮件列表，点开看全文。
/// 服务器已发送箱同步以后再说，这里只显示本机发出的。
struct SentView: View {
    let store: MailStore

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.sentMessages) { sent in
                    NavigationLink {
                        SentDetailView(sent: sent)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("收件人：\(sent.toAddresses)")
                                    .fontWeight(.regular)
                                Spacer()
                                Text(Self.timeText(for: sent.date))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text(sent.subject.isEmpty ? "（无主题）" : sent.subject)
                                .lineLimit(1)
                            Text(sent.body)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                            // 附件标记（TASK-058）：有附件才显示，只记个数。
                            if sent.attachmentCount > 0 {
                                Label("\(sent.attachmentCount) 个附件", systemImage: "paperclip")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("已发送")
            .overlay {
                if store.sentMessages.isEmpty {
                    Text("还没有发出的邮件")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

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

private struct SentDetailView: View {
    let sent: SentMessage

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("发件人：\(sent.fromAddress)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("收件人：\(sent.toAddresses)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                // 抄送 / 密送（TASK-064）：有才显示，只在自己已发送详情里。
                if !sent.ccAddresses.isEmpty {
                    Text("抄送：\(sent.ccAddresses)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if !sent.bccAddresses.isEmpty {
                    Text("密送：\(sent.bccAddresses)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text(Self.dateText(for: sent.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                // 附件标记（TASK-061）：有附件才显示，只记个数，和列表行同一套写法。
                if sent.attachmentCount > 0 {
                    Label("\(sent.attachmentCount) 个附件", systemImage: "paperclip")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Divider()
                Text(sent.body)
                    .font(.body)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(sent.subject.isEmpty ? "（无主题）" : sent.subject)
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func dateText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: date)
    }
}
