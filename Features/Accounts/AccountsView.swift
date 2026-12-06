import SwiftUI

/// 设置页：已添加的账号列表，可删；加账号进添加页。
/// 没加账号时收件箱显示示例邮件，加了就走真实收信。
struct AccountsView: View {
    let store: MailStore

    @State private var showAdd = false

    var body: some View {
        NavigationStack {
            List {
                Section("已添加账号") {
                    if store.accounts.isEmpty {
                        Text("还没有添加账号，收件箱显示的是示例邮件。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.accounts) { account in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName)
                            Text(account.emailAddress)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            store.deleteAccount(store.accounts[index])
                        }
                    }
                }

                Section {
                    Button("添加账号") { showAdd = true }
                }

                Section("说明") {
                    Text("QQ 邮箱用授权码登录，Gmail 用应用专用密码，Outlook 用 Microsoft 账号登录（OAuth2）。凭据只保存在本机钥匙串，不会上传，也不会写进邮件缓存。左滑可删除账号，删除会同时清掉该账号的钥匙串凭据和已缓存邮件。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $showAdd) {
                AddAccountView(store: store)
            }
        }
    }
}
