import SwiftUI

/// 写信：选发件账号，填收件人（多个用逗号隔开）、主题、正文，发送按钮
/// 真的经 SMTP 发出去。发完在本地记一条已发送，服务器已发送箱同步以后再说。
struct ComposeView: View {
    let store: MailStore

    @Environment(\.dismiss) private var dismiss
    @State private var selectedAccountId: UUID?
    @State private var toText = ""
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var showSentConfirmation = false

    private var selectedAccount: Account? {
        if let selectedAccountId {
            return store.accounts.first { $0.id == selectedAccountId }
        }
        return store.accounts.first
    }

    private var canSend: Bool {
        selectedAccount != nil
            && !toText.trimmingCharacters(in: .whitespaces).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespaces).isEmpty
            && !isSending
    }

    var body: some View {
        NavigationStack {
            Form {
                if store.accounts.isEmpty {
                    Section {
                        Text("还没有添加账号，请先去设置里添加 QQ 或 Gmail 账号。")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section("发件账号") {
                        Picker("发件账号", selection: $selectedAccountId) {
                            Text("请选择").tag(UUID?.none)
                            ForEach(store.accounts) { account in
                                Text("\(account.displayName)（\(account.emailAddress)）")
                                    .tag(UUID?.some(account.id))
                            }
                        }
                    }
                }

                Section {
                    TextField("收件人（多个用逗号隔开）", text: $toText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                    TextField("主题", text: $subject)
                }

                Section {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 200)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        if isSending {
                            ProgressView()
                        } else {
                            Text("发送")
                        }
                    }
                    .disabled(!canSend)
                }
            }
            .navigationTitle("写信")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("已发送", isPresented: $showSentConfirmation) {
                Button("好") { dismiss() }
            } message: {
                Text("邮件已发出，可在已发送里查看。")
            }
        }
    }

    private func send() async {
        guard let account = selectedAccount else { return }
        isSending = true
        errorMessage = nil
        if let error = await store.sendMail(from: account, toText: toText, subject: subject, body: bodyText) {
            errorMessage = error
            isSending = false
            return
        }
        isSending = false
        showSentConfirmation = true
    }
}
