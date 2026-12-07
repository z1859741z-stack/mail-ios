import SwiftUI
import UIKit
import UserNotifications

/// 设置页：已添加的账号列表，可删；加账号进添加页。
/// 没加账号时收件箱显示示例邮件，加了就走真实收信。
struct AccountsView: View {
    let store: MailStore

    @AppStorage("displayName") private var displayName = "伊森"
    @AppStorage("loadRemoteAvatars") private var loadRemoteAvatars = true
    /// 远程图片（TASK-008）：默认开。关掉后详情页不加载正文里的远程图片
    /// （防追踪像素），内嵌图片不受影响（数据已在本地）。
    @AppStorage("loadRemoteImages") private var loadRemoteImages = true
    /// 演示模式（TASK-017）：默认开，只显示虚构邮件。
    @AppStorage("demoMode") private var demoMode = true
    /// 外观（TASK-012）：跟随系统 / 浅色 / 深色，根视图据此定配色。
    @AppStorage("appearance") private var appearance = AppAppearance.system
    /// 减弱动画（TASK-012）：开着时入场动画直接显示终态（与系统设置是「或」）。
    @AppStorage("reduceMotion") private var reduceMotion = false
    /// 后台刷新（TASK-018）：默认开。关掉后不再后台同步，打开 App 时照常同步。
    @AppStorage("backgroundRefreshEnabled") private var backgroundRefreshEnabled = true
    @State private var showAdd = false
    @State private var showSent = false
    /// 通知授权状态（TASK-040）：设置页出现时读一次，不轮询。
    @State private var notificationSettings: UNNotificationSettings?

    var body: some View {
        NavigationStack {
            List {
                Section("名字") {
                    TextField("问候区显示的名字", text: $displayName)
                }

                Section("已添加账号") {
                    if store.accounts.isEmpty {
                        Text("还没有添加账号，收件箱显示的是演示用的虚构邮件。")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.accounts) { account in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName)
                            Text(account.emailAddress)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            // 同步开关（TASK-012）：关掉后不再拉取该账号，
                            // 已缓存的邮件仍显示。
                            Toggle("同步", isOn: Binding(
                                get: { account.syncEnabled },
                                set: { store.setSyncEnabled(account, enabled: $0) }
                            ))
                            .font(.subheadline)
                        }
                    }
                    .onDelete { indexSet in
                        for index in indexSet {
                            store.deleteAccount(store.accounts[index])
                        }
                    }
                }

                Section("外观") {
                    Picker("外观", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle("减弱动画", isOn: $reduceMotion)
                    Text("开着时开屏入场与邮件行入场动画直接显示终态，不做位移与缩放；与系统「减弱动态效果」是「或」的关系。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Button("添加账号") { showAdd = true }
                    Button("已发送") { showSent = true }
                }

                Section("演示模式") {
                    Toggle("演示模式", isOn: $demoMode)
                    Text("打开时收件箱只显示虚构的演示邮件，不读取真实邮件、不联网；关掉后才显示真实账号的邮件。切换不会删除任何真实数据。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .onChange(of: demoMode) {
                    // TASK-027：同步写一份到 App Group，小组件读它判断演示模式。
                    AppGroup.defaults?.set(demoMode, forKey: "demoMode")
                    Task { await store.fetchInbox() }
                }

                Section("显示") {
                    Toggle("加载远程头像", isOn: $loadRemoteAvatars)
                    Text("关掉后发件人头像只显示首字母圆圈，不再向 Gravatar 或发件域名请求图片。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Toggle("加载远程图片", isOn: $loadRemoteImages)
                    Text("关掉后邮件正文里的远程图片不再加载（防追踪像素），只显示占位；内嵌图片不受影响。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("后台刷新") {
                    Toggle("后台刷新", isOn: $backgroundRefreshEnabled)
                    Text("开着时系统会定期在后台同步收件箱，有新邮件时发本地通知（只显示发件人和主题，不含正文内容）。刷新时机、流量由系统决定，不自己保活；关掉后不再后台同步，打开 App 时照常同步。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    // 通知状态（TASK-040）：读系统授权，角标未开或通知未开时
                    // 给去系统设置的入口；演示模式不影响这一行。
                    if let settings = notificationSettings {
                        Text(notificationStatusText(settings))
                        if settings.authorizationStatus != .authorized || settings.badgeSetting != .enabled {
                            Text("通知或角标没开时，新邮件不会显示角标数字。请在系统设置里打开通知，并确认角标已开启。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            Button("去设置") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                        }
                    }
                }
                .onChange(of: backgroundRefreshEnabled) {
                    BackgroundRefreshManager.shared.applyEnabledSetting()
                }

                Section("说明") {
                    Text("QQ 邮箱用授权码登录，Gmail 用应用专用密码，Outlook 用 Microsoft 账号登录（OAuth2）。凭据只保存在本机钥匙串，不会上传，也不会写进邮件缓存。左滑可删除账号，删除会同时清掉该账号的钥匙串凭据和已缓存邮件。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .onAppear {
                // TASK-040：设置页出现时读一次通知授权状态，不轮询、不常驻监听。
                Task { @MainActor in
                    notificationSettings = await UNUserNotificationCenter.current().notificationSettings()
                }
            }
            .sheet(isPresented: $showAdd) {
                AddAccountView(store: store)
            }
            .sheet(isPresented: $showSent) {
                SentView(store: store)
            }
        }
    }

    /// 通知状态文案（TASK-040）：已授权且角标开着才算完全开启；
    /// 未授权 / 未决定 / 被拒都显示「未开启」。
    private func notificationStatusText(_ settings: UNNotificationSettings) -> String {
        guard settings.authorizationStatus == .authorized else { return "通知：未开启" }
        guard settings.badgeSetting == .enabled else { return "通知：角标未开启" }
        var enabled: [String] = []
        if settings.alertSetting == .enabled { enabled.append("横幅") }
        if settings.soundSetting == .enabled { enabled.append("声音") }
        if settings.badgeSetting == .enabled { enabled.append("角标") }
        return "通知：已开启（\(enabled.joined(separator: "、"))）"
    }
}
