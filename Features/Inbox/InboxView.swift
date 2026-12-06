import SwiftUI
import UIKit

/// 统一收件箱（TASK-007，按 docs/design/ref-inbox.jpeg 的感觉重做，
/// 学布局和细节，不照抄文字和图标）。
///
/// 结构：顶部渐变背景 + 顶栏（头像/账号筛/写信）+ 问候区（+ 两只小海鸥）
/// + 「来信 / 订阅」分组列表 + iOS 26 原生 TabView 底栏
/// （TASK-015：收件箱 / 稍后 / 星标 / 已处理 / 搜索，滚动时底栏缩成小胶囊）。
/// 顶栏和问候区在列表里，会随列表上滑一起淡出；下拉刷新是自定义
/// 的海鸥细线条指示，不用系统菊花。
struct InboxView: View {
    let store: MailStore

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("displayName") private var displayName = "伊森"
    /// 演示模式（TASK-017）：开着时问候不用真名，顶栏账号筛显示虚构账号。
    @AppStorage("demoMode") private var demoMode = true
    @Namespace private var zoomNamespace

    @State private var selectedAccountId: UUID?
    @State private var selectedTab: MainTab = .inbox
    @State private var selectedMessage: MailMessage?
    @State private var showCompose = false
    @State private var showSettings = false
    @State private var deferredIds: Set<UUID> = []
    @State private var doneIds: Set<UUID> = []
    @State private var appeared = false
    @State private var headerOffset: CGFloat = 0
    @State private var headerBaseline: CGFloat?
    @State private var pullArmed = false
    @State private var isRefreshing = false

    // MARK: - 派生数据

    /// 按顶栏账号筛过的邮件，日期倒序。
    private var accountMessages: [MailMessage] {
        store.messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .sorted { $0.date > $1.date }
    }

    /// 来信：真人发的（非订阅）。
    private var personalMessages: [MailMessage] {
        accountMessages.filter { !$0.isSubscription }
    }

    /// 订阅：通知/营销/Newsletter。
    private var subscriptionMessages: [MailMessage] {
        accountMessages.filter(\.isSubscription)
    }

    private var unreadCount: Int {
        accountMessages.filter { !$0.isRead }.count
    }

    private var starredMessages: [MailMessage] {
        accountMessages.filter(\.isStarred)
    }

    private var deferredMessages: [MailMessage] {
        accountMessages.filter { deferredIds.contains($0.id) }
    }

    /// 已处理：点过「完成」的邮件（TASK-015 先记在本轮内存里，
    /// IMAP 归档移走是 TASK-008 的范围）。
    private var doneMessages: [MailMessage] {
        accountMessages.filter { doneIds.contains($0.id) }
    }

    /// 顶栏随列表上滑淡出（上滑 120pt 后完全透明）。
    private var headerOpacity: Double {
        headerOffset >= 0 ? 1 : max(0, 1 + Double(headerOffset) / 120)
    }

