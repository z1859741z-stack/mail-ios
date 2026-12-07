import SwiftUI
import UIKit
import UserNotifications

/// 设置页（TASK-068 按 v2 Settings 稿重做）：ScrollView + 分组圆角卡片，
/// 不用 Form。问候名字、账号列表（各带同步开关 + 账号下方小字
/// 「上次同步 HH:mm」）+ 添加账号、外观三段切换、减弱动画、远程头像/
/// 远程图片开关 + 说明、后台刷新、通知与角标、演示模式、底部版本号。
/// 现有功能全保留：改名、删账号（长按菜单 + 确认）、添加账号、已发送、
/// 外观、减弱动画、远程头像/图片、后台刷新、通知状态、演示模式。
/// 没加账号时收件箱显示示例邮件，加了就走真实收信。
struct AccountsView: View {
    let store: MailStore

    @Environment(\.dismiss) private var dismiss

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
    /// 待删除的账号（TASK-068）：长按菜单选「删除账号」后弹确认。
    @State private var accountPendingDelete: Account?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        profileRow

                        groupLabel("账号")
                        accountCard
                        footnote("支持 QQ、Gmail、Outlook 和网易邮箱。凭据只保存在本机钥匙串。")

                        groupLabel("外观")
                        appearanceCard

                        groupLabel("隐私与显示")
                        privacyCard
                        footnote("关掉后不向 Gravatar 和发件域名请求头像，正文里的远程图片也不加载，防追踪像素。")

                        groupLabel("通知")
                        notificationCard
                        if !isNotificationFullyEnabled {
                            footnote("通知或角标没开时，新邮件不会显示角标数字。请点「通知与角标」去系统设置里打开通知，并确认角标已开启。")
                        }

                        groupLabel("演示模式")
                        demoCard
                        footnote("开着时不读取真实邮件、不联网。关掉后才显示真实账号的邮件，切换不会删除任何数据。")

