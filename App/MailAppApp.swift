import SwiftData
import SwiftUI

@main
struct MailAppApp: App {
    private let container: ModelContainer
    @State private var store: MailStore

    init() {
        let container = try! ModelContainer(for: StoredAccount.self, CachedMessage.self)
        self.container = container
        _store = State(initialValue: MailStore(container: container))
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
        }
        .modelContainer(container)
    }
}

/// 底部 TabView：收件箱 / 已发送（占位）/ 设置，iOS 26 原生 Tab 栏。
struct RootView: View {
    let store: MailStore

    var body: some View {
        TabView {
            Tab("收件箱", systemImage: "tray") {
                InboxView(store: store)
            }
            Tab("已发送", systemImage: "paperplane") {
                NavigationStack {
                    Text("已发送（占位）")
                        .foregroundStyle(.secondary)
                        .navigationTitle("已发送")
                }
            }
            Tab("设置", systemImage: "gear") {
                AccountsView(store: store)
            }
        }
    }
}