    // MARK: - 主体

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("收件箱", systemImage: "envelope", value: MainTab.inbox) {
                tabRoot { inboxList }
            }
            .badge(unreadCount)
            Tab("稍后", systemImage: "clock", value: .deferred) {
                tabRoot {
                    simpleList(
                        title: "稍后", messages: deferredMessages,
                        emptyIcon: "clock", emptyTitle: "没有稍后的邮件",
                        emptySubtitle: "左滑一封邮件，选「稍后」，到点会回到收件箱",
                        swipeStyle: .deferred
                    )
                }
            }
            Tab("星标", systemImage: "star", value: .starred) {
                tabRoot {
                    simpleList(
                        title: "星标", messages: starredMessages,
                        emptyIcon: "star", emptyTitle: "还没有星标邮件",
                        emptySubtitle: "左滑一封邮件，点「星标」就能在这里找到它",
                        swipeStyle: .inbox
                    )
                }
            }
            Tab("已处理", systemImage: "checkmark.square", value: .done) {
                tabRoot {
                    simpleList(
                        title: "已处理", messages: doneMessages,
                        emptyIcon: "checkmark.square", emptyTitle: "还没有已处理的邮件",
                        emptySubtitle: "右滑一封邮件，点「完成」就归到这里",
                        swipeStyle: .inbox
                    )
                }
            }
            Tab(value: .search, role: .search) {
                tabRoot { searchPlaceholder }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottom) {
            deleteToast
        }
        .sheet(isPresented: $showCompose) {
            ComposeView(store: store)
        }
        .sheet(isPresented: $showSettings) {
            AccountsView(store: store)
        }
        .task {
            await store.fetchInbox()
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.4)) { appeared = true }
        }
    }

    /// 一个 Tab 的根：背景光斑 + NavigationStack，详情用 zoom 过渡。
    /// 每个 Tab 各自一个 NavigationStack，点行进详情才不会串 Tab。
    private func tabRoot<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ZStack {
                backgroundGradient
                content()
            }
            .navigationDestination(item: $selectedMessage) { message in
                MessageDetailView(message: message, store: store)
                    .navigationTransition(.zoom(sourceID: message.id, in: zoomNamespace))
            }
        }
    }

    // MARK: - 背景

    private var backgroundGradient: some View {
        LinearGradient(
            stops: [
                Gradient.Stop(color: topColor, location: 0),
                Gradient.Stop(color: bottomColor, location: 0.32),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var topColor: Color {
        colorScheme == .dark
            ? Color(white: 0.14)
            : Color(red: 0.92, green: 0.94, blue: 0.98)
    }

    private var bottomColor: Color {
        colorScheme == .dark ? Color.black : Color.white
    }

    // MARK: - 收件箱列表

    private var inboxList: some View {
        List {
            headerRow
            if !personalMessages.isEmpty {
                sectionTitleRow("来信 \(personalMessages.count)")
                ForEach(Array(personalMessages.enumerated()), id: \.element.id) { index, message in
                    messageRow(message, index: index)
                }
            }
            if !subscriptionMessages.isEmpty {
                sectionTitleRow("订阅 \(subscriptionMessages.count)")
                ForEach(Array(subscriptionMessages.enumerated()), id: \.element.id) { index, message in
                    messageRow(message, index: index)
                }
            }
            if accountMessages.isEmpty {
                EmptyStateView(
                    icon: "tray", title: "收件箱是空的",
                    subtitle: "新邮件到了会显示在这里"
                )
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .coordinateSpace(name: "InboxScroll")
        .onPreferenceChange(HeaderOffsetKey.self, perform: handleHeaderOffset)
        .animation(.easeInOut(duration: 0.25), value: store.messages)
        .overlay(alignment: .top) {
            pullIndicator
        }
    }

    /// 顶栏 + 海鸥 + 问候区：是列表的第一行，随列表滚动。
    /// 海鸥只在顶栏上方的空白条里飞（R8：不压文字）。
    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SeagullSkyView()
                .frame(height: 64)
            VStack(alignment: .leading, spacing: 14) {
                topBar
                greeting
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: HeaderOffsetKey.self,
                    value: proxy.frame(in: .named("InboxScroll")).minY
                )
            }
        )
        .opacity(headerOpacity)
    }

    /// 下拉刷新指示：小海鸥 + 细字，拉过阈值变「松开刷新」。
    @ViewBuilder
    private var pullIndicator: some View {
        if headerOffset > 40 {
            HStack(spacing: 6) {
                SeagullShape(flap: pullArmed ? 0.9 : 0.4)
                    .stroke(Color.secondary, lineWidth: 1.5)
                    .frame(width: 22, height: 10)
                Text(pullArmed ? "松开刷新" : "下拉刷新")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .opacity(min(1, (headerOffset - 40) / 60))
            .padding(.top, 8)
        }
    }

    /// 顶栏偏移：第一次取到的值当基线（静止位置），之后都算相对值。
    /// 下拉过 90pt  armed，松手回到 15pt 内触发刷新。
    private func handleHeaderOffset(_ offset: CGFloat) {
        if headerBaseline == nil { headerBaseline = offset }
        let relative = offset - (headerBaseline ?? offset)
        headerOffset = relative
        guard !isRefreshing else { return }
        if relative > 90 {
            pullArmed = true
        } else if pullArmed && relative < 15 {
            pullArmed = false
            isRefreshing = true
            Task {
                await store.fetchInbox()
                isRefreshing = false
            }
        }
    }

    // MARK: - 顶栏 / 问候区

    private var topBar: some View {
        HStack(spacing: 10) {
            Button {
                showSettings = true
            } label: {
                Text(String(displayName.prefix(1)))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .adaptiveGlass(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")

            // 账号筛选（TASK-014，R9）：顶栏只放一个胶囊，点开菜单选账号，
            // 不再平铺「QQ」等各账号。
            Menu {
                Picker("账号", selection: $selectedAccountId) {
                    Text("全部").tag(nil as UUID?)
                    ForEach(store.displayAccounts) { account in
                        Text(shortName(for: account)).tag(account.id as UUID?)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Circle().fill(selectedAccountColor).frame(width: 8, height: 8)
                    Text(selectedAccountLabel)
                        .font(.subheadline)
                        .fontWeight(.semibold)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background {
                    Capsule().fill(Color.primary.opacity(0.10))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)

            Spacer()

            Button {
                showCompose = true
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .adaptiveGlass(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("写信")
        }
        .padding(.horizontal, 16)
    }

    /// 当前选中的账号在胶囊里显示的名字。
    private var selectedAccountLabel: String {
        guard let id = selectedAccountId,
              let account = store.displayAccounts.first(where: { $0.id == id }) else {
            return "全部"
        }
        return shortName(for: account)
    }

    /// 当前选中的账号在胶囊里显示的小色点颜色。
    private var selectedAccountColor: Color {
        guard let id = selectedAccountId,
              let account = store.displayAccounts.first(where: { $0.id == id }) else {
            return .primary
        }
        return account.color
    }

    private func shortName(for account: Account) -> String {
        // 演示模式：虚构账号直接显示虚构名，不显示 QQ / Gmail 这类真实品牌。
        if demoMode { return account.displayName }
        switch account.type {
        case .qq: return "QQ"
        case .gmail: return "Gmail"
        case .outlook: return "Outlook"
        case .netease: return "网易"
        }
    }

    private var greeting: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(demoMode ? "你好。" : "\(greetingWord)，\(displayName)。")
                .font(.title3)
                .fontWeight(.semibold)
            HStack(spacing: 4) {
                Text("你有")
                overlappingAvatars(for: personalMessages.filter { !$0.isRead })
                Text("\(personalMessages.count) 封来信")
                Text("和")
                overlappingAvatars(for: accountMessages.filter { !$0.isRead })
                Text("\(unreadCount) 封待读。")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
    }

    /// 问候语按本地时间分段（TASK-014，R7：凌晨 2 点显示「早上好」是错的）。
    private var greetingWord: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "早上好"
        case 11..<13: return "中午好"
        case 13..<18: return "下午好"
        case 18..<23: return "晚上好"
        default: return "夜深了"
        }
    }

    /// 最多 3 个小圆头像叠放，带描边。
    private func overlappingAvatars(for messages: [MailMessage]) -> some View {
        HStack(spacing: -6) {
            ForEach(Array(messages.prefix(3)), id: \.id) { message in
                SenderAvatarView(email: message.senderAddress, name: message.senderName, size: 18)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.5))
            }
        }
    }

    // MARK: - 列表行

    private func sectionTitleRow(_ title: String) -> some View {
        Text(title)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 10)
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 2, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    private enum RowSwipe {
        case inbox
        case deferred
    }

    private func messageRow(_ message: MailMessage, index: Int) -> some View {
        Button {
            selectedMessage = message
        } label: {
            rowContent(message)
                .matchedTransitionSource(id: message.id, in: zoomNamespace)
        }
        .buttonStyle(PressScaleButtonStyle())
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        // 左滑三键（TASK-014，SPEC）：星标 / 稍后 / 删除，不允许全滑触发。
        // 声明顺序：先声明的最靠右边缘（Apple 文档），
        // 这样视觉上从左到右是 星标 / 稍后 / 删除。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deleteMessage(message)
            } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.deleteRed)
            Button {
                deferMessage(message)
            } label: {
                Label("稍后", systemImage: "clock")
            }
            .tint(.laterGreen)
            Button {
                toggleStar(message)
            } label: {
                Label(message.isStarred ? "取消星标" : "星标",
                      systemImage: message.isStarred ? "star.slash" : "star")
            }
            .tint(.starGold)
        }
        // 右滑仍是「完成」。
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                markDone(message)
            } label: {
                Label("完成", systemImage: "checkmark")
            }
            .tint(.doneGray)
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .animation(.easeOut(duration: 0.35).delay(Double(min(index, 10)) * 0.03), value: appeared)
    }

    private func rowContent(_ message: MailMessage) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SenderAvatarView(email: message.senderAddress, name: message.senderName, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(message.senderName)
                        .font(.headline)
                        .fontWeight(message.isRead ? .regular : .semibold)
                        .lineLimit(1)
                    Spacer()
                    Text(Self.timeText(for: message.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(message.subject.isEmpty ? "（无主题）" : message.subject)
                    .font(.subheadline)
                    .fontWeight(message.isRead ? .regular : .semibold)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private static func timeText(for date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            let formatter = DateFormatter()
            formatter.dateFormat = "HH:mm"
            return formatter.string(from: date)
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "MM-dd"
            return formatter.string(from: date)
        }
    }

    /// 完成 = 记进已处理 Tab + 标已读（IMAP 归档移走是 TASK-008 的范围，
    /// 这里只标已读）。已完成的邮件不再留在「稍后」里。
    private func markDone(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        doneIds.insert(message.id)
        deferredIds.remove(message.id)
        store.markRead(message)
    }

    /// 稍后：先只记在本轮内存里，稍后 Tab 能看到；持久化以后任务再做。
    private func deferMessage(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        deferredIds.insert(message.id)
    }

    /// 星标切换（TASK-014）：内存 + 缓存，星标 Tab 实时增减。
    private func toggleStar(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.toggleStar(message)
    }

    /// 删除（TASK-014）：本地先移出 + toast 撤销 5 秒，超时后才提交服务器。
    private func deleteMessage(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.deleteMessage(message)
    }

    // MARK: - 删除 toast（TASK-014）

    /// 底部 toast：删除后 5 秒内显示「已删除 · 撤销」；服务器提交失败时
    /// 显示轻提示。盖在 Tab 栏上方。
    @ViewBuilder
    private var deleteToast: some View {
        if store.pendingDeletion != nil {
            HStack(spacing: 12) {
                Text("已删除")
                    .font(.subheadline)
                Button("撤销") {
                    store.undoDelete()
                }
                .font(.subheadline)
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .adaptiveGlass(in: Capsule())
            .padding(.bottom, 96)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let error = store.deleteError {
            Text(error)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .adaptiveGlass(in: Capsule())
                .padding(.bottom, 96)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - 其他 Tab

    private func simpleList(
        title: String, messages: [MailMessage],
        emptyIcon: String, emptyTitle: String, emptySubtitle: String,
        swipeStyle: RowSwipe
    ) -> some View {
        List {
            Text(title)
                .font(.title3)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                simpleRow(message, index: index, swipeStyle: swipeStyle)
            }
            if messages.isEmpty {
                EmptyStateView(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func simpleRow(_ message: MailMessage, index: Int, swipeStyle: RowSwipe) -> some View {
        Button {
            selectedMessage = message
        } label: {
            rowContent(message)
                .matchedTransitionSource(id: message.id, in: zoomNamespace)
        }
        .buttonStyle(PressScaleButtonStyle())
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        // 左滑三键（TASK-014）：星标 / 稍后（稍后 Tab 里是取消稍后）/ 删除。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deleteMessage(message)
            } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.deleteRed)
            if swipeStyle == .deferred {
                Button {
                    deferredIds.remove(message.id)
                } label: {
                    Label("取消稍后", systemImage: "clock.badge.xmark")
                }
                .tint(.laterGreen)
            } else {
                Button {
                    deferMessage(message)
                } label: {
                    Label("稍后", systemImage: "clock")
                }
                .tint(.laterGreen)
            }
            Button {
                toggleStar(message)
            } label: {
                Label(message.isStarred ? "取消星标" : "星标",
                      systemImage: message.isStarred ? "star.slash" : "star")
            }
            .tint(.starGold)
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            Button {
                markDone(message)
            } label: {
                Label("完成", systemImage: "checkmark")
            }
            .tint(.doneGray)
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .animation(.easeOut(duration: 0.35).delay(Double(min(index, 10)) * 0.03), value: appeared)
    }

    private var searchPlaceholder: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("搜索即将上线")
                .font(.headline)
            Text("搜索功能见 TASK-011，敬请期待。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 底部 Tab（TASK-015：iOS 26 原生 TabView；搜索用 `Tab(value:role: .search)`，
/// 光 `Tab(role:)` 的 TabValue 是 Never，和带 value 的 Tab 混用编不过；
/// role 让系统渲染成右侧圆形玻璃按钮）。
private enum MainTab: Hashable {
    case inbox
    case deferred
    case starred
    case done
    case search
}

/// 顶栏偏移量（相对静止位置）：供下拉刷新和顶栏淡出用。
private struct HeaderOffsetKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// 点按压缩放 0.98 的按钮样式（行点按反馈）。
private struct PressScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
