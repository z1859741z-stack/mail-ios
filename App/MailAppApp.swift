import SwiftUI

@main
struct MailAppApp: App {
    private let provider = MockMailProvider()

    var body: some Scene {
        WindowGroup {
            RootView(provider: provider)
        }
    }
}

/// 底部 TabView：收件箱 / 已发送（占位）/ 设置（占位），iOS 26 原生 Tab 栏。
struct RootView: View {
    let provider: MockMailProvider

    var body: some View {
        TabView {
            Tab("收件箱", systemImage: "tray") {
                InboxView(provider: provider)
            }
            Tab("已发送", systemImage: "paperplane") {
                NavigationStack {
                    Text("已发送（占位）")
                        .foregroundStyle(.secondary)
                        .navigationTitle("已发送")
                }
            }
            Tab("设置", systemImage: "gear") {
                NavigationStack {
                    Text("设置（占位）")
                        .foregroundStyle(.secondary)
                        .navigationTitle("设置")
                }
            }
        }
    }
}
