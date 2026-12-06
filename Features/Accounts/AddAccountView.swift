import SwiftUI

/// 添加账号：输邮箱 + 授权码/应用专用密码，保存前先连 IMAP 验证。
/// 凭据只写 Keychain，界面上不回显、不记日志。
struct AddAccountView: View {
    let store: MailStore

    @Environment(\.dismiss) private var dismiss
    @State private var emailAddress = ""
    @State private var password = ""
    @State private var isVerifying = false
    @State private var errorMessage: String?

    /// 按邮箱后缀认出是哪家；认不出就不让保存。
    private var detectedType: Account.AccountType? {
        let lower = emailAddress.lowercased().trimmingCharacters(in: .whitespaces)
        if lower.hasSuffix("@qq.com") || lower.hasSuffix("@vip.qq.com") || lower.hasSuffix("@foxmail.com") {
            return .qq
        }
        if lower.hasSuffix("@gmail.com") || lower.hasSuffix("@googlemail.com") {
            return .gmail
        }
        return nil
    }

    private var canSave: Bool {
        detectedType != nil && !password.isEmpty && !isVerifying
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("邮箱地址", text: $emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                    SecureField("授权码 / 应用专用密码", text: $password)
                } footer: {
                    Text("QQ 邮箱用授权码（先在 QQ 邮箱设置里开启 IMAP 并生成授权码）；Gmail 用应用专用密码（不是谷歌账号密码）。凭据只保存在本机钥匙串。")
                }

                if let detectedType {
                    Section {
                        Label("识别为\(detectedType.displayName)，将连接 \(imapHost(for: detectedType)) 验证", systemImage: "checkmark.circle")
                    }
                } else if !emailAddress.isEmpty {
                    Section {
                        Label("只支持 QQ 邮箱和 Gmail", systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await save() }
                    } label: {
                        if isVerifying {
                            ProgressView()
                        } else {
                            Text("保存并验证")
                        }
                    }
                    .disabled(!canSave)
                }
            }
            .navigationTitle("添加账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func imapHost(for type: Account.AccountType) -> String {
        switch type {
        case .qq: return "imap.qq.com:993"
        case .gmail: return "imap.gmail.com:993"
        case .outlook: return "outlook.office365.com"
        }
    }

    private func save() async {
        guard let type = detectedType else { return }
        isVerifying = true
        errorMessage = nil
        let email = emailAddress.trimmingCharacters(in: .whitespaces)
        if let error = await store.addAccount(emailAddress: email, type: type, password: password) {
            errorMessage = error
            isVerifying = false
            return
        }
        isVerifying = false
        dismiss()
    }
}
