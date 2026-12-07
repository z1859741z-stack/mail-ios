import SwiftUI
import UIKit
import UserNotifications

/// 设置页（v2 Settings 稿）：ScrollView + 分组圆角卡片，不用系统 Form。
/// 顶部 完成；问候名字；账号（各带同步开关、上次同步小字）+ 添加账号；
/// 外观（三段切换 + 减弱动画）；隐私与显示（远程头像 / 远程图片）；
/// 通知（后台刷新 / 通知与角标）；演示模式；底部版本号（读 Info.plist）。
/// 原有功能都保留：删账号（长按账号行）、已发送、去系统设置开通知。
struct AccountsView: View {
    let store: MailStore

    @Environment(\.dismiss) private var dismiss
    @AppStorage("displayName") private var displayName = "伊森"
    @AppStorage("loadRemoteAvatars") private var loadRemoteAvatars = true
    /// 远程图片（TASK-008）：默认开。关掉后详情页不加载正文里的远程图片。
    @AppStorage("loadRemoteImages") private var loadRemoteImages = true
    /// 演示模式（TASK-017）：默认开，只显示虚构邮件。
    @AppStorage("demoMode") private var demoMode = true
    /// 外观（TASK-012）：跟随系统 / 浅色 / 深色，根视图据此定配色。
    @AppStorage("appearance") private var appearance = AppAppearance.system
    /// 减弱动画（TASK-012）：开着时入场动画直接显示终态（与系统设置是「或」）。
    @AppStorage("reduceMotion") private var reduceMotion = false
    /// 后台刷新（TASK-018）：默认开。
    @AppStorage("backgroundRefreshEnabled") private var backgroundRefreshEnabled = true
    @State private var showAdd = false
    @State private var showSent = false
    @State private var accountPendingDelete: Account?
    /// 通知授权状态（TASK-040）：设置页出现时读一次，不轮询。
    @State private var notificationSettings: UNNotificationSettings?
    @FocusState private var nameFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                titleBar
                profileRow

                groupLabel("账号")
                card {
                    if store.accounts.isEmpty {
                        row {
                            Text("还没有添加账号，收件箱显示的是演示用的虚构邮件。")
                                .font(.system(size: 13.5))
                                .foregroundStyle(Color.weakText)
                                .padding(.vertical, 12)
                        }
                        rowDivider
                    }
                    ForEach(store.accounts) { account in
                        accountRow(account)
                        rowDivider
                    }
                    Button { showAdd = true } label: {
                        row {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .medium))
                            Text("添加账号")
                                .font(.system(size: 14.5, weight: .medium))
                            Spacer()
                        }
                        .foregroundStyle(Color.v2Accent)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                footnote("支持 QQ、Gmail、Outlook 和网易邮箱。凭据只保存在本机钥匙串。长按账号可删除。")

