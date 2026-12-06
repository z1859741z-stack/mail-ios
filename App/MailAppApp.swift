import SwiftData
import SwiftUI

@main
struct MailAppApp: App {
    private let container: ModelContainer
    @State private var store: MailStore

    init() {
        let container = try! ModelContainer(for: StoredAccount.self, CachedMessage.self, SentMessage.self)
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

/// 根视图：收件箱就是首页（TASK-007 起不用系统 TabView，
/// 底部是收件箱自己的悬浮胶囊 Tab；设置在顶栏头像里，
/// 已发送在设置页里）。
struct RootView: View {
    let store: MailStore

    var body: some View {
        InboxView(store: store)
    }
}
