import SwiftUI
import UIKit

/// 收件箱顶栏「全部」胶囊菜单里的分类筛选（v2 设计稿，HARK-NOTES 第 1 条）：
/// 全部 / 来信 / 订阅，只影响列表显示，不动缓存和同步。
enum InboxFilter: String, CaseIterable, Identifiable {
    case all
    case personal
    case subscription

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .personal: return "来信"
        case .subscription: return "订阅"
        }
    }
}

/// 统一收件箱（v2 设计稿 Main + Swipe，docs/design/v2/）。
///
/// 结构：顶部淡灰渐变 + 顶栏（左 设置圆钮 / 「全部」胶囊菜单 / 海鸥 /
/// 右 写信玻璃圆钮）+ 问候两行（带小色点）+ 「来信 N」「订阅 N」两组
/// + iOS 26 原生 TabView 底栏（收件箱 .badge / 稍后 / 星标 / 已处理 +
/// Tab(role: .search)，滚动时收起）。
/// 按稿子去掉了：仅看未读、上次同步（挪到设置页账号行）、摘要行、未读圆点；
/// 分类筛选和「全部标为已读」收进「全部」胶囊的系统 Menu。
/// 顶栏和问候区在列表里，会随列表上滑一起淡出；下拉刷新是自定义
/// 的海鸥细线条指示，不用系统菊花。
struct InboxView: View {
    let store: MailStore

    /// 入场动画开关（TASK-019）：由根视图的开屏状态控制，开屏退场时翻成
    /// true；默认 true，不传时保持原来的直接显示。
    var entranceAppeared: Bool = true

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("displayName") private var displayName = "伊森"
    /// 演示模式（TASK-017）：开着时问候用稿子里的虚构名字，顶栏账号筛显示虚构账号。
    @AppStorage("demoMode") private var demoMode = true
    @Namespace private var zoomNamespace

    @State private var selectedAccountId: UUID?
    /// 分类筛选（v2）：全部 / 来信 / 订阅，默认全部。
    @State private var selectedFilter: InboxFilter = .all
    @State private var selectedTab: MainTab = .inbox
    @State private var selectedMessage: MailMessage?
    @State private var showCompose = false
    @State private var showSettings = false
    /// 稍后时间选择：正在给哪封邮件选稍后（TASK-025）。
    @State private var pendingDeferMessage: MailMessage?
    @State private var showDeferSheet = false
    /// 稍后 toast：刚稍后的邮件 + 时间，5 秒内可撤销（TASK-025）。
    @State private var snoozeToast: (message: MailMessage, until: Date)?
    /// 全部标为已读的撤销（v2）：刚标掉的那批，5 秒内可撤销。
    @State private var markAllReadUndo: [MailMessage]?
    /// 搜索框输入（TASK-011）：绑 .searchable；真正用来过滤的是
    /// 下面的防抖后文本，正在输入时不反复算结果。
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchDebounceTask: Task<Void, Never>?
    /// 服务器补查任务（TASK-048）：词一变就取消旧任务、清掉旧结果。
    @State private var serverSearchTask: Task<Void, Never>?
    /// 服务器补查进行中（TASK-048）：服务器分组标题显示「还在查找…」。
    @State private var isServerSearching = false
    @State private var headerOffset: CGFloat = 0
    @State private var headerBaseline: CGFloat?
    @State private var pullArmed = false
    @State private var isRefreshing = false
    /// 全部标为已读进行中（TASK-053）：逐封标时菜单项置灰防重入。
    @State private var isMarkingAllRead = false

    // MARK: - 派生数据

    /// 按顶栏账号筛过的邮件，日期倒序。
    private var accountMessages: [MailMessage] {
        store.messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .sorted { $0.date > $1.date }
    }

    /// 来信：真人发的（非订阅）。稍后和已完成的邮件不在收件箱里（SPEC：
    /// 收件箱是「未完成、未稍后」的邮件），到点后才回来。
    /// 分类筛选选了「订阅」时这一组不显示。
    private var personalMessages: [MailMessage] {
        guard selectedFilter != .subscription else { return [] }
        return accountMessages.filter { !$0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted }
    }

    /// 订阅：通知/营销/Newsletter。分类筛选选了「来信」时不显示。
    private var subscriptionMessages: [MailMessage] {
        guard selectedFilter != .personal else { return [] }
        return accountMessages.filter { $0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted }
    }

    private var unreadCount: Int {
        accountMessages.filter { !$0.isRead && $0.snoozedUntil == nil }.count
    }

    /// 当前收件箱列表里可见的未读（TASK-053）：来信 + 订阅两组；
    /// 账号筛选、分类筛选都已叠加；已稍后/已完成的本来就不在列表里，不会被误标。
    private var visibleUnreadMessages: [MailMessage] {
        (personalMessages + subscriptionMessages).filter { !$0.isRead }
    }