                groupLabel("邮件")
                card {
                    Button { showSent = true } label: {
                        row {
                            Text("已发送")
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color.v2Ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.weakText)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                groupLabel("外观")
                card {
                    appearanceSegment
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    rowDivider
                    toggleRow("减弱动画", isOn: $reduceMotion)
                }

                groupLabel("隐私与显示")
                card {
                    toggleRow("加载远程头像", isOn: $loadRemoteAvatars)
                    rowDivider
                    toggleRow("加载远程图片", isOn: $loadRemoteImages)
                }
                footnote("关掉后不向 Gravatar 和发件域名请求头像，正文里的远程图片也不加载，防追踪像素。")

                groupLabel("通知")
                card {
                    toggleRow("后台刷新", isOn: $backgroundRefreshEnabled)
                    rowDivider
                    notificationRow
                }
                footnote("后台刷新由系统决定时机；有新邮件时只通知发件人和主题，不含正文。")

                groupLabel("演示模式")
                card {
                    toggleRow("只显示虚构邮件", isOn: $demoMode)
                }
                footnote("开着时不读取真实邮件、不联网。关掉后才显示真实账号的邮件，切换不会删除任何数据。")

                Text(versionText)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                    .padding(.bottom, 32)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(
            LinearGradient(
                stops: [
                    .init(color: .v2Top1, location: 0),
                    .init(color: .v2SettingsBackground, location: 0.18),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .presentationDragIndicator(.visible)
        .onChange(of: demoMode) {
            // TASK-027：同步写一份到 App Group，小组件读它判断演示模式。
            AppGroup.defaults?.set(demoMode, forKey: "demoMode")
            Task { await store.fetchInbox() }
        }
        .onChange(of: backgroundRefreshEnabled) {
            BackgroundRefreshManager.shared.applyEnabledSetting()
        }
        .onAppear {
            // TASK-040：设置页出现时读一次通知授权状态，不轮询、不常驻监听。
            Task { @MainActor in
                notificationSettings = await UNUserNotificationCenter.current().notificationSettings()
            }
        }
        .confirmationDialog(
            "删除这个账号？",
            isPresented: Binding(
                get: { accountPendingDelete != nil },
                set: { if !$0 { accountPendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: accountPendingDelete
        ) { account in
            Button("删除\(account.displayName)", role: .destructive) {
                store.deleteAccount(account)
                accountPendingDelete = nil
            }
            Button("取消", role: .cancel) { accountPendingDelete = nil }
        } message: { _ in
            Text("会同时清掉该账号的钥匙串凭据和已缓存邮件。")
        }
        .sheet(isPresented: $showAdd) {
            AddAccountView(store: store)
        }
        .sheet(isPresented: $showSent) {
            SentView(store: store)
        }
    }

    // MARK: - 顶部

    private var titleBar: some View {
        HStack {
            Color.clear.frame(width: 44, height: 1)
            Spacer()
            Text("设置")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.v2Ink)
            Spacer()
            Button("完成") { dismiss() }
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Color.v2Accent)
                .frame(width: 44, alignment: .trailing)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
    }

    /// 问候名字：52 笑脸圆 + 名字（可直接改）+「问候区显示的名字」。
    private var profileRow: some View {
        HStack(spacing: 14) {
            SmileBadge(size: 52)
            VStack(alignment: .leading, spacing: 1) {
                TextField("名字", text: $displayName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.v2Ink)
                    .focused($nameFocused)
                    .submitLabel(.done)
                Text(demoMode ? "问候区显示的名字（演示模式下显示虚构名字）" : "问候区显示的名字")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
            }
            Image(systemName: "pencil")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Color.weakText)
                .onTapGesture { nameFocused = true }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
    }

    // MARK: - 账号

    /// 账号行：28 圆角方块字母 + 名称 / 地址 / 上次同步 + 同步开关（TASK-012）。
    /// 上次同步时间按 HARK-NOTES 第 2 条从收件箱挪到这里。
    private func accountRow(_ account: Account) -> some View {
        row {
            Text(Self.tileLetter(for: account.type))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Self.tileColor(for: account.type), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(account.displayName)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.v2Ink)
                Text(account.emailAddress)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
                    .lineLimit(1)
                if account.syncEnabled, let lastSyncAt = store.lastSyncAt {
                    Text("上次同步 \(Self.syncText(lastSyncAt))")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.weakText)
                } else if !account.syncEnabled {
                    Text("同步已关")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.weakText)
                }
            }
            .padding(.vertical, 8)
            Spacer(minLength: 8)
            Toggle("同步 \(account.displayName)", isOn: Binding(
                get: { account.syncEnabled },
                set: { store.setSyncEnabled(account, enabled: $0) }
            ))
            .labelsHidden()
            .tint(Color.v2On)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button(role: .destructive) {
                accountPendingDelete = account
            } label: {
                Label("删除账号", systemImage: "trash")
            }
        }
    }

    private static func tileLetter(for type: Account.AccountType) -> String {
        switch type {
        case .qq: return "Q"
        case .gmail: return "G"
        case .outlook: return "O"
        case .netease: return "网"
        }
    }

    private static func tileColor(for type: Account.AccountType) -> Color {
        switch type {
        case .qq: return Color(red: 62 / 255, green: 155 / 255, blue: 216 / 255)
        case .gmail: return Color(red: 217 / 255, green: 84 / 255, blue: 77 / 255)
        case .outlook: return Color(red: 47 / 255, green: 123 / 255, blue: 214 / 255)
        case .netease: return Color(red: 207 / 255, green: 63 / 255, blue: 57 / 255)
        }
    }

    /// 上次同步：今天 HH:mm，否则 MM-dd HH:mm。
    private static func syncText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 外观

    /// 三段切换（.seg）：--chip 底、圆角 10；选中段白底半粗带浅阴影。
    private var appearanceSegment: some View {
        HStack(spacing: 0) {
            ForEach(AppAppearance.allCases) { mode in
                let selected = appearance == mode
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    appearance = mode
                } label: {
                    Text(mode.title)
                        .font(.system(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Color.v2Ink : Color.v2Ink2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color.v2SegmentSelected)
                                    .shadow(color: Color.black.opacity(0.12), radius: 1.5, y: 1)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.v2Chip, in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - 通知

    /// 通知与角标（TASK-040）：已授权且角标开着显示绿色「已开启」；
    /// 否则显示「未开启」+「去设置」。
    @ViewBuilder
    private var notificationRow: some View {
        row {
            Text("通知与角标")
                .font(.system(size: 14.5))
                .foregroundStyle(Color.v2Ink)
            Spacer()
            if let settings = notificationSettings {
                if settings.authorizationStatus == .authorized && settings.badgeSetting == .enabled {
                    Label("已开启", systemImage: "checkmark")
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color.v2On)
                        .accessibilityLabel(notificationStatusText(settings))
                } else {
                    Button("未开启 · 去设置") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Color.v2Accent)
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(notificationStatusText(settings))，去系统设置打开")
                }
            }
        }
    }

    /// 通知状态文案（TASK-040）。
    private func notificationStatusText(_ settings: UNNotificationSettings) -> String {
        guard settings.authorizationStatus == .authorized else { return "通知：未开启" }
        guard settings.badgeSetting == .enabled else { return "通知：角标未开启" }
        var enabled: [String] = []
        if settings.alertSetting == .enabled { enabled.append("横幅") }
        if settings.soundSetting == .enabled { enabled.append("声音") }
        if settings.badgeSetting == .enabled { enabled.append("角标") }
        return "通知：已开启（\(enabled.joined(separator: "、"))）"
    }

    // MARK: - 版本号

    /// 底部版本号：真实读 Info.plist 的 CFBundleShortVersionString / CFBundleVersion，
    /// 不写死（R14：每版必须更新版号）。
    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "邮箱 \(version)（\(build)）"
    }

    // MARK: - 卡片小部件

    private func groupLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12.5))
            .foregroundStyle(Color.weakText)
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 7)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .lineSpacing(12 * 0.5 - 2)
            .foregroundStyle(Color.weakText)
            .padding(.horizontal, 24)
            .padding(.top, 7)
    }

    /// 圆角卡片（.card）：左右 16、圆角 18、--card 底、1px --cardb 边、浅阴影。
    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .background(Color.v2Card, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.v2CardBorder, lineWidth: 1))
        .shadow(color: Color(red: 60 / 255, green: 70 / 255, blue: 95 / 255).opacity(0.05), radius: 1, y: 1)
        .padding(.horizontal, 16)
    }

    /// 卡片里的一行（.r）：最小高 48、左右 16、间距 12。
    private func row<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            content()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Color.v2Line)
            .frame(height: 1)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        row {
            Toggle(isOn: isOn) {
                Text(title)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.v2Ink)
            }
            .tint(Color.v2On)
        }
    }
}
