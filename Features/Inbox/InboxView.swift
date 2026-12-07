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
    /// 外观（TASK-038）：与设置页同一份 @AppStorage，顶栏按钮切三态。
    @AppStorage("appearance") private var appearance = AppAppearance.system
    @Namespace private var zoomNamespace

    @State private var selectedAccountId: UUID?
    /// 分类筛选（TASK-010）：人 / 通知 / 推广 / 全部，默认全部。
    @State private var selectedCategory: MailCategory = .all
    /// 仅看未读（TASK-030）：默认关；开着时收件箱列表只显示未读邮件，
    /// 与账号筛选、分类筛选叠加生效。
    @State private var showUnreadOnly = false
    @State private var selectedTab: MainTab = .inbox
    @State private var selectedMessage: MailMessage?
    @State private var showCompose = false
    @State private var showSettings = false
    /// 稍后时间选择：正在给哪封邮件选稍后（TASK-025）。
    @State private var pendingDeferMessage: MailMessage?
    @State private var showDeferSheet = false
    /// 稍后 toast：刚稍后的邮件 + 时间，5 秒内可撤销（TASK-025）。
    @State private var snoozeToast: (message: MailMessage, until: Date)?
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

    /// 已回复过的地址（TASK-010）：已发送记录的收件人，小写去重。
    /// 通讯录暂无数据源，用它代替「发件人在通讯录/已回复过」里的
    /// 后半句；没发过邮件时为空集，不影响默认分类。
    private var repliedAddresses: Set<String> {
        Set(store.sentMessages.flatMap { sent in
            sent.toAddresses.split(separator: "、").map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
        })
    }

    /// 按分类筛过的邮件（TASK-010）：「全部」不过滤；其余只留
    /// 该分类的。只影响列表显示，不动缓存和同步。
    private var categoryMessages: [MailMessage] {
        guard selectedCategory != .all else { return accountMessages }
        let replied = repliedAddresses
        return accountMessages.filter { $0.category(repliedAddresses: replied) == selectedCategory }
    }

    /// 仅看未读再筛一层（TASK-030）：开着时只留未读；关着时不过滤。
    /// 账号筛选（accountMessages）→ 分类筛选 → 仅看未读，三层叠加。
    private var visibleMessages: [MailMessage] {
        guard showUnreadOnly else { return categoryMessages }
        return categoryMessages.filter { !$0.isRead }
    }

    /// 来信：真人发的（非订阅）。稍后和已完成的邮件不在收件箱里（SPEC：
    /// 收件箱是「未完成、未稍后」的邮件），到点后才回来。
    private var personalMessages: [MailMessage] {
        visibleMessages.filter { !$0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted }
    }

    /// 订阅：通知/营销/Newsletter。稍后和已完成的同样不在收件箱里。
    private var subscriptionMessages: [MailMessage] {
        visibleMessages.filter { $0.isSubscription && $0.snoozedUntil == nil && !$0.isCompleted }
    }

    private var unreadCount: Int {
        accountMessages.filter { !$0.isRead && $0.snoozedUntil == nil }.count
    }

    /// 当前收件箱列表里可见的未读（TASK-053）：来信 + 订阅两组；
    /// 账号筛选、分类筛选、仅看未读三层都已叠加；已稍后/已完成的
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
        let local = localSearchResults
        let localIds = Set(local.map(\.id))
        let extra = store.serverSearchMessages
            .filter { selectedAccountId == nil || $0.accountId == selectedAccountId }
            .filter { !localIds.contains($0.id) }
        return (local + extra).sorted { $0.date > $1.date }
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

    /// headerRow 的身份（R13）：行高受这三个状态影响——收件箱从空到有
    /// （同步完成）、上次同步时间出现、全部标为已读按钮出现/消失。
    /// List（UITableView）会缓存行高，内容变高后不一定重测，底下的控件
    /// 会被裁掉；身份一变就当成新行重建、重测。只在状态翻转时变一次，
    /// 平时不抖。真机验证时看：同步完成后分类切换、仅看未读、全部标为
    /// 已读、上次同步是不是都出现了，行高有没有闪一下。
    private var headerRowID: String {
        "\(store.messages.isEmpty)-\(store.lastSyncAt != nil)-\(visibleUnreadMessages.isEmpty)"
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
            deleteToast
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

    /// 页面背景（TASK-008）：设计令牌的底色 + 4 个柔和径向光斑，
    /// 玻璃透出光斑。
    private var backgroundGradient: some View {
        ThemeBackgroundSpots()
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
            if store.canLoadMore {
                loadMoreRow
            }
            if accountMessages.isEmpty {
                EmptyStateView(
                    icon: "tray", title: "收件箱是空的",
                    subtitle: "新邮件到了会显示在这里"
                )
            } else if showUnreadOnly,
                      personalMessages.isEmpty && subscriptionMessages.isEmpty {
                // 仅看未读开着但没有未读（TASK-030）：中文空状态。
                EmptyStateView(
                    icon: "tray", title: "没有未读邮件",
                    subtitle: "关掉「仅看未读」就能看到全部邮件"
                )
            } else if selectedCategory != .all,
                      personalMessages.isEmpty && subscriptionMessages.isEmpty {
                // 选了分类但该分类下没邮件（TASK-010）：中文空状态。
                // 全部是已稍后/已完成的邮件时不在这里（仍按老样子不显示）。
                EmptyStateView(
                    icon: "tray", title: "这个分类下没有邮件",
                    subtitle: "换个分类，或选「全部」看看"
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
    private var headerRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            SeagullSkyView()
                .frame(height: 64)
            VStack(alignment: .leading, spacing: 14) {
                topBar
                greeting
                categoryPicker
                // 仅看未读（TASK-030）：分类切换下面，默认关；与账号筛选、
                // 分类筛选叠加生效，只影响收件箱列表显示。
                // 全部标为已读（TASK-053）：同一行右侧；当前列表没有未读时
                // 不显示。样式和顶栏账号胶囊一致（Capsule + 10% 主色填充），
                // 不新加玻璃层（TASK-036 玻璃清单）。
                HStack {
                    Toggle("仅看未读", isOn: $showUnreadOnly)
                    Spacer()
                    if !visibleUnreadMessages.isEmpty {
                        Button {
                            markAllRead()
                        } label: {
                            HStack(spacing: 4) {
                                if isMarkingAllRead {
                                    ProgressView()
                                        .controlSize(.small)
                                } else {
                                    Image(systemName: "envelope.open")
                                }
                                Text("全部标为已读")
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
                        .disabled(isMarkingAllRead)
                        .accessibilityLabel("全部标为已读，共 \(visibleUnreadMessages.count) 封未读")
                    }
                }
                .padding(.horizontal, 16)
                // 上次同步时间（TASK-054）：只在同步成功过时显示；失败不更新，
                // 仍显示上一次成功的时间。TimelineView 每 60 秒重算一次相对时间，
                // 「刚刚同步」不会一直挂着。演示模式也显示（演示同步也记时间）。
                if let lastSyncAt = store.lastSyncAt {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        Text(Self.lastSyncText(since: lastSyncAt, now: context.date))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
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
        // R13：行高影响状态一变就重建重测（见 headerRowID），防 List
        // 缓存的旧行高把新增的控件裁掉。
        .id(headerRowID)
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

            accountFilterMenu

            Spacer()

            // 深浅色切换（TASK-038）：跟随系统 → 浅色 → 深色 → 跟随系统
            // 循环；图标跟当前状态走，与写信按钮同一样式（40 圆、玻璃底）。
            Button {
                switch appearance {
                case .system: appearance = .light
                case .light: appearance = .dark
                case .dark: appearance = .system
                }
            } label: {
                Image(systemName: appearanceIcon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 38, height: 38)
                    .adaptiveGlass(in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("切换外观（当前：\(appearance.title)）")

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

    /// 深浅色切换按钮图标（TASK-038）：三态一眼能分清。
    private var appearanceIcon: String {
        switch appearance {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    /// 账号筛选胶囊（TASK-014，R9；TASK-029 复用到搜索 Tab）：
    /// 顶栏只放一个胶囊，点开菜单选账号，不再平铺「QQ」等各账号。
    /// 收件箱和搜索共用同一个 selectedAccountId，选了账号两边一起筛。
    private var accountFilterMenu: some View {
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

    /// 分类切换（TASK-010）：人 / 通知 / 推广 / 全部，默认全部。
    /// 在问候区下面，收件箱顶部；只影响列表显示。
    private var categoryPicker: some View {
        Picker("分类", selection: $selectedCategory) {
            ForEach(MailCategory.allCases) { category in
                Text(category.title).tag(category)
            }
        }
        .pickerStyle(.segmented)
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

    private func rowContent(_ message: MailMessage, highlight: String? = nil) -> some View {
        // 发件人名：为空时用地址兜底（同一行内，不另加地址行，TASK-055）。
        let senderDisplayName = message.senderName.isEmpty
            ? message.senderAddress : message.senderName
        return HStack(alignment: .top, spacing: 12) {
            SenderAvatarView(email: message.senderAddress, name: message.senderName, size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    // 未读小圆点（TASK-055）：只在未读时显示；SPEC 未读色
                    // #E2554F，Theme 令牌 unreadBadge，深浅色都看得见。
                    // R13：圆点没有文字基线，放在 .firstTextBaseline 的
                    // HStack 里时垂直位置由系统兜底，容易被顶出/裁掉；
                    // 显式把圆心定在文字基线上，位置不再靠猜。
                    if !message.isRead {
                        Circle()
                            .fill(Color.unreadBadge)
                            .frame(width: 8, height: 8)
                            .alignmentGuide(.firstTextBaseline) { d in d.height / 2 }
                    }
                    Self.highlighted(senderDisplayName, query: highlight)
                        .font(.headline)
                        .fontWeight(message.isRead ? .regular : .semibold)
                        .lineLimit(1)
                    Spacer()
                    Text(Self.timeText(for: message.date))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // 主题为空显示「（无主题）」占位，占位不参与高亮。
                Self.highlighted(
                    message.subject.isEmpty ? "（无主题）" : message.subject,
                    query: message.subject.isEmpty ? nil : highlight
                )
                    .font(.subheadline)
                    .fontWeight(message.isRead ? .regular : .semibold)
                    .lineLimit(1)
                // 摘要行（TASK-045）：SPEC「摘要 14 次要色」；没摘要不留空行。
                if !message.snippet.isEmpty {
                    Self.highlighted(message.snippet, query: highlight)
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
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
                .fontWeight(.semibold)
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

    /// 上次同步时间文字（TASK-054）：1 分钟内「刚刚同步」，1 小时内
    /// 「N 分钟前同步」，今天内「今天 HH:mm 同步」，昨天「昨天 HH:mm 同步」，
    /// 更早「MM-dd HH:mm 同步」。
    private static func lastSyncText(since date: Date, now: Date) -> String {
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "刚刚同步" }
        if seconds < 3600 { return "\(Int(seconds / 60)) 分钟前同步" }
        let timeFormatter = DateFormatter()
        timeFormatter.dateFormat = "HH:mm"
        let time = timeFormatter.string(from: date)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天 \(time) 同步" }
        if calendar.isDateInYesterday(date) { return "昨天 \(time) 同步" }
        let dayFormatter = DateFormatter()
        dayFormatter.dateFormat = "MM-dd"
        return "\(dayFormatter.string(from: date)) \(time) 同步"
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
    /// 账号/分类/仅看未读三层筛选都已叠加）；逐封走现有 `markRead`
    /// （内存 + 缓存立即改，服务器同步失败进待同步队列，离线不报错）。
    /// 每标一封让出一次主线程，行上未读点随标随消；失败的单封不拦整批。
    /// 注意：`markRead` 本身不抛错，失败只进待同步队列，调用层拿不到
    /// 单封失败数，所以汇报里没有失败数（见汇报）。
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
        } else if let toast = snoozeToast {
            // 稍后 toast（TASK-025）：「已稍后至 X · 撤销」，5 秒自动消失。
            HStack(spacing: 12) {
                Text("已稍后至 \(Self.snoozeText(for: toast.until))")
                    .font(.subheadline)
                Button("撤销") {
                    store.cancelDefer(toast.message)
                    snoozeToast = nil
                }
                .font(.subheadline)
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .adaptiveGlass(in: Capsule())
            .padding(.bottom, 96)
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
        if calendar.isDateInTomorrow(date) { return "明天 \(time)" }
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

    private func simpleRow(
        _ message: MailMessage, index: Int, swipeStyle: RowSwipe, highlight: String? = nil
    ) -> some View {
        Button {
            selectedMessage = message
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                rowContent(message, highlight: highlight)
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
        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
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

    /// 搜索 Tab（TASK-011 + TASK-048）：顶部搜索框（.searchable），
    /// 先搜本地缓存；本地结果少于 5 封时向服务器补查（只搜主题 /
    /// 发件人），补查到的旧邮件也会出现在结果里。没输入时给提示；
    /// 有词无结果给中文空状态。
    private var searchList: some View {
        List {
            Text("搜索")
                .font(.title3)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity, alignment: .leading)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            // 账号筛选（TASK-029）：复用收件箱顶栏的胶囊菜单，共用
            // selectedAccountId；只筛搜索结果，不触发 IMAP 拉取。
            accountFilterMenu
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))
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
                ForEach(Array(searchResults.enumerated()), id: \.element.id) { index, message in
                    // 服务器补查到的还没进本地列表：不给左滑操作（TASK-048）。
                    let isServerOnly = !store.messages.contains(where: { $0.id == message.id })
                    simpleRow(
                        message, index: index,
                        swipeStyle: isServerOnly ? .search : .inbox,
                        highlight: searchQuery
                    )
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
/// 之前是按下缩放 0.98，和 SPEC「按压透明度 0.6」不一致；缩放已去掉，只留变淡。
private struct PressFadeButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1.0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
