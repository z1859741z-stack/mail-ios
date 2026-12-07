import SwiftUI

/// 添加账号：QQ / Gmail / 163 输邮箱 + 授权码/应用专用密码，保存前先连 IMAP 验证；
/// Outlook 输邮箱后点 Microsoft 登录（OAuth2），token 只写 Keychain。
/// 界面上不回显凭据、不记日志。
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
        if lower.hasSuffix("@outlook.com") || lower.hasSuffix("@hotmail.com")
            || lower.hasSuffix("@live.com") || lower.hasSuffix("@msn.com") {
            return .outlook
        }
        if lower.hasSuffix("@163.com") || lower.hasSuffix("@126.com") || lower.hasSuffix("@yeah.net") {
            return .netease
        }
        return nil
    }

    private var canSave: Bool {
        guard let detectedType, !isVerifying else { return false }
        // Outlook 不用输密码，走 Microsoft 登录；QQ / Gmail 要授权码/应用专用密码。
        return detectedType == .outlook || !password.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("邮箱地址", text: $emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                    if detectedType != .outlook {
                        SecureField("授权码 / 应用专用密码", text: $password)
                    }
                } footer: {
                    if detectedType == .outlook {
                        Text("Outlook 用 Microsoft 账号登录（OAuth2）：点下面按钮后在微软登录页授权，不用输密码。token 只保存在本机钥匙串。")
                    } else if detectedType == .netease {
                        Text("网易邮箱用授权码（不是邮箱密码）：先在\(neteaseWebmailName)网页端「设置 → POP3/SMTP/IMAP」里开启 IMAP 服务并生成授权码。凭据只保存在本机钥匙串。")
                    } else {
                        Text("QQ 邮箱用授权码（先在 QQ 邮箱设置里开启 IMAP 并生成授权码）；Gmail 用应用专用密码（不是谷歌账号密码）。凭据只保存在本机钥匙串。")
                    }
                }

                if let detectedType {
                    Section {
                        if detectedType == .outlook {
                            Label("识别为 Outlook，将打开 Microsoft 登录页验证", systemImage: "checkmark.circle")
                        } else {
                            Label("识别为\(detectedType.displayName)，将连接 \(imapHost(for: detectedType)) 验证", systemImage: "checkmark.circle")
                        }
                    }
                } else if !emailAddress.isEmpty {
                    Section {
                        Label("只支持 QQ 邮箱、Gmail、Outlook 和网易邮箱（163 / 126 / yeah.net）", systemImage: "exclamationmark.circle")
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
                        } else if detectedType == .outlook {
                            Text("使用 Microsoft 账号登录")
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

    /// 网易网页端叫法按后缀走（TASK-043）：126 账号去 126 网页端开 IMAP，
    /// 别写成 163。163 / yeah.net 同理。
    private var neteaseWebmailName: String {
        switch NeteaseHosts.domain(for: emailAddress) {
        case "126.com": return "126 邮箱"
        case "yeah.net": return "Yeah.net 邮箱"
        default: return "163 邮箱"
        }
    }

    private func imapHost(for type: Account.AccountType) -> String {
        switch type {
        case .qq: return "imap.qq.com:993"
        case .gmail: return "imap.gmail.com:993"
        case .outlook: return "outlook.office365.com"
        case .netease:
            // TASK-043：显示的也是按后缀的服务器，和实际连的一致。
            let settings = NeteaseHosts.imap(for: emailAddress)
            return "\(settings.host):\(settings.port)"
        }
    }

    private func save() async {
        guard let type = detectedType else { return }
        isVerifying = true
        errorMessage = nil
        let email = emailAddress.trimmingCharacters(in: .whitespaces)
        let error: String?
        if type == .outlook {
            error = await store.addOutlookAccount(emailAddress: email)
        } else {
            error = await store.addAccount(emailAddress: email, type: type, password: password)
        }
        if let error {
            errorMessage = error
            isVerifying = false
            return
        }
        isVerifying = false
        dismiss()
    }
}
