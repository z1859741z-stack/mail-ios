import SwiftUI

/// 统一收件箱：NavigationStack + List，按日期倒序。
struct InboxView: View {
    let provider: MockMailProvider

    @State private var messages: [MailMessage] = []
    @State private var selectedAccountId: UUID?
    @State private var searchText = ""
    @State private var showCompose = false

    private var filteredMessages: [MailMessage] {
        messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter {
                searchText.isEmpty
                    || $0.subject.localizedCaseInsensitiveContains(searchText)
                    || $0.senderName.localizedCaseInsensitiveContains(searchText)
            }
            .sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            List(filteredMessages) { message in
                NavigationLink(value: message) {
                    MessageRow(message: message, account: account(for: message))
                }
            }
            .navigationTitle("收件箱")
            .searchable(text: $searchText, prompt: "搜索主题或发件人")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("全部账号") { selectedAccountId = nil }
                        ForEach(provider.accounts) { account in
                            Button(account.displayName) { selectedAccountId = account.id }
                        }
                    } label: {
                        Label(selectedAccountName, systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
            }
            .navigationDestination(for: MailMessage.self) { message in
                MessageDetailView(message: message, provider: provider)
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    showCompose = true
                } label: {
                    Label("写信", systemImage: "square.and.pencil")
                }
                .adaptiveGlassButtonStyle()
                .padding()
            }
            .sheet(isPresented: $showCompose) {
                ComposeView()
            }
            .task {
                do {
                    messages = try await provider.fetchInbox()
                } catch {
                    messages = []
                }
            }
        }
    }

    private var selectedAccountName: String {
        guard let selectedAccountId,
              let account = provider.accounts.first(where: { $0.id == selectedAccountId })
        else { return "全部账号" }
        return account.displayName
    }

    private func account(for message: MailMessage) -> Account? {
        provider.accounts.first { $0.id == message.accountId }
    }
}

private struct MessageRow: View {
    let message: MailMessage
    let account: Account?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(account?.color ?? .gray)
                .frame(width: 10, height: 10)
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(message.senderName)
                        .fontWeight(message.isRead ? .regular : .bold)
                    Spacer()
                    Text(Self.timeText(for: message.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(message.subject)
                    .fontWeight(message.isRead ? .regular : .bold)
                    .lineLimit(1)
                Text(message.snippet)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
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