                        versionText
                    }
                    .padding(.bottom, 24)
                }
            }
            .background(pageBackground)
            .toolbar(.hidden, for: .navigationBar)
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
            .alert(
                "删除这个账号？",
                isPresented: Binding(
                    get: { accountPendingDelete != nil },
                    set: { if !$0 { accountPendingDelete = nil } }
                ),
                presenting: accountPendingDelete
            ) { account in
                Button("删除", role: .destructive) {
                    store.deleteAccount(account)
                    accountPendingDelete = nil
                }
                Button("取消", role: .cancel) {
                    accountPendingDelete = nil
                }
            } message: { account in
                Text("会同时清掉 \(account.displayName) 的钥匙串凭据和已缓存邮件。")
            }
        }
    }

    // MARK: - 顶栏

    /// 顶栏（Settings 稿）：标题「设置」15 半粗居中，右「完成」14.5 半粗
    /// 强调蓝，点一下关掉本页。拖动手柄用系统 sheet 自带的，不另画。
    private var header: some View {
        HStack {
            Spacer().frame(width: 44)
            Spacer()
            Text("设置")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Button("完成") { dismiss() }
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Color.v2Accent)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    // MARK: - 背景

    /// 页面背景（Settings 稿）：顶部 #DDE2EB（v2Top1）→ 底色 #F4F5F8
    /// （18% 起到底），深色同款两段。
    private var pageBackground: some View {
        LinearGradient(
            stops: [
                .init(color: Color.v2Top1, location: 0),
                .init(color: Color.settingsPageBackground, location: 0.18),
                .init(color: Color.settingsPageBackground, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    // MARK: - 问候名字

    /// 问候名字行（Settings 稿）：52 蓝渐变笑脸圆 + 名字 17 半粗 +
    /// 小字「问候区显示的名字」+ 右箭头，点进去改名。演示模式显示虚构名
    /// 阿远，和收件箱问候区同款逻辑。
    private var profileRow: some View {
        NavigationLink {
            NameEditView(displayName: $displayName)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(
                        RadialGradient(
                            colors: [Color.settingsGradientTop, Color.settingsGradientMid, Color.settingsGradientBottom],
                            center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 52
                        )
                    )
                    SettingsSmileyShape()
                        .stroke(Color.settingsFace, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                        .frame(width: 26, height: 26)
                }
                .frame(width: 52, height: 52)
                .shadow(color: Color(red: 80 / 255, green: 130 / 255, blue: 200 / 255, opacity: 0.35), radius: 12, x: 0, y: 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(demoMode ? "阿远" : displayName)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.primaryText)
                    Text("问候区显示的名字")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.weakText)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 分组卡片

    /// 分组标题（Settings 稿 .gl）：12.5 弱化灰，左右 24，上 22 下 7。
    private func groupLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 12.5))
            .foregroundStyle(Color.weakText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 7)
    }

    /// 卡片下小字说明（Settings 稿 .ft）：12 弱化灰，左右 24，上 7，行距 1.5。
    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12))
            .foregroundStyle(Color.weakText)
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, 7)
    }

    /// 分组圆角卡片（Settings 稿 .card）：左右 16、圆角 18、底色 --card、
    /// 描边 --cardb、淡淡阴影。行间细线用 divider（--line）。
    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .background(Color.settingsCardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.settingsCardBorder, lineWidth: 1))
        .shadow(color: Color(red: 60 / 255, green: 70 / 255, blue: 95 / 255, opacity: 0.05), radius: 2, x: 0, y: 1)
        .padding(.horizontal, 16)
    }

    /// 行间细线（Settings 稿 --line），占满卡片宽度。
    private var divider: some View {
        Rectangle()
            .fill(Color.separator)
            .frame(height: 1)
    }

    /// 开关行（Settings 稿 .r）：48 高，标题 14.5，开关在右。
    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 14.5))
                .foregroundStyle(Color.primaryText)
            Spacer()
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .tint(Color.settingsToggleOn)
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 16)
    }

    // MARK: - 账号

    /// 账号卡：每行色块首字 + 名字 / 邮箱 / 上次同步小字 + 同步开关；
    /// 下面「添加账号」「已发送」两行。删账号走长按菜单 + 确认
    /// （旧版左滑删除随 Form 一起去掉，功能保留）。
    private var accountCard: some View {
        card {
            if store.accounts.isEmpty {
                Text("还没有添加账号，收件箱显示的是演示用的虚构邮件。")
                    .font(.system(size: 14.5))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 48)
                    .padding(.horizontal, 16)
                divider
            } else {
                ForEach(store.accounts) { account in
                    accountRow(account)
                    divider
                }
            }
            Button { showAdd = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 20))
                    Text("添加账号")
                        .font(.system(size: 14.5, weight: .medium))
                }
                .foregroundStyle(Color.v2Accent)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 48)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            divider
            Button { showSent = true } label: {
                HStack(spacing: 12) {
                    Text("已发送")
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color.primaryText)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.weakText)
                }
                .frame(minHeight: 48)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// 账号行：28 圆角 8 色块首字 + 名字 14.5 / 邮箱 12 弱化灰 /
    /// 上次同步 12 弱化灰 + 同步开关。色块用账号自己的颜色
    /// （和收件箱胶囊小圆点同款）。
    private func accountRow(_ account: Account) -> some View {
        HStack(spacing: 12) {
            Text(String(account.displayName.prefix(1)))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(account.color))
            VStack(alignment: .leading, spacing: 1) {
                Text(account.displayName)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.primaryText)
                    .lineLimit(1)
                Text(account.emailAddress)
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
                    .lineLimit(1)
                // 上次同步（HARK-NOTES 第 2 条）：收件箱的上次同步挪到这里。
                // 只有一份全局同步时间，各账号行显示同一份。
                if let lastSyncAt = store.lastSyncAt {
                    Text("上次同步 \(Self.syncTimeText(lastSyncAt))")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                }
            }
            Spacer()
            // 同步开关（TASK-012）：关掉后不再拉取该账号，
            // 已缓存的邮件仍显示。
            Toggle("同步 \(account.displayName)", isOn: Binding(
                get: { account.syncEnabled },
                set: { store.setSyncEnabled(account, enabled: $0) }
            ))
            .labelsHidden()
            .tint(Color.settingsToggleOn)
        }
        .frame(minHeight: 48)
        .padding(.horizontal, 16)
        .contentShape(Rectangle())
        .contextMenu {
            Button(role: .destructive) {
                accountPendingDelete = account
            } label: {
                Label("删除账号", systemImage: "trash")
            }
        }
    }

    /// 上次同步时间只显示 HH:mm（任务定的文案格式）。
    private static func syncTimeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 外观

    /// 外观卡：三段切换（跟随系统 / 浅色 / 深色）+ 减弱动画。
    /// 三段切换按 Settings 稿 .seg 自绘（TASK-070）：段高 30 圆角 8，
    /// 选中段 cardb 底 + 阴影（深色选中 白 16%），不用系统 Picker。
    private var appearanceCard: some View {
        card {
            HStack(spacing: 0) {
                ForEach(AppAppearance.allCases) { mode in
                    Button { appearance = mode } label: {
                        Text(mode.title)
                            .font(.system(size: 13, weight: appearance == mode ? .semibold : .regular))
                            .foregroundStyle(appearance == mode ? Color.primaryText : Color.readTitle)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(
                                appearance == mode ? Color.settingsSegSelected : .clear,
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .shadow(
                                color: appearance == mode
                                    ? Color(red: 60 / 255, green: 70 / 255, blue: 95 / 255, opacity: 0.15)
                                    : .clear,
                                radius: 3, x: 0, y: 1
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(Color.chipBackground, in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            divider
            toggleRow("减弱动画", isOn: $reduceMotion)
        }
    }

    // MARK: - 隐私与显示

    /// 隐私与显示卡：加载远程头像 / 加载远程图片。
    private var privacyCard: some View {
        card {
            toggleRow("加载远程头像", isOn: $loadRemoteAvatars)
            divider
            toggleRow("加载远程图片", isOn: $loadRemoteImages)
        }
    }

    // MARK: - 通知

    /// 通知卡：后台刷新 + 通知与角标。通知行点一下去系统设置；
    /// 已开启显示绿色「✓ 已开启」，否则显示弱化灰「未开启」。
    private var notificationCard: some View {
        card {
            toggleRow("后台刷新", isOn: $backgroundRefreshEnabled)
                .onChange(of: backgroundRefreshEnabled) {
                    BackgroundRefreshManager.shared.applyEnabledSetting()
                }
            divider
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                HStack(spacing: 12) {
                    Text("通知与角标")
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color.primaryText)
                    Spacer()
                    if isNotificationFullyEnabled {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 16))
                            Text("已开启")
                                .font(.system(size: 13.5))
                        }
                        .foregroundStyle(Color.settingsToggleOn)
                    } else {
                        Text("未开启")
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color.weakText)
                    }
                }
                .frame(minHeight: 48)
                .padding(.horizontal, 16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    /// 通知完全开启（TASK-040）：已授权且角标开着才算；未授权 /
    /// 未决定 / 被拒都算未开启。还没读到授权状态时按未开启显示。
    private var isNotificationFullyEnabled: Bool {
        guard let settings = notificationSettings else { return false }
        return settings.authorizationStatus == .authorized
            && settings.badgeSetting == .enabled
    }

    // MARK: - 演示模式

    /// 演示模式卡：只显示虚构邮件。
    private var demoCard: some View {
        card {
            toggleRow("只显示虚构邮件", isOn: $demoMode)
        }
        .onChange(of: demoMode) {
            // TASK-027：同步写一份到 App Group，小组件读它判断演示模式。
            AppGroup.defaults?.set(demoMode, forKey: "demoMode")
            Task { await store.fetchInbox() }
        }
    }

    // MARK: - 版本号

    /// 底部版本号（任务定式「邮箱 1.0（build）」，取真实包信息）：
    /// 短版本号 + build 号，如「邮箱 1.0.7（7）」。
    private var versionText: some View {
        Text("邮箱 \(Self.appVersion)（\(Self.appBuild)）")
            .font(.system(size: 12))
            .foregroundStyle(Color.weakText)
            .frame(maxWidth: .infinity)
            .padding(.top, 28)
    }

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private static var appBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }
}

/// 笑脸（和收件箱顶栏设置圆钮同款，按 Main 稿的 SVG 路径画，24×24）。
/// InboxView 里也有一个同款私有图形，这里复制一份，保持设置页自包含。
private struct SettingsSmileyShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * s, y: y * s) }
        var path = Path()
        path.move(to: p(8.5, 9.5))
        path.addLine(to: p(8.5, 11))
        path.move(to: p(15.5, 9.5))
        path.addLine(to: p(15.5, 11))
        path.move(to: p(8.5, 14.5))
        path.addCurve(to: p(15.5, 14.5), control1: p(10.3, 16.3), control2: p(13.7, 16.3))
        return path
    }
}

/// 改名字（TASK-068）：问候区显示的名字，改完直接生效。
private struct NameEditView: View {
    @Binding var displayName: String

    var body: some View {
        List {
            Section {
                TextField("问候区显示的名字", text: $displayName)
            } footer: {
                Text("收件箱问候区显示这个名字。")
            }
        }
        .navigationTitle("名字")
        .navigationBarTitleDisplayMode(.inline)
    }
}
