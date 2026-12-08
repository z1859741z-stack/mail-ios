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

    /// 入场动画开关（TASK-019）：由根视图的开屏状态控制，开屏退场时翻成
    /// true；默认 true，不传时保持原来的直接显示。
    var entranceAppeared: Bool = true

    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("displayName") private var displayName = "伊森"
    /// 演示模式（TASK-017）：开着时问候不用真名，顶栏账号筛显示虚构账号。
    @AppStorage("demoMode") private var demoMode = true
    @Namespace private var zoomNamespace

    @State private var selectedAccountId: UUID?
    /// 收件箱筛选（TASK-065，v2）：全部 / 来信 / 订阅；进顶栏
    /// 「全部」胶囊菜单，替代旧的人 / 通知 / 推广分段切换。
    @State private var inboxFilter: InboxFilter = .all
    @State private var selectedTab: MainTab = .inbox
    @State private var selectedMessage: MailMessage?
    @State private var showCompose = false
    @State private var showSettings = false
    /// 稍后时间选择：正在给哪封邮件选稍后（TASK-025）。
    @State private var pendingDeferMessage: MailMessage?
    @State private var showDeferSheet = false
    /// 稍后 toast：刚稍后的邮件 + 时间，5 秒内可撤销（TASK-025）。
    @State private var snoozeToast: (message: MailMessage, until: Date)?
    /// 全部标为已读撤销（TASK-065，v2）：刚标已读的那批邮件，5 秒内
    /// 点撤销可逐封标回未读；为空时不显示提示条。
    @State private var markAllReadUndo: [MailMessage]?
    /// 搜索框输入（TASK-011）：绑 .searchable；真正用来过滤的是
    /// 下面的防抖后文本，正在输入时不反复算结果。
    @State private var searchText = ""
    @State private var debouncedSearchText = ""
    @State private var searchDebounceTask: Task<Void, Never>?
    /// 服务器补查任务（TASK-048）：词一变就取消旧任务、清掉旧结果。
    @State private var serverSearchTask: Task<Void, Never>?
    /// 服务器补查进行中（TASK-048）：本地没结果时显示「正在服务器上查找…」。
    @State private var isServerSearching = false
    @State private var headerOffset: CGFloat = 0
    @State private var headerBaseline: CGFloat?
    @State private var pullArmed = false
    @State private var isRefreshing = false
    /// 全部标为已读进行中（TASK-053）：逐封标时按钮置灰防重入。
    @State private var isMarkingAllRead = false

    // MARK: - 派生数据

    /// 按顶栏账号筛过的邮件，日期倒序。
    private var accountMessages: [MailMessage] {
        store.messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .sorted { $0.date > $1.date }
    }

    /// 按筛选筛过的邮件（TASK-065，v2）：「全部」不过滤；「来信」
    /// 只留非订阅，「订阅」只留订阅。只影响列表显示，不动缓存和同步。
    private var visibleMessages: [MailMessage] {
        switch inboxFilter {
        case .all: return accountMessages
        case .personal: return accountMessages.filter { !$0.isSubscription }
        case .subscription: return accountMessages.filter(\.isSubscription)
        }
    }

    /// 来信：真人发的（非订阅）。稍后和已完成的邮件不在收件箱里（SPEC：
    /// 收件箱是「未完成、未稍后」的邮件），到点后才回来。
    private var personalMessages: [MailMessage] {
        sortInbox(visibleMessages.filter { !$0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted })
    }

    /// 订阅：通知/营销/Newsletter。稍后和已完成的同样不在收件箱里。
    private var subscriptionMessages: [MailMessage] {
        sortInbox(visibleMessages.filter { $0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted })
    }

    /// 收件箱排序（TASK-067，v2 Snooze 稿「到点回到收件箱顶部」）：
    /// 刚从稍后回来的排在各组最前面（按回来时间倒序），其余仍按
    /// 发信时间倒序；点开详情后标记清掉，顺序恢复。
    private func sortInbox(_ messages: [MailMessage]) -> [MailMessage] {
        messages.sorted {
            switch ($0.snoozedReturnedAt != nil, $1.snoozedReturnedAt != nil) {
            case (true, false): return true
            case (false, true): return false
            case (true, true):
                return ($0.snoozedReturnedAt ?? .distantPast) > ($1.snoozedReturnedAt ?? .distantPast)
            case (false, false): return $0.date > $1.date
            }
        }
    }

    private var unreadCount: Int {
        accountMessages.filter { !$0.isRead && $0.snoozedUntil == nil }.count
    }

    /// 问候第二行数字（TASK-065，v2 稿示例 2 / 4 的口径：未读来信 /
    /// 未读订阅；见汇报问 Hark）：来信组未读数、订阅组未读数。
    private var unreadPersonalCount: Int {
        personalMessages.filter { !$0.isRead }.count
    }

    private var unreadSubscriptionCount: Int {
        subscriptionMessages.filter { !$0.isRead }.count
    }

    /// 当前收件箱列表里可见的未读（TASK-053）：来信 + 订阅两组；
    /// 账号筛选、收件箱筛选两层都已叠加；已稍后/已完成的
    /// 本来就不在列表里，不会被误标。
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

    /// 已处理：点过「完成」的邮件（TASK-008：内存 + 缓存，杀进程还在；
    /// 服务器上已归档移出 INBOX）。按完成时间倒序（没完成时间就按发信时间）。
    private var doneMessages: [MailMessage] {
        accountMessages
            .filter(\.isCompleted)
            .sorted { ($0.doneAt ?? $0.date) > ($1.doneAt ?? $1.date) }
    }

    // MARK: - 搜索（TASK-011）

    /// 防抖后的搜索词（去首尾空白）；空表示没在搜。
    private var searchQuery: String {
        debouncedSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本地搜索结果：只在本地缓存（store.messages，SwiftData 的内存镜像）
    /// 里找，不触发任何 IMAP 拉取；日期倒序。匹配主题、发件人名/地址、
    /// 正文、摘要，中文按包含匹配，不区分大小写。
    /// 注意：正文只在打开过详情（已下载进缓存）的邮件上有，没打开过的
    /// 只靠主题/发件人/摘要命中；这是任务定的「只搜本地」范围。
    /// 账号筛选（TASK-029）：选了账号只留该账号的结果，选「全部」恢复全量；
    /// 与收件箱共用同一个 selectedAccountId。
    private var localSearchResults: [MailMessage] {
        let query = searchQuery
        guard !query.isEmpty else { return [] }
        return store.messages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter { Self.matchesSearch($0, query: query) }
            .sorted { $0.date > $1.date }
    }

    /// 搜索结果（TASK-048）：本地 + 服务器补查按 id 去重、按日期倒序合并。
    /// 服务器结果只在内存里（store.serverSearchMessages），不进缓存；
    /// 账号筛选在这里再筛一次（补查进行中用户可能换了账号）。
    private var searchResults: [MailMessage] {
        (localSearchResults + serverSearchResults).sorted { $0.date > $1.date }
    }

    /// 服务器补查结果（TASK-067，v2 Search 稿「服务器」一段）：
    /// 只含服务器来的、本地没有的，按日期倒序；本地结果里已有的
    /// 不重复出现。账号筛选和 searchResults 同款再筛一次。
    private var serverSearchResults: [MailMessage] {
        let localIds = Set(localSearchResults.map(\.id))
        return store.serverSearchMessages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter { !localIds.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    /// 服务器补查（TASK-048）：防抖后的词一变就触发；本地结果少于 5 封
    /// 才补查（阈值实现定，见任务汇报），演示模式 / 没真实账号不查。
    /// 旧任务取消、旧结果清掉；词变了回来的结果直接丢弃。
    /// 失败静默：只显示本地结果，不弹错、不卡搜索框。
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

    /// 一封邮件是否命中搜索词：主题 / 发件人名 / 发件地址 / 正文 /
    /// 摘要任一包含即命中。localizedCaseInsensitiveContains 对中文
    /// 就是包含匹配，同时不区分英文大小写。
    private static func matchesSearch(_ message: MailMessage, query: String) -> Bool {
        message.subject.localizedCaseInsensitiveContains(query)
            || message.senderName.localizedCaseInsensitiveContains(query)
            || message.senderAddress.localizedCaseInsensitiveContains(query)
            || message.body.localizedCaseInsensitiveContains(query)
            || message.snippet.localizedCaseInsensitiveContains(query)
    }

    /// 输入防抖（TASK-011）：每敲一个字都重算结果会卡，停 0.2 秒
    /// 没再输入才真正过滤；旧任务取消掉，只留最后一次。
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

    // MARK: - 主体

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("收件箱", systemImage: "envelope", value: MainTab.inbox) {
                tabRoot(background: inboxBackground, bottomFadeHeight: 130) { inboxList }
            }
            .badge(unreadCount)
            Tab("稍后", systemImage: "clock", value: .deferred) {
                tabRoot(background: backgroundGradient) {
                    simpleList(
                        title: "稍后", messages: deferredMessages,
                        emptyIcon: "clock", emptyTitle: "没有稍后的邮件",
                        emptySubtitle: "左滑一封邮件，选「稍后」，到点会回到收件箱",
                        swipeStyle: .deferred
                    )
                }
            }
            Tab("星标", systemImage: "star", value: .starred) {
                tabRoot(background: backgroundGradient) {
                    simpleList(
                        title: "星标", messages: starredMessages,
                        emptyIcon: "star", emptyTitle: "还没有星标邮件",
                        emptySubtitle: "左滑一封邮件，点「星标」就能在这里找到它",
                        swipeStyle: .inbox
                    )
                }
            }
            Tab("已处理", systemImage: "checkmark.square", value: .done) {
                tabRoot(background: backgroundGradient) {
                    simpleList(
                        title: "已处理", messages: doneMessages,
                        emptyIcon: "checkmark.square", emptyTitle: "还没有已处理的邮件",
                        emptySubtitle: "右滑一封邮件，点「完成」就归到这里",
                        swipeStyle: .done
                    )
                }
            }
            Tab(value: .search, role: .search) {
                // 搜索 Tab 背景和收件箱同款 v2 顶部三段渐变（TASK-067，
                // Search 稿和 Main 稿同款；065 的 inboxBackground 就是它）。
                tabRoot(background: inboxBackground, bottomFadeHeight: 130) { searchList }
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
        // 稍后弹层（TASK-067，v2 Snooze 稿）：浮起面板自带遮罩，
        // 用 .overlay 不用 .sheet（见 SnoozeSheet）。
        .overlay {
            if showDeferSheet, let message = pendingDeferMessage {
                SnoozeSheet(
                    message: message,
                    onPick: { picked, until in
                        deferMessage(picked, until: until)
                        showDeferSheet = false
                    },
                    onCancel: { showDeferSheet = false }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: showDeferSheet)
        // 点开详情就清掉「稍后回来」标记（TASK-067）：看过就不再标。
        .onChange(of: selectedMessage) { _, message in
            if let message, message.snoozedReturnedAt != nil {
                store.clearSnoozedReturned(message)
            }
        }
        .task {
            await store.fetchInbox()
        }
        // 回前台时检查到点的稍后（TASK-025）：不用等下次同步。
        // 回前台刷新（TASK-016）：60 秒内刚同步过就跳过，见 refreshIfNeeded。
        .onChange(of: scenePhase) { _, newValue in
            if newValue == .active {
                store.returnDueMessages()
                store.refreshIfNeeded()
            }
        }
        // 点通知进详情（TASK-018）：通知代理把邮件 id 写进 store，
        // 这里等邮件进列表后打开；冷启动点通知时同步还没跑完，
        // messages 变化时会再试一次。
        .onChange(of: store.pendingDeepLinkMessageId) { _, id in openDeepLink(id) }
        .onChange(of: store.messages) { _, _ in openDeepLink(store.pendingDeepLinkMessageId) }
        // 小组件点空白处进收件箱（TASK-027）：切回 Tab，再清掉。
        .onChange(of: store.pendingOpenInbox) { _, open in
            guard open else { return }
            selectedTab = .inbox
            store.pendingOpenInbox = false
        }
    }

    /// 点通知进详情（TASK-018）：邮件在列表里就切回收件箱 Tab 并打开详情；
    /// 还没进列表（同步没跑完）就先留着，等下次 messages 变化再试。
    private func openDeepLink(_ id: UUID?) {
        guard let id, let message = store.messages.first(where: { $0.id == id }) else { return }
        selectedTab = .inbox
        selectedMessage = message
        store.pendingDeepLinkMessageId = nil
    }

    /// 一个 Tab 的根：背景 + NavigationStack，详情用 zoom 过渡。
    /// 每个 Tab 各自一个 NavigationStack，点行进详情才不会串 Tab。
    /// 背景由调用方定：收件箱和搜索用 v2 顶部渐变（TASK-065/067），
    /// 其他 Tab 仍用光斑背景（各自任务按 v2 稿再改）。
    private func tabRoot<Content: View, Background: View>(
        background: Background,
        bottomFadeHeight: CGFloat? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        NavigationStack {
            ZStack {
                background
                content()
                // 底部渐隐遮罩（v2 稿，TASK-070）：盖在列表之上、
                // 浮动底栏之下，不拦截触摸；只给传了高度的 Tab。
                if let bottomFadeHeight {
                    BottomFadeView(height: bottomFadeHeight)
                }
            }
            .navigationDestination(item: $selectedMessage) { message in
                MessageDetailView(message: message, store: store)
                    .navigationTransition(.zoom(sourceID: message.id, in: zoomNamespace))
            }
        }
    }

    // MARK: - 背景

    /// 页面背景（TASK-008）：设计令牌的底色 + 4 个柔和径向光斑，
    /// 玻璃透出光斑。
    private var backgroundGradient: some View {
        ThemeBackgroundSpots()
    }

    /// 收件箱背景（TASK-065，v2 Main 稿）：顶部 #DDE2EB → #EEF0F5
    /// （15%）→ 白（38% 起到底），深色同款三段；无彩色光斑。
    /// 搜索 Tab 共用它（TASK-067，Search 稿和 Main 稿同款渐变）。
    private var inboxBackground: some View {
        LinearGradient(
            stops: [
                .init(color: Color.v2Top1, location: 0),
                .init(color: Color.v2Top2, location: 0.15),
                .init(color: Color.v2Background, location: 0.38),
                .init(color: Color.v2Background, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    // MARK: - 收件箱列表

    private var inboxList: some View {
        List {
            headerRow
            if !personalMessages.isEmpty {
                sectionTitleRow("来信", count: personalMessages.count, showMarkAllRead: true)
                ForEach(Array(personalMessages.enumerated()), id: \.element.id) { index, message in
                    messageRow(message, index: index)
                }
            }
            if !subscriptionMessages.isEmpty {
                // 没有来信组时（选了「订阅」或来信为空），「全部已读」挂在订阅行。
                sectionTitleRow("订阅", count: subscriptionMessages.count,
                                topPadding: personalMessages.isEmpty ? 16 : 20,
                                showMarkAllRead: personalMessages.isEmpty)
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
            } else if inboxFilter != .all,
                      personalMessages.isEmpty && subscriptionMessages.isEmpty {
                // 选了筛选但该组下没邮件（TASK-065，v2）：中文空状态。
                // 全部是已稍后/已完成的邮件时不在这里（仍按老样子不显示）。
                EmptyStateView(
                    icon: "tray", title: inboxFilter == .personal ? "来信里没有邮件" : "订阅里没有邮件",
                    subtitle: "换个筛选，或选「全部」看看"
                )
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .coordinateSpace(name: "InboxScroll")
        .onPreferenceChange(HeaderOffsetKey.self, perform: handleHeaderOffset)
        // R13：开屏退场后重取淡出基线。基线第一次取到的值可能来自开屏
        // 动画/布局未稳时的偏移，之后静止时 headerOpacity 也小于 1，
        // 整块头部看起来发淡；退场完成、布局稳了之后重取一次。
        .onChange(of: entranceAppeared) { _, appeared in
            if appeared { headerBaseline = nil }
        }
        .animation(.easeInOut(duration: 0.25), value: store.messages)
        .overlay(alignment: .top) {
            pullIndicator
        }
    }

    /// 顶栏 + 海鸥 + 问候区：是列表的第一行，随列表滚动。
    /// 海鸥只在顶栏上方的空白条里飞（R8：不压文字）。
    /// v2（TASK-065）：头里只剩顶栏和问候两行；分类筛选和
    /// 「全部标为已读」收进「全部」胶囊菜单，仅看未读、上次同步
    /// 按稿子去掉（上次同步挪到设置页账号行下，TASK-068）。
    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SeagullSkyView()
                .frame(height: 64)
            VStack(alignment: .leading, spacing: 14) {
                topBar
                greeting
            }
            // 顶栏 + 问候区入场（TASK-019）：开屏退场后 0.06 秒淡入上移。
            .entranceAppear(appeared: entranceAppeared, delay: 0.06)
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

    /// 滚到底加载下一页（TASK-016）：ProgressView 滚进视野就触发，
    /// loadMore 里有 1 秒防抖，不会一次拉多页。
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

    // MARK: - 顶栏 / 问候区

    /// 顶栏（TASK-065，v2 Main 稿）：左 设置蓝渐变笑脸圆钮、
    /// 「全部」胶囊菜单、右 写信玻璃圆钮；左右边距 24。
    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                showSettings = true
            } label: {
                SmileyFaceShape()
                    .stroke(Color.settingsFace, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .frame(width: 19, height: 19)
                    .frame(width: 36, height: 36)
                    .background {
                        Circle().fill(
                            RadialGradient(
                                colors: [Color.settingsGradientTop, Color.settingsGradientMid, Color.settingsGradientBottom],
                                center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 36
                            )
                        )
                    }
                    .shadow(color: Color(red: 80 / 255, green: 130 / 255, blue: 200 / 255, opacity: 0.35), radius: 10, x: 0, y: 2)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")

            inboxFilterMenu

            Spacer()

            Button {
                showCompose = true
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 36, height: 36)
                    .adaptiveGlass(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("写信")
        }
        .padding(.horizontal, 24)
    }

    /// 笑脸（v2 设置圆钮里的图标，按 Main 稿的 SVG 路径画，24×24）。
    private struct SmileyFaceShape: Shape {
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

    /// 收件箱「全部」胶囊菜单（R15，第 10 版重写；HARK-NOTES 第 1 条）。
    /// 第 9 版真机只显示账号 Picker 的两项（✓全部 / QQ），「分类」组和
    /// 「全部标为已读」都没出来：菜单内容是 Section + Picker 的组合，
    /// 搜索 Tab 和收件箱共用一个函数、靠 `if showInboxSections` 分支加组，
    /// iOS 26 真机上 Picker 撑起了整个菜单，后面的组被吞掉。
    /// 现在：① 不用 Picker，账号 / 分类都改成 Toggle（菜单里原生打勾）；
    /// ② 「全部标为已读」放在最上面单独一组，不在任何 if 分支里，
    /// 无未读时置灰不隐藏；③ 收件箱和搜索各用各的菜单，没有分支开关。
    private var inboxFilterMenu: some View {
        Menu {
            Section {
                Button {
                    markAllRead()
                } label: {
                    Label("全部标为已读", systemImage: "envelope.open")
                }
                .disabled(visibleUnreadMessages.isEmpty || isMarkingAllRead)
            }
            Section("账号") {
                accountToggles
            }
            Section("分类") {
                ForEach(InboxFilter.allCases) { filter in
                    Toggle(filter.title, isOn: Binding(
                        get: { inboxFilter == filter },
                        set: { if $0 { inboxFilter = filter } }
                    ))
                }
            }
        } label: {
            accountChipLabel
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("账号与分类：\(selectedAccountLabel)")
    }

    /// 搜索 Tab 的账号胶囊（TASK-029）：只有账号组，和收件箱共用
    /// selectedAccountId；只筛搜索结果，不触发 IMAP 拉取。
    private var searchAccountMenu: some View {
        Menu {
            Section("账号") {
                accountToggles
            }
        } label: {
            accountChipLabel
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel("账号：\(selectedAccountLabel)")
    }

    /// 账号选择（R15：Toggle 代替 Picker，选中的打勾）：全部 + 各账号。
    @ViewBuilder
    private var accountToggles: some View {
        Toggle("全部", isOn: Binding(
            get: { selectedAccountId == nil },
            set: { if $0 { selectedAccountId = nil } }
        ))
        ForEach(store.displayAccounts) { account in
            Toggle(shortName(for: account), isOn: Binding(
                get: { selectedAccountId == account.id },
                set: { if $0 { selectedAccountId = account.id } }
            ))
        }
    }

    /// 账号胶囊外观（TASK-014，R9）：顶栏只放一个胶囊，不平铺各账号。
    private var accountChipLabel: some View {
        HStack(spacing: 5) {
            Image(systemName: "envelope")
                .font(.system(size: 16))
                .foregroundStyle(Color.readTitle)
            Text(selectedAccountLabel)
                .font(.system(size: 12.5, weight: .medium))
            Image(systemName: "chevron.down")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.readTitle)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            Capsule().fill(Color.chipBackground)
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

    /// 问候区（TASK-065，v2 Main 稿）：两行，14.5pt，行距 5。
    /// 第一行：时段问候 + 蓝渐变小圆点 + 名字（演示模式用虚构名
    /// 阿远，真名不进演示数据）；第二行：你有 [粉点] N 封来信
    /// 和 [绿橙蓝三点] M 封待读，数字是未读来信 / 未读订阅数。
    private var greeting: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("\(greetingWord)，")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.readTitle)
                blueGradientDot
                Text("\(greetingName)。")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(Color.primaryText)
            }
            HStack(spacing: 4) {
                Text("你有")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.readTitle)
                dot(Color.greetingDotPink)
                    .padding(.leading, 2)
                Text("\(unreadPersonalCount)")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(Color.primaryText)
                Text("封来信 和")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.readTitle)
                HStack(spacing: -5) {
                    dot(Color.greetingDotGreen)
                    dot(Color.greetingDotOrange)
                    dot(Color.greetingDotBlue)
                }
                .padding(.trailing, 20)
                Text("\(unreadSubscriptionCount)")
                    .font(.system(size: 14.5, weight: .medium))
                    .foregroundStyle(Color.primaryText)
                Text("封待读。")
                    .font(.system(size: 14.5))
                    .foregroundStyle(Color.readTitle)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 6)
    }

    /// 问候用的名字：演示模式用虚构名阿远（稿子里的人名只用于
    /// 演示数据），真机真账号时用用户自己设的显示名。
    private var greetingName: String {
        demoMode ? "阿远" : displayName
    }

    /// 问候区小色点（Main 稿 .mini）：17 圆。
    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 17, height: 17)
    }

    /// 问候区蓝渐变小圆点（Main 稿第一行名字前的点，和设置圆钮同款渐变）。
    private var blueGradientDot: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [Color.settingsGradientTop, Color.settingsGradientMid, Color.settingsGradientBottom],
                    center: .init(x: 0.35, y: 0.3), startRadius: 0, endRadius: 17
                )
            )
            .frame(width: 17, height: 17)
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

    /// 分组标题（TASK-065，v2 Main 稿 .sec）：12.5 弱化灰，
    /// 左右 24，下 2；数字与标题隔 5pt，同字重。
    /// TASK-067：搜索「服务器」一段在查时后面跟「· 还在查找…」
    /// 后缀；收件箱两组和搜索两段共用。
    /// TASK-070：上边距按稿——第一组 16、收件箱第二组（订阅）20、
    /// 搜索服务器组 22；后缀 12pt、与数字隔 4pt。
    /// showMarkAllRead（R15，伊森要的，覆盖设计稿）：「来信 N」行右边一个
    /// 弱化灰小字「全部已读」，点后同 markAllRead（带撤销提示条）；
    /// 当前列表无未读时隐藏。
    private func sectionTitleRow(_ title: String, count: Int, suffix: String? = nil, topPadding: CGFloat = 16, showMarkAllRead: Bool = false) -> some View {
        HStack(spacing: 5) {
            Text(title)
            Text("\(count)")
            if let suffix {
                Text(suffix)
                    .font(.system(size: 12))
                    .padding(.leading, -1)
            }
            Spacer(minLength: 8)
            if showMarkAllRead && !visibleUnreadMessages.isEmpty {
                Button {
                    markAllRead()
                } label: {
                    Text("全部已读")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                        .padding(.vertical, 4)
                        .padding(.leading, 8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(isMarkingAllRead)
                .accessibilityLabel("全部标为已读")
            }
        }
        .font(.system(size: 12.5))
        .foregroundStyle(Color.weakText)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, topPadding)
        .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 2, trailing: 24))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private enum RowSwipe {
        case inbox
        case deferred
        /// 已处理 Tab：左滑是「取消完成」，不是「完成」（TASK-026）。
        case done
        /// 搜索 Tab 里的服务器补查结果（TASK-048）：还没进本地列表，
        /// 左滑/右滑都不给，只点开看详情。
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
        // 左滑三键（TASK-014，SPEC）：星标 / 稍后 / 删除，不允许全滑触发。
        // 声明顺序：先声明的最靠右边缘（Apple 文档），
        // 这样视觉上从左到右是 星标 / 稍后 / 删除。
        // 底色按 v2 Swipe 稿（星标 #D9A441 / 稍后 #6E9A82 / 删除 #CF3F39，
        // 见 Theme 令牌）；左滑按钮文字颜色是系统定的，稿子里星标/稍后
        // 的深色字在 swipeActions 里画不出来，见汇报。
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button {
                deleteMessage(message)
            } label: {
                Label("删除", systemImage: "trash")
            }
            .tint(.deleteRed)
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
    /// 收件箱主列表行和稍后/星标/已处理 Tab 的行同一套，全部复用现有
    /// 方法；不挡左滑/右滑，不破坏点按缩放和入场动画、底栏收起。
    /// 搜索补查结果（.search）只给只读项：复制地址，未读的再给「标为已读」
    /// （markRead 认 serverSearchMessages；markUnread 不认，已读的就不给
    /// 切换，点了也没用）。已处理 Tab 的行不给「稍后」：store.deferMessage
    /// 不清 isCompleted，deferredMessages 的筛选也不排除已完成，给了会让
    /// 同一封同时出现在「稍后」和「已处理」两个 Tab，到点回来也还是已完成；
    /// 要给就得改 store（稍后时清完成标记），等 Hark 定。
    /// 触觉沿用 TASK-055 的分档（复制/已读切换/星标轻，稍后/删除中），
    /// 都在各 helper 里，不在这里另写。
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

    /// 列表行内容（TASK-065，v2 Main 稿 .row）：头像 26 圆，
    /// 发件人名 14 半粗、日期 12 弱化灰、主题 14（已读次要色、
    /// 未读主色半粗）；没有摘要行，没有未读圆点（未读只看主题）。
    /// TASK-067：`showSnippet` 只给搜索行用（Search 稿有 12.5 弱化灰
    /// 的片段行，带高亮）；刚从稍后回来的行在发件人名后 inline
    /// 「稍后回来」（Main 稿 .tag：11.5 弱化灰，TASK-070 对稿统一）。
    private func rowContent(_ message: MailMessage, highlight: String? = nil, showSnippet: Bool = false) -> some View {
        // 发件人名：为空时用地址兜底（同一行内，不另加地址行，TASK-055）。
        let senderDisplayName = message.senderName.isEmpty
            ? message.senderAddress : message.senderName
        // 搜索行头像顶对齐（Search 稿 .row：有片段行时头像顶对齐、
        // margin-top 1）；收件箱行默认居中。
        return HStack(alignment: showSnippet ? .top : .center, spacing: 12) {
            SenderAvatarView(email: message.senderAddress, name: message.senderName, size: 26)
                .padding(.top, showSnippet ? 1 : 0)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Self.highlighted(senderDisplayName, query: highlight)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primaryText)
                        .lineLimit(1)
                    // 刚从稍后回来的邮件（TASK-067，v2 Main 稿 .tag）：
                    // 发件人名后 inline「稍后回来」，11.5 弱化灰；
                    // 点开详情后标记清掉，不再显示。
                    if message.snoozedReturnedAt != nil {
                        Text("稍后回来")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color.weakText)
                    }
                    Spacer()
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
                    .fontWeight(message.isRead ? .regular : .semibold)
                    .foregroundStyle(message.isRead ? Color.readTitle : Color.primaryText)
                    .lineLimit(1)
                // 摘要行：只在搜索行显示（TASK-067，Search 稿 .sn：
                // 12.5 弱化灰）；没摘要不留空行。搜索结果里摘要也参与
                // 高亮（TASK-050），正文命中只在摘要里标。
                if showSnippet, !message.snippet.isEmpty {
                    Self.highlighted(message.snippet, query: highlight)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.weakText)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 命中高亮（TASK-050）：把 text 里所有命中 query 的地方标成
    /// 强调色 + 半粗，没命中原样返回。匹配规则和 matchesSearch 同款：
    /// 中文包含、英文不区分大小写（localizedCaseInsensitiveContains
    /// 的等价写法）。只高亮发件人、主题、摘要三处：命中正文的只在
    /// 摘要里标（摘要本就是正文的头一段）。用 Text 拼接，不用
    /// AttributedString（各行字号不同，拼接不改字号）；query 为空
    /// 时原样返回，不影响其他 Tab。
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

    /// 完成 = 标已读 + 记进已处理 Tab + 后台归档到服务器
    /// （TASK-008：归档失败只标已读，见 store.completeMessage）。
    /// 已完成的邮件不再留在「稍后」里。
    private func markDone(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.completeMessage(message)
    }

    /// 取消完成（TASK-026）：已处理 Tab 里本地完成的邮件回收件箱，
    /// 只对演示/示例邮件有效，见 store.cancelDone。
    private func cancelDone(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.cancelDone(message)
    }

    /// 稍后：打开时间选择（TASK-025），选完才写缓存。
    /// 触觉默认轻（左滑）；长按菜单里传 .medium（TASK-055）。
    private func showDeferOptions(for message: MailMessage, haptic: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: haptic).impactOccurred()
        pendingDeferMessage = message
        showDeferSheet = true
    }

    /// 稍后到指定时间：写缓存 + toast「已稍后至 X」5 秒内可撤销。
    private func deferMessage(_ message: MailMessage, until: Date) {
        store.deferMessage(message, until: until)
        snoozeToast = (message, until)
        Task {
            try? await Task.sleep(for: .seconds(5))
            if snoozeToast?.message.id == message.id { snoozeToast = nil }
        }
    }

    /// 星标切换（TASK-014）：内存 + 缓存，星标 Tab 实时增减。
    private func toggleStar(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.toggleStar(message)
    }

    /// 复制发件人地址（TASK-055）：轻触觉；演示模式的地址本身就是
    /// 虚构地址（example.com），直接复制即可。
    private func copySenderAddress(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        UIPasteboard.general.string = message.senderAddress
    }

    /// 已读/未读切换（TASK-055）：轻触觉；复用 store.markRead/markUnread。
    private func toggleRead(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if message.isRead { store.markUnread(message) } else { store.markRead(message) }
    }

    /// 删除（TASK-014）：本地先移出 + toast 撤销 5 秒，超时后才提交服务器。
    private func deleteMessage(_ message: MailMessage) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        store.deleteMessage(message)
    }

    /// 全部标为已读（TASK-053）：只标当前列表可见的未读（`visibleUnreadMessages`，
    /// 账号/收件箱筛选两层都已叠加）；逐封走现有 `markRead`
    /// （内存 + 缓存立即改，服务器同步失败进待同步队列，离线不报错）。
    /// 每标一封让出一次主线程，行上未读随标随消；失败的单封不拦整批。
    /// v2（TASK-065，HARK-NOTES 第 1 条）：点后给轻触反馈和撤销提示条，
    /// 5 秒内点撤销逐封标回未读。`markRead` 本身不抛错，失败只进
    /// 待同步队列，调用层拿不到单封失败数，所以汇报里没有失败数。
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
            try? await Task.sleep(for: .seconds(5))
            // 期间又标过一批就别清新的（按 id 比对）。
            if markAllReadUndo?.map(\.id) == targets.map(\.id) {
                markAllReadUndo = nil
            }
        }
    }

    // MARK: - 删除 toast（TASK-014）

    /// 底部 toast：删除后 5 秒内显示「已删除 · 撤销」；服务器提交失败时
    /// 显示轻提示。盖在 Tab 栏上方。
    @ViewBuilder
    private var deleteToast: some View {
        if store.pendingDeletion != nil {            HStack(spacing: 12) {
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
        } else if let error = store.archiveError {
            // 归档失败（TASK-008）：完成已回滚，只标了已读。
            Text(error)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .adaptiveGlass(in: Capsule())
                .padding(.bottom, 96)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let error = store.flagError {
            // 已读 / 星标同步失败（TASK-022）：与删除失败同一套轻提示。
            Text(error)
                .font(.subheadline)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .adaptiveGlass(in: Capsule())
                .padding(.bottom, 96)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let undoMessages = markAllReadUndo {
            // 全部标为已读撤销（TASK-065，v2）：「已全部标为已读 · 撤销」，
            // 5 秒自动消失。
            HStack(spacing: 12) {
                Text("已全部标为已读")
                    .font(.subheadline)
                Button("撤销") {
                    for message in undoMessages {
                        store.markUnread(message)
                    }
                    markAllReadUndo = nil
                }
                .font(.subheadline)
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .adaptiveGlass(in: Capsule())
            .padding(.bottom, 96)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let toast = snoozeToast {
            // 稍后 toast（TASK-025，v2 Swipe 稿样式）：玻璃圆角条，
            // 时钟图标 +「已稍后至 X」+ 撤销，5 秒自动消失。
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.snoozeToastIcon)
                Text("已稍后至 \(Self.snoozeText(for: toast.until))")
                    .font(.system(size: 13, weight: .medium))
                Spacer()
                Button("撤销") {
                    store.cancelDefer(toast.message)
                    snoozeToast = nil
                }
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Color.v2Accent)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background {
                    Capsule().fill(Color.chipBackground)
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(height: 44)
            .frame(maxWidth: .infinity)
            .adaptiveGlass(in: RoundedRectangle(cornerRadius: 22))
            .padding(.horizontal, 24)
            .padding(.bottom, 92)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// 稍后时间中文显示：今天 / 明天 / 周X / MM-dd + HH:mm。
    private static func snoozeText(for date: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let time = formatter.string(from: date)
        if calendar.isDateInToday(date) { return "今天 \(time)" }
        if calendar.isDateInTomorrow(date) { return "明早 \(time)" }
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        if let nextWeek = calendar.date(byAdding: .day, value: 7, to: Date()), date < nextWeek {
            return "\(weekdays[calendar.component(.weekday, from: date) - 1]) \(time)"
        }
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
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

    /// `showSnippet` 只给搜索行用（TASK-067，Search 稿有片段行）；
    /// 其他 Tab 的行不显示摘要（v2 Main 稿）。
    private func simpleRow(
        _ message: MailMessage, index: Int, swipeStyle: RowSwipe,
        highlight: String? = nil, showSnippet: Bool = false
    ) -> some View {
        Button {
            selectedMessage = message
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                rowContent(message, highlight: highlight, showSnippet: showSnippet)
                    .matchedTransitionSource(id: message.id, in: zoomNamespace)
                // 稍后 Tab 的行显示小字「稍后回来 · 时间」（SPEC）。
                if swipeStyle == .deferred, let until = message.snoozedUntil {
                    Text("稍后回来 · \(Self.snoozeText(for: until))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(PressFadeButtonStyle())
        // 长按菜单（TASK-059）：和收件箱主列表行同一套，见 rowContextMenu。
        .contextMenu {
            rowContextMenu(for: message, swipeStyle: swipeStyle)
        }
        // 行边距按 v2 稿 .row（上下 9、左右 24，TASK-065/067）。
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
                .tint(.deleteRed)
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
                // 已处理 Tab：本地完成的邮件（演示/示例，没有 imapUID）
                // 可以取消完成回收件箱；真实已归档的没有可做的操作
                // （移回要等 Hark 定方案，见 store.cancelDone），不给左滑。
                if message.imapUID == nil {
                    Button {
                        cancelDone(message)
                    } label: {
                        Label("取消完成", systemImage: "checkmark.circle.badge.xmark")
                    }
                    .tint(.doneGray)
                }
            } else if swipeStyle != .search {
                // TASK-048：服务器补查结果（.search）不给「完成」，只点开看。
                Button {
                    markDone(message)
                } label: {
                    Label("完成", systemImage: "checkmark")
                }
                .tint(.doneGray)
            }
        }
        .transition(.move(edge: .top).combined(with: .opacity))
        // 入场动画（TASK-019）：同收件箱行，开屏退场后按行号错开。
        .rowEntrance(appeared: entranceAppeared, index: index)
    }

    /// 搜索 Tab（TASK-011 + TASK-048，TASK-067 按 v2 Search 稿重做）：
    /// 标题「搜索」20pt 粗 + 账号胶囊同一行；结果分「本地 N」「服务器 N」
    /// 两段（服务器在查时标题后跟「· 还在查找…」）；命中词蓝色加粗
    /// 不加底色（searchHighlight = v2Accent）；行里显示正文片段。
    /// 搜索框在底部：系统 Tab(role: .search) + .searchable，系统会把
    /// 搜索框放到底部（HARK-NOTES 第 4 条），不用自绘。
    private var searchList: some View {
        List {
            HStack(spacing: 12) {
                Text("搜索")
                    .font(.system(size: 20, weight: .bold))
                // 账号筛选（TASK-029）：复用收件箱顶栏的胶囊菜单，共用
                // selectedAccountId；只筛搜索结果，不触发 IMAP 拉取。
                searchAccountMenu
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowInsets(EdgeInsets(top: 8, leading: 24, bottom: 4, trailing: 24))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            if searchQuery.isEmpty {
                EmptyStateView(
                    icon: "magnifyingglass", title: "搜索邮件",
                    subtitle: "输入主题、发件人或正文关键词；本地没有时会再向服务器查找"
                )
            } else if searchResults.isEmpty && isServerSearching {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在服务器上查找…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, 24)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            } else if searchResults.isEmpty {
                EmptyStateView(
                    icon: "magnifyingglass", title: "没有找到相关邮件",
                    subtitle: "换个关键词试试，或下拉收件箱同步更多邮件"
                )
            } else {
                if !localSearchResults.isEmpty {
                    sectionTitleRow("本地", count: localSearchResults.count)
                    ForEach(Array(localSearchResults.enumerated()), id: \.element.id) { index, message in
                        simpleRow(
                            message, index: index,
                            swipeStyle: .inbox, highlight: searchQuery,
                            showSnippet: true
                        )
                    }
                }
                if !serverSearchResults.isEmpty {
                    sectionTitleRow(
                        "服务器", count: serverSearchResults.count,
                        suffix: isServerSearching ? "· 还在查找…" : nil,
                        topPadding: 22
                    )
                    ForEach(Array(serverSearchResults.enumerated()), id: \.element.id) { index, message in
                        // 服务器补查到的还没进本地列表：不给左滑操作（TASK-048）。
                        simpleRow(
                            message, index: index,
                            swipeStyle: .search, highlight: searchQuery,
                            showSnippet: true
                        )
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

/// 收件箱筛选（TASK-065，v2）：全部 / 来信 / 订阅；进顶栏
/// 「全部」胶囊菜单的「分类」组。
private enum InboxFilter: String, CaseIterable, Identifiable {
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
/// 之前是按下缩放 0.98，和 SPEC「按压透明度 0.6」不一致；缩放已去掉，只留变淡。
private struct PressFadeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