    private var starredMessages: [MailMessage] {
        accountMessages.filter(\.isStarred)
    }

    /// 稍后：设了稍后时间、还没到点的邮件，按到点时间排序（SPEC）。
    private var deferredMessages: [MailMessage] {
        accountMessages
            .filter { $0.snoozedUntil != nil }
            .sorted { ($0.snoozedUntil ?? .distantFuture) < ($1.snoozedUntil ?? .distantFuture) }
    }

    /// 已处理：点过「完成」的邮件（TASK-008）。按完成时间倒序。
    private var doneMessages: [MailMessage] {
        accountMessages
            .filter(\.isCompleted)
            .sorted { ($0.doneAt ?? $0.date) > ($1.doneAt ?? $1.date) }
    }

    // MARK: - 搜索（TASK-011 / TASK-048，v2 分「本地」「服务器」两段）

    /// 防抖后的搜索词（去首尾空白）；空表示没在搜。
    private var searchQuery: String {
        debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本地搜索结果：只在本地缓存里找，不触发任何 IMAP 拉取；日期倒序。
    /// 匹配主题、发件人名/地址、正文、摘要，中文按包含匹配，不区分大小写。
    /// 账号筛选（TASK-029）：与收件箱共用同一个 selectedAccountId。
    private var localSearchResults: [MailMessage] {
        let query = searchQuery
        guard !query.isEmpty else { return [] }
        return store.messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter { Self.matchesSearch($0, query: query) }
            .sorted { $0.date > $1.date }
    }

    /// 服务器补查结果（TASK-048）：只在内存里，去掉本地已有的，日期倒序。
    private var serverSearchResults: [MailMessage] {
        let localIds = Set(localSearchResults.map(\.id))
        return store.serverSearchMessages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter { !localIds.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    /// 服务器补查（TASK-048）：防抖后的词一变就触发；本地结果少于 5 封
    /// 才补查，演示模式 / 没真实账号不查。失败静默，只显示本地结果。
    private func triggerServerSearch() {
        serverSearchTask?.cancel()
        serverSearchTask = nil
        store.serverSearchMessages = []
        let query = searchQuery
        guard !query.isEmpty,
              localSearchResults.count < 5,
              !demoMode, !store.accounts.isEmpty else {
            isServerSearching = false
            return
        }
        isServerSearching = true
        serverSearchTask = Task {
            let results = await store.searchServer(query: query, accountId: selectedAccountId)
            guard !Task.isCancelled else { return }
            guard query == searchQuery else { return }
            store.serverSearchMessages = results
            isServerSearching = false
        }
    }

    /// 一封邮件是否命中搜索词：主题 / 发件人名 / 发件地址 / 正文 / 摘要任一包含即命中。
    private static func matchesSearch(_ message: MailMessage, query: String) -> Bool {
        message.subject.localizedCaseInsensitiveContains(query)
            || message.senderName.localizedCaseInsensitiveContains(query)
            || message.senderAddress.localizedCaseInsensitiveContains(query)
            || message.body.localizedCaseInsensitiveContains(query)
            || message.snippet.localizedCaseInsensitiveContains(query)
    }

    /// 搜索结果的正文片段（Search 稿 .sn）：主题和发件人没命中、正文/摘要命中时，
    /// 取命中词前后一段「……前文命中后文……」；主题命中就不显示片段。
    private static func searchExcerpt(for message: MailMessage, query: String) -> String? {
        guard !query.isEmpty,
              !message.subject.localizedCaseInsensitiveContains(query),
              !message.senderName.localizedCaseInsensitiveContains(query) else { return nil }
        let source = message.body.isEmpty ? message.snippet : message.body
        let flat = source
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
        guard let range = flat.range(of: query, options: [.caseInsensitive], locale: .current) else {
            return nil
        }
        let start = flat.index(range.lowerBound, offsetBy: -12, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(range.upperBound, offsetBy: 24, limitedBy: flat.endIndex) ?? flat.endIndex
        let core = flat[start..<end].trimmingCharacters(in: .whitespaces)
        return "……\(core)……"
    }

    /// 输入防抖（TASK-011）：停 0.2 秒没再输入才真正过滤。
    private func debounceSearchText(_ newValue: String) {
        searchDebounceTask?.cancel()
        searchDebounceTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            debouncedSearchText = newValue
        }
    }

    /// 顶栏随列表上滑淡出（上滑 120pt 后完全透明）。
    private var headerOpacity: Double {
        headerOffset >= 0 ? 1 : max(0, 1 + Double(headerOffset) / 120)
    }

    /// headerRow 的身份（R13）：行高/内容受这几个状态影响——收件箱从空到有
    /// （同步完成）、有没有未读（问候第二行的小色点）、分类筛选。
    /// List（UITableView）会缓存行高，内容变高后不一定重测，底下的控件
    /// 会被裁掉；身份一变就当成新行重建、重测。只在状态翻转时变一次，平时不抖。
    /// v2 起「全部标为已读」在「全部」胶囊菜单里（顶栏，不会被裁），
    /// 仅看未读 / 上次同步按稿子去掉了。
    private var headerRowID: String {
        "\(store.messages.isEmpty)-\(visibleUnreadMessages.isEmpty)-\(selectedFilter.rawValue)"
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
            Tab("已处理", systemImage: "checkmark.rectangle", value: .done) {
                tabRoot {
                    simpleList(
                        title: "已处理", messages: doneMessages,
                        emptyIcon: "checkmark.rectangle", emptyTitle: "还没有已处理的邮件",
                        emptySubtitle: "右滑一封邮件，点「完成」就归到这里",
                        swipeStyle: .done
                    )
                }
            }
            Tab(value: .search, role: .search) {
                tabRoot { searchList }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .overlay(alignment: .bottom) {
            toastLayer
                .padding(.bottom, 58)
                .animation(.easeInOut(duration: 0.25), value: toastIdentity)
        }
        .sheet(isPresented: $showCompose) {
            ComposeView(store: store)
        }
        .sheet(isPresented: $showSettings) {
            AccountsView(store: store)
        }
        .sheet(isPresented: $showDeferSheet) {
            if let message = pendingDeferMessage {
                SnoozeSheet(
                    message: message,
                    onPick: { picked, until in
                        deferMessage(picked, until: until)
                        showDeferSheet = false
                    },
                    onCancel: { showDeferSheet = false }
                )
            }
        }
        .task {
            await store.fetchInbox()
        }
        // 回前台时检查到点的稍后（TASK-025）；回前台刷新（TASK-016）。
        .onChange(of: scenePhase) { _, newValue in
            if newValue == .active {
                store.returnDueMessages()
                store.refreshIfNeeded()
            }
        }
        // 点通知进详情（TASK-018）。
        .onChange(of: store.pendingDeepLinkMessageId) { _, id in openDeepLink(id) }
        .onChange(of: store.messages) { _, _ in openDeepLink(store.pendingDeepLinkMessageId) }
        // 小组件点空白处进收件箱（TASK-027）：切回 Tab，再清掉。
        .onChange(of: store.pendingOpenInbox) { _, open in
            guard open else { return }
            selectedTab = .inbox
            store.pendingOpenInbox = false
        }
    }

    /// 点通知进详情（TASK-018）：邮件在列表里就切回收件箱 Tab 并打开详情。
    private func openDeepLink(_ id: UUID?) {
        guard let id, let message = store.messages.first(where: { $0.id == id }) else { return }
        selectedTab = .inbox
        selectedMessage = message
        store.pendingDeepLinkMessageId = nil
    }

    /// 一个 Tab 的根：v2 淡灰渐变背景 + NavigationStack，详情用 zoom 过渡。
    /// 每个 Tab 各自一个 NavigationStack，点行进详情才不会串 Tab。
    private func tabRoot<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ZStack {
                V2PageBackground()
                content()
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedMessage) { message in
                MessageDetailView(message: message, store: store)
                    .navigationTransition(.zoom(sourceID: message.id, in: zoomNamespace))
            }
        }
    }

    // MARK: - 收件箱列表

    private var inboxList: some View {
        List {
            headerRow
            if !personalMessages.isEmpty {
                sectionTitleRow("来信", count: personalMessages.count, top: 16)
                ForEach(Array(personalMessages.enumerated()), id: \.element.id) { index, message in
                    messageRow(message, index: index)
                }
            }
            if !subscriptionMessages.isEmpty {
                sectionTitleRow("订阅", count: subscriptionMessages.count, top: personalMessages.isEmpty ? 16 : 20)
                ForEach(Array(subscriptionMessages.enumerated()), id: \.element.id) { index, message in
                    messageRow(message, index: index)
                }
            }
            if store.canLoadMore {
                loadMoreRow
            }
            if accountMessages.isEmpty {
                EmptyStateView(
                    icon: "tray", title: "收件箱是空的",
                    subtitle: "新邮件到了会显示在这里"
                )
            } else if selectedFilter != .all,
                      personalMessages.isEmpty && subscriptionMessages.isEmpty {
                EmptyStateView(
                    icon: "tray", title: "这个分类下没有邮件",
                    subtitle: "点顶部「全部」胶囊，换个分类看看"
                )
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .coordinateSpace(name: "InboxScroll")
        .onPreferenceChange(HeaderOffsetKey.self, perform: handleHeaderOffset)
        // R13：开屏退场后重取淡出基线。
        .onChange(of: entranceAppeared) { _, appeared in
            if appeared { headerBaseline = nil }
        }
        .animation(.easeInOut(duration: 0.25), value: store.messages)
        .overlay(alignment: .top) {
            pullIndicator
        }
    }

    /// 顶栏 + 海鸥 + 问候区：是列表的第一行，随列表滚动。
    /// 海鸥在顶栏中间的空白里飞（R8：不压文字）。
    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 20) {
            topBar
            greeting
        }
        // 顶栏 + 问候区入场（TASK-019）：开屏退场后 0.06 秒淡入上移。
        .entranceAppear(appeared: entranceAppeared, delay: 0.06)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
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
        // R13：状态一变就重建重测（见 headerRowID），防 List 缓存的旧行高把内容裁掉。
        .id(headerRowID)
    }

    /// 下拉刷新指示：小海鸥 + 细字，拉过阈值变「松开刷新」。
    @ViewBuilder
    private var pullIndicator: some View {
        if headerOffset > 40 {
            HStack(spacing: 6) {
                SeagullShape(flap: pullArmed ? 0.9 : 0.4)
                    .stroke(Color.weakText, lineWidth: 1.5)
                    .frame(width: 22, height: 10)
                Text(pullArmed ? "松开刷新" : "下拉刷新")
                    .font(.caption)
                    .foregroundStyle(Color.weakText)
            }
            .opacity(min(1, (headerOffset - 40) / 60))
            .padding(.top, 8)
        }
    }

    /// 顶栏偏移：第一次取到的值当基线（静止位置），之后都算相对值。
    /// 下拉过 90pt armed，松手回到 15pt 内触发刷新。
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

    /// 滚到底加载下一页（TASK-016）。
    private var loadMoreRow: some View {
        HStack {
            Spacer()
            ProgressView()
            Spacer()
        }
        .padding(.vertical, 12)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .task {
            await store.loadMore()
        }
    }

    // MARK: - 顶栏 / 问候区（Main 稿）

    /// 左 设置圆钮（36，蓝色笑脸）/「全部」胶囊 / 中间海鸥 / 右 写信玻璃圆钮（36）。
    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                showSettings = true
            } label: {
                SmileBadge(size: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")

            inboxFilterMenu

            // 海鸥（Main 稿：两只淡色小海鸥在顶栏中间的空白里）。
            SeagullSkyView()
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .accessibilityHidden(true)

            Button {
                showCompose = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.v2Ink)
                    .frame(width: 36, height: 36)
                    .adaptiveGlass(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("写信")
        }
        .padding(.horizontal, 24)
    }

    /// 「全部」胶囊的样子（Main / Search 稿）：28 高、--chip 底、信封图标 + 文字 + 下箭头。
    private var accountChipLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "envelope")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.v2Ink2)
            Text(chipTitle)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.v2Ink)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.v2Ink2)
        }
        .padding(.leading, 10)
        .padding(.trailing, 9)
        .frame(height: 28)
        .background(Color.v2Chip, in: Capsule())
        .contentShape(Capsule())
    }

    private var chipTitle: String {
        selectedFilter == .all ? selectedAccountLabel : "\(selectedAccountLabel) · \(selectedFilter.title)"
    }

    /// 收件箱「全部」胶囊菜单（HARK-NOTES 第 1 条）：上 账号 / 中 分类筛选 /
    /// 最下单独一组「全部标为已读」（有未读才可点）。
    private var inboxFilterMenu: some View {
        Menu {
            Section("账号") {
                accountPicker
            }
            Section("分类") {
                Picker("分类", selection: $selectedFilter) {
                    ForEach(InboxFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
            }
            Section {
                Button {
                    markAllRead()
                } label: {
                    Label("全部标为已读", systemImage: "envelope.open")
                }
                .disabled(visibleUnreadMessages.isEmpty || isMarkingAllRead)
            }
        } label: {
            accountChipLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel("账号与分类：\(chipTitle)")
    }

    /// 搜索页的账号胶囊（TASK-029）：只有账号，和收件箱共用 selectedAccountId。
    private var searchAccountMenu: some View {
        Menu {
            accountPicker
        } label: {
            accountChipLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel("账号：\(selectedAccountLabel)")
    }

    private var accountPicker: some View {
        Picker("账号", selection: $selectedAccountId) {
            Text("全部").tag(nil as UUID?)
            ForEach(store.displayAccounts) { account in
                Text(shortName(for: account)).tag(account.id as UUID?)
            }
        }
    }

    /// 当前选中的账号在胶囊里显示的名字。
    private var selectedAccountLabel: String {
        guard let id = selectedAccountId,
              let account = store.displayAccounts.first(where: { $0.id == id }) else {
            return "全部"
        }
        return shortName(for: account)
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

    /// 问候两行（Main 稿）：14.5 号、行高 1.5、--ink2；名字和数字 --ink 中粗；
    /// 名字前一个蓝色小圆点，来信数前是第一封未读来信的头像色，
    /// 待读数前是三封未读订阅的头像色叠点。
    /// 演示模式用稿子里的虚构名字「阿远」，不用真名。
    private var greeting: some View {
        let unreadPersonal = personalMessages.filter { !$0.isRead }
        let unreadSubs = subscriptionMessages.filter { !$0.isRead }
        let name = demoMode ? "阿远" : displayName
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                Text("\(greetingWord)，")
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color(red: 207 / 255, green: 230 / 255, blue: 250 / 255),
                                Color(red: 125 / 255, green: 176 / 255, blue: 230 / 255),
                                Color(red: 94 / 255, green: 148 / 255, blue: 214 / 255),
                            ],
                            center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 12
                        )
                    )
                    .frame(width: 17, height: 17)
                    .padding(.horizontal, 2)
                Text(name)
                    .fontWeight(.medium)
                    .foregroundStyle(Color.v2Ink)
                Text("。")
            }
            HStack(spacing: 4) {
                Text("你有")
                miniDots(for: unreadPersonal)
                Text("\(unreadPersonal.count)")
                    .fontWeight(.medium)
                    .foregroundStyle(Color.v2Ink)
                Text("封来信 和")
                miniDots(for: unreadSubs)
                Text("\(unreadSubs.count)")
                    .fontWeight(.medium)
                    .foregroundStyle(Color.v2Ink)
                Text("封待读。")
            }
        }
        .font(.system(size: 14.5))
        .foregroundStyle(Color.v2Ink2)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .padding(.horizontal, 24)
    }

    /// 问候里的小色点：最多 3 个，17 圆、错开叠放；没有未读时一个淡灰点。
    private func miniDots(for messages: [MailMessage]) -> some View {
        HStack(spacing: -5) {
            if messages.isEmpty {
                Circle().fill(Color.v2Chip).frame(width: 17, height: 17)
            }
            ForEach(Array(messages.prefix(3)), id: \.id) { message in
                Circle()
                    .fill(avatarColor(for: message))
                    .frame(width: 17, height: 17)
                    .overlay(Circle().stroke(Color.v2Background, lineWidth: 1.5))
            }
        }
        .padding(.leading, 2)
    }

    private func avatarColor(for message: MailMessage) -> Color {
        if demoMode, let color = DemoAvatarPalette.colors[message.senderName] { return color }
        return SenderAvatarView.color(for: message.senderAddress)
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

    // MARK: - 列表行

    /// 分组标题（Main 稿 .sec）：12.5 号弱化灰，「来信 2」数字常规字重、间隔 5。
    private func sectionTitleRow(_ title: String, count: Int?, top: CGFloat, trailing: String? = nil) -> some View {
        HStack(spacing: 5) {
            Text(title)
            if let count {
                Text("\(count)")
            }
            if let trailing {
                Text(trailing)
                    .font(.system(size: 12))
                    .padding(.leading, 4)
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Color.weakText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets(top: top, leading: 24, bottom: 2, trailing: 24))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private enum RowSwipe {
        case inbox
        case deferred
        /// 已处理 Tab：左滑是「取消完成」，不是「完成」（TASK-026）。
        case done
        /// 搜索 Tab 里的服务器补查结果（TASK-048）：只点开看详情。
        case search
    }

    private func messageRow(_ message: MailMessage, index: Int) -> some View {
        Button {
            selectedMessage = message
        } label: {
            rowContent(message)
                .matchedTransitionSource(id: message.id, in: zoomNamespace)
        }
        .buttonStyle(PressFadeButtonStyle())
        // 长按菜单（TASK-055，TASK-059 抽成共用）：见 rowContextMenu。
        .contextMenu {
            rowContextMenu(for: message, swipeStyle: .inbox)
        }
        .listRowInsets(EdgeInsets(top: 9, leading: 24, bottom: 9, trailing: 24))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        // 左滑三键（Swipe 稿）：星标 #D9A441 / 稍后 #6E9A82 / 删除 #CF3F39，
        // 不允许全滑触发。先声明的最靠右边缘，视觉上从左到右是 星标 / 稍后 / 删除。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deleteMessage(message)
            } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.v2SwipeDelete)
            Button {
                showDeferOptions(for: message)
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
        // 入场动画（TASK-019）：开屏退场后按行号错开 0.03 秒，最多排到第 12 行。
        .rowEntrance(appeared: entranceAppeared, index: index)
    }

    /// 长按菜单（TASK-055 写在 messageRow 里，TASK-059 抽成共用）：
    /// 收件箱主列表行和稍后/星标/已处理 Tab 的行同一套，全部复用现有方法。
    /// 搜索补查结果（.search）只给只读项：复制地址，未读的再给「标为已读」。
    /// 已处理 Tab 的行不给「稍后」（见 TASK-059 汇报）。
    @ViewBuilder
    private func rowContextMenu(for message: MailMessage, swipeStyle: RowSwipe) -> some View {
        Button {
            copySenderAddress(message)
        } label: {
            Label("复制发件人地址", systemImage: "doc.on.doc")
        }
        if swipeStyle == .search {
            if !message.isRead {
                Button {
                    toggleRead(message)
                } label: {
                    Label("标为已读", systemImage: "envelope.open")
                }
            }
        } else {
            Button {
                toggleRead(message)
            } label: {
                Label(message.isRead ? "标为未读" : "标为已读",
                      systemImage: message.isRead ? "envelope" : "envelope.open")
            }
            Button {
                toggleStar(message)
            } label: {
                Label(message.isStarred ? "取消星标" : "星标",
                      systemImage: message.isStarred ? "star.slash" : "star")
            }
            if swipeStyle != .done {
                Button {
                    showDeferOptions(for: message, haptic: .medium)
                } label: {
                    Label("稍后", systemImage: "clock")
                }
            }
            Button(role: .destructive) {
                deleteMessage(message)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    /// 一行邮件（Main 稿 .row）：26 圆头像、发件人 14 半粗、可选小标签 11.5、
    /// 日期 12 弱化灰；主题 14 --ink2，未读时加粗变深（.row.un .sj）。
    /// v2 起没有摘要行、没有未读圆点。搜索结果（highlight 非空）主题用 --ink，
    /// 正文命中时多一行 12.5 弱化灰片段（Search 稿 .sn）。
    private func rowContent(_ message: MailMessage, highlight: String? = nil, tag: String? = nil) -> some View {
        // 发件人名：为空时用地址兜底（同一行内，不另加地址行，TASK-055）。
        let senderDisplayName = message.senderName.isEmpty
            ? message.senderAddress : message.senderName
        let isSearch = !(highlight ?? "").isEmpty
        let excerpt = isSearch ? Self.searchExcerpt(for: message, query: highlight ?? "") : nil
        let emphasize = !message.isRead && !isSearch
        return HStack(alignment: isSearch ? .top : .center, spacing: 12) {
            SenderAvatarView(email: message.senderAddress, name: message.senderName, size: 26)
                .padding(.top, isSearch ? 1 : 0)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Self.highlighted(senderDisplayName, query: highlight)
                        .font(.system(size: 14))
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.v2Ink)
                        .lineLimit(1)
                    if let tag {
                        Text(tag)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.weakText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(Self.timeText(for: message.date))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                }
                // 主题为空显示「（无主题）」占位，占位不参与高亮。
                Self.highlighted(
                    message.subject.isEmpty ? "（无主题）" : message.subject,
                    query: message.subject.isEmpty ? nil : highlight
                )
                .font(.system(size: 14))
                .fontWeight(emphasize ? .semibold : .regular)
                .foregroundStyle(emphasize || isSearch ? Color.v2Ink : Color.v2Ink2)
                .lineLimit(1)
                if let excerpt {
                    Self.highlighted(excerpt, query: highlight)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.weakText)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// 命中高亮（TASK-050，v2 Search 稿 mark）：命中词只用蓝色（--accent）
    /// 加粗，不加底色。匹配规则和 matchesSearch 同款：中文包含、英文不区分大小写。
    private static func highlighted(_ text: String, query: String?) -> Text {
        guard let query, !query.isEmpty else { return Text(text) }
        var result = Text("")
        var rest = text[...]
        while let range = rest.range(
            of: query, options: [.caseInsensitive], locale: .current
        ) {
            result = result + Text(String(rest[..<range.lowerBound]))
            result = result + Text(String(rest[range]))
                .foregroundStyle(Color.searchHighlight)
                .fontWeight(.bold)
            rest = rest[range.upperBound...]
        }
        return result + Text(String(rest))
    }

    private static func timeText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "HH:mm" : "MM-dd"
        return formatter.string(from: date)
    }

    /// 完成 = 标已读 + 记进已处理 Tab + 后台归档到服务器（TASK-008）。
    private func markDone(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.completeMessage(message)
    }

    /// 取消完成（TASK-026）：已处理 Tab 里本地完成的邮件回收件箱。
    private func cancelDone(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.cancelDone(message)
    }

    /// 稍后：打开时间选择（TASK-025），选完才写缓存。
    private func showDeferOptions(for message: MailMessage, haptic: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: haptic).impactOccurred()
        pendingDeferMessage = message
        showDeferSheet = true
    }

    /// 稍后到指定时间：写缓存 + 提示条「已稍后至 X · 撤销」5 秒内可撤销。
    private func deferMessage(_ message: MailMessage, until: Date) {
        store.deferMessage(message, until: until)
        snoozeToast = (message, until)
        Task {
            try? await Task.sleep(for: .seconds(5))
            if snoozeToast?.message.id == message.id { snoozeToast = nil }
        }
    }

    /// 星标切换（TASK-014）。
    private func toggleStar(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.toggleStar(message)
    }

    /// 复制发件人地址（TASK-055）。
    private func copySenderAddress(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        UIPasteboard.general.string = message.senderAddress
    }

    /// 已读/未读切换（TASK-055）。
    private func toggleRead(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if message.isRead { store.markUnread(message) } else { store.markRead(message) }
    }

    /// 删除（TASK-014）：本地先移出 + 提示条撤销 5 秒，超时后才提交服务器。
    private func deleteMessage(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.deleteMessage(message)
    }

    /// 全部标为已读（TASK-053，v2 移进「全部」胶囊菜单）：只标当前列表可见的未读
    /// （账号 / 分类筛选已叠加），逐封走现有 `markRead`（内存 + 缓存立即改，
    /// 服务器同步失败进待同步队列）。标完底栏角标随之归零，轻触反馈 +
    /// 底部「已全部标为已读 · 撤销」提示条，5 秒内可撤销（逐封 markUnread）。
    private func markAllRead() {
        let targets = visibleUnreadMessages
        guard !targets.isEmpty, !isMarkingAllRead else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isMarkingAllRead = true
        Task {
            for message in targets {
                store.markRead(message)
                await Task.yield()
            }
            isMarkingAllRead = false
            markAllReadUndo = targets
            let ids = targets.map(\.id)
            try? await Task.sleep(for: .seconds(5))
            if markAllReadUndo?.map(\.id) == ids { markAllReadUndo = nil }
        }
    }

    /// 撤销全部标为已读：把刚标掉的那批逐封标回未读。
    private func undoMarkAllRead() {
        guard let targets = markAllReadUndo else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        for message in targets {
            if let current = store.messages.first(where: { $0.id == message.id }), current.isRead {
                store.markUnread(current)
            }
        }
        markAllReadUndo = nil
    }

    // MARK: - 底部提示条（Swipe 稿）

    /// 提示条身份：变了才做进出场动画。
    private var toastIdentity: String {
        if let pending = store.pendingDeletion { return "delete-\(pending.id)" }
        if let error = store.deleteError { return "de-\(error)" }
        if let error = store.archiveError { return "ae-\(error)" }
        if let error = store.flagError { return "fe-\(error)" }
        if let toast = snoozeToast { return "snooze-\(toast.message.id)" }
        if markAllReadUndo != nil { return "markall" }
        return ""
    }

    /// 底部提示条：删除后 5 秒内「已删除 · 撤销」；稍后「已稍后至 明早 8:00 · 撤销」；
    /// 全部标为已读「已全部标为已读 · 撤销」；服务器提交失败时显示轻提示。
    /// 浮在底栏上方（Swipe 稿 bottom 92）。
    @ViewBuilder
    private var toastLayer: some View {
        if store.pendingDeletion != nil {
            V2UndoToast(icon: "trash", iconColor: .v2SwipeDelete, text: "已删除") {
                store.undoDelete()
            }
        } else if let error = store.deleteError {
            V2UndoToast(icon: "exclamationmark.circle", iconColor: .weakText, text: error)
        } else if let error = store.archiveError {
            // 归档失败（TASK-008）：完成已回滚，只标了已读。
            V2UndoToast(icon: "exclamationmark.circle", iconColor: .weakText, text: error)
        } else if let error = store.flagError {
            // 已读 / 星标同步失败（TASK-022）。
            V2UndoToast(icon: "exclamationmark.circle", iconColor: .weakText, text: error)
        } else if let toast = snoozeToast {
            V2UndoToast(icon: "clock", text: "已稍后至 \(Self.snoozeText(for: toast.until))") {
                store.cancelDefer(toast.message)
                snoozeToast = nil
            }
        } else if let targets = markAllReadUndo {
            V2UndoToast(icon: "envelope.open", iconColor: .v2Accent, text: "已全部标为已读（\(targets.count) 封）") {
                undoMarkAllRead()
            }
        }
    }

    /// 稍后时间中文显示（Swipe 稿「明早 8:00」）：今晚 / 今天 / 明早 / 明天 / 周X / M 月 d 日 + H:mm。
    static func snoozeText(for date: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "H:mm"
        let time = formatter.string(from: date)
        let hour = calendar.component(.hour, from: date)
        if calendar.isDateInToday(date) { return hour >= 18 ? "今晚 \(time)" : "今天 \(time)" }
        if calendar.isDateInTomorrow(date) { return hour < 12 ? "明早 \(time)" : "明天 \(time)" }
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        if let nextWeek = calendar.date(byAdding: .day, value: 7, to: Date()), date < nextWeek {
            return "\(weekdays[calendar.component(.weekday, from: date) - 1]) \(time)"
        }
        formatter.dateFormat = "M 月 d 日 H:mm"
        return formatter.string(from: date)
    }

    // MARK: - 其他 Tab

    /// 稍后 / 星标 / 已处理：标题 20 粗（Search 稿 h1 同款）+ 同一套行。
    private func simpleList(
        title: String, messages: [MailMessage],
        emptyIcon: String, emptyTitle: String, emptySubtitle: String,
        swipeStyle: RowSwipe
    ) -> some View {
        List {
            pageTitleRow(title)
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

    private func pageTitleRow(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Color.v2Ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 6, trailing: 24))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    private func simpleRow(
        _ message: MailMessage, index: Int, swipeStyle: RowSwipe, highlight: String? = nil
    ) -> some View {
        // 稍后 Tab 的行带小标签「稍后回来 · 时间」（SPEC / Main 稿 .tag）。
        let tag: String? = {
            guard swipeStyle == .deferred, let until = message.snoozedUntil else { return nil }
            return "稍后回来 · \(Self.snoozeText(for: until))"
        }()
        return Button {
            selectedMessage = message
        } label: {
            rowContent(message, highlight: highlight, tag: tag)
                .matchedTransitionSource(id: message.id, in: zoomNamespace)
        }
        .buttonStyle(PressFadeButtonStyle())
        // 长按菜单（TASK-059）：和收件箱主列表行同一套。
        .contextMenu {
            rowContextMenu(for: message, swipeStyle: swipeStyle)
        }
        .listRowInsets(EdgeInsets(top: 9, leading: 24, bottom: 9, trailing: 24))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        // 左滑三键（TASK-014）：星标 / 稍后（稍后 Tab 里是取消稍后）/ 删除。
        // TASK-048：服务器补查结果（.search）不给左滑，只点开看详情。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if swipeStyle != .search {
                Button {
                    deleteMessage(message)
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .tint(.v2SwipeDelete)
                if swipeStyle == .deferred {
                    Button {
                        store.cancelDefer(message)
                    } label: {
                        Label("取消稍后", systemImage: "clock.badge.xmark")
                    }
                    .tint(.laterGreen)
                } else {
                    Button {
                        showDeferOptions(for: message)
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
        }
        .swipeActions(edge: .leading, allowsFullSwipe: false) {
            if swipeStyle == .done {
                // 已处理 Tab：本地完成的邮件（演示/示例，没有 imapUID）可以取消完成。
                if message.imapUID == nil {
                    Button {
                        cancelDone(message)
                    } label: {
                        Label("取消完成", systemImage: "checkmark.circle.badge.xmark")
                    }
                    .tint(.doneGray)
                }
            } else if swipeStyle != .search {
                Button {
                    markDone(message)
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .tint(.doneGray)
            }
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        .rowEntrance(appeared: entranceAppeared, index: index)
    }

    /// 搜索 Tab（Search 稿）：标题「搜索」+ 账号胶囊；结果分「本地 N」和
    /// 「服务器 N · 还在查找…」两段，命中词蓝色加粗、正文命中给片段。
    /// 搜索框是 Tab(role: .search) 的系统搜索框，iOS 26 放在底部，旁边是
    /// 系统的圆形取消按钮（稿子同款）。本地结果少于 5 封时向服务器补查（TASK-048）。
    private var searchList: some View {
        List {
            HStack(spacing: 12) {
                Text("搜索")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.v2Ink)
                searchAccountMenu
                Spacer()
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 6, trailing: 24))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            if searchQuery.isEmpty {
                EmptyStateView(
                    icon: "magnifyingglass", title: "搜索邮件",
                    subtitle: "输入主题、发件人或正文关键词；本地没有时会再向服务器查找"
                )
            } else if localSearchResults.isEmpty && serverSearchResults.isEmpty && !isServerSearching {
                EmptyStateView(
                    icon: "magnifyingglass", title: "没有找到相关邮件",
                    subtitle: "换个关键词试试，或下拉收件箱同步更多邮件"
                )
            } else {
                sectionTitleRow("本地", count: localSearchResults.count, top: 10)
                ForEach(Array(localSearchResults.enumerated()), id: \.element.id) { index, message in
                    simpleRow(message, index: index, swipeStyle: .inbox, highlight: searchQuery)
                }
                if isServerSearching || !serverSearchResults.isEmpty {
                    sectionTitleRow(
                        "服务器", count: serverSearchResults.count, top: 22,
                        trailing: isServerSearching ? "· 还在查找…" : nil
                    )
                    ForEach(Array(serverSearchResults.enumerated()), id: \.element.id) { index, message in
                        // 服务器补查到的还没进本地列表：不给左滑操作（TASK-048）。
                        simpleRow(message, index: index, swipeStyle: .search, highlight: searchQuery)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .searchable(text: $searchText, prompt: "搜索主题、发件人、正文")
        .onChange(of: searchText) { _, newValue in
            debounceSearchText(newValue)
        }
        .onChange(of: debouncedSearchText) { _, _ in
            triggerServerSearch()
        }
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

/// 点按变淡（透明度 0.6，SPEC 设计令牌）的按钮样式（行点按反馈，TASK-046）。
private struct PressFadeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
