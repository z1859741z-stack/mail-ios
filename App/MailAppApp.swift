import SwiftData
import SwiftUI

@main
struct MailAppApp: App {
    private let container: ModelContainer
    @State private var store: MailStore

    init() {
        // 演示模式默认开（TASK-017，见 docs/design/SPEC.md「演示模式」）。
        // 后台刷新默认开（TASK-018）。
        UserDefaults.standard.register(defaults: ["demoMode": true, "backgroundRefreshEnabled": true])
        // TASK-027：小组件读同一份 demoMode（共享 UserDefaults），没值按开算。
        AppGroup.defaults?.register(defaults: ["demoMode": true])
        // TASK-027：邮件缓存进 App Group 共享库，主 App 与小组件共用。
        // 注意：原来 App 本地库里的缓存不会自动搬过来，下次同步重建；
        // 演示模式不用缓存，不受影响。
        let configuration = ModelConfiguration(groupContainer: .identifier(AppGroup.id))
        let container = try! ModelContainer(
            for: StoredAccount.self, CachedMessage.self, SentMessage.self,
            configurations: configuration)
        self.container = container
        let store = MailStore(container: container)
        _store = State(initialValue: store)
        // 后台刷新（TASK-018）：注册必须在启动完成前同步做。
        BackgroundRefreshManager.register(store: store)
    }

    var body: some Scene {
        WindowGroup {
            RootView(store: store)
                // 小组件 deep link（TASK-027）：点小组件进收件箱 / 一封邮件的详情。
                // 与 Outlook OAuth 回调复用同一 scheme（见 WidgetLink.swift），
                // MSAL 的 /auth 回调由 ASWebAuthenticationSession 接，不走这里。
                .onOpenURL { url in
                    guard let link = WidgetDeepLink(url: url) else { return }
                    switch link {
                    case .inbox:
                        store.pendingOpenInbox = true
                    case .message(let id):
                        store.pendingDeepLinkMessageId = id
                    }
                }
        }
        .modelContainer(container)
    }
}

/// 根视图：收件箱就是首页（底部是 iOS 26 原生 TabView，TASK-015；
/// 设置在顶栏头像里，已发送在设置页里）。
///
/// TASK-019：开屏覆盖层叠在收件箱之上，覆盖层退场时首页分层入场
/// （问候区 0.06 秒、邮件行按序 0.03 秒）；底部 Tab 是系统原生
/// TabView（TASK-015），不加任何入场动画（REGRESSIONS R4）。
/// 只在冷启动播一次：`coverPresented` 是本视图的 @State，进程内只建
/// 一次，从后台回来不重建、不重播；演示模式（TASK-017）下同样生效。
struct RootView: View {
    let store: MailStore

    /// 外观（TASK-012）：设置页选的跟随系统/浅色/深色。
    @AppStorage("appearance") private var appearance = AppAppearance.system

    /// true = 开屏覆盖层仍显示；退场时被 `LaunchCoverView` 翻成 false。
    @State private var coverPresented = true

    var body: some View {
        ZStack {
            InboxView(store: store, entranceAppeared: !coverPresented)
            // 覆盖层保留在层级里淡出，不要用 `if` 移除，否则退场动画会被裁掉。
            LaunchCoverView(isPresented: $coverPresented)
        }
        .preferredColorScheme(appearance.colorScheme)
    }
}
