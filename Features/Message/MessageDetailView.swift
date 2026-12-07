import SwiftUI
import Translation
import QuickLook
import UIKit

/// 存 TranslationSession 的容器。TranslationSession 本身不是 Sendable，
/// 直接放 @State 里再传进 Task 会被 Swift 6 严格并发拦住；用一个
/// @unchecked Sendable 的 holder 中转，session 只在详情页出现后由
/// .translationTask 写入一次，翻译按钮读到它才可用。
private final class TranslationSessionHolder: @unchecked Sendable {
    var session: TranslationSession?
}

/// 正文显示模式：原文 / 译文 / 阅读模式（只看正文，去掉多余样式）。
private enum BodyMode {
    case original
    case translated
    case reading
}

/// 邮件详情页（TASK-008，参考图 docs/design/ref-detail.jpeg，
///
/// 只学布局和交互，不照抄）：
/// 顶栏圆形返回 + 胶囊工具组（星标/翻译/阅读模式/更多），
/// 主题大字 + 头像发件人时间 + 「收件人 我 ⌄」展开，
/// 正文 WKWebView 渲染（HTML 统一样式、cid 内嵌图、远程图片可关），
/// 附件圆角卡片 + Quick Look，底部悬浮「稍后 / 完成」。
/// 翻译是真实功能（Apple Translation 框架，设备端）。
struct MessageDetailView: View {
    let message: MailMessage
    let store: MailStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("loadRemoteImages") private var loadRemoteImages = true

    @State private var detail: MessageDetail?
    @State private var isStarred: Bool
    @State private var showRecipients = false
    @State private var mode: BodyMode = .original
    @State private var translatedText: String?
    @State private var isTranslating = false
    @State private var sessionHolder = TranslationSessionHolder()
    @State private var translationError: String?
    @State private var bodyHeight: CGFloat = 200
    @State private var showCapsule = true
    @State private var lastScrollOffset: CGFloat = 0
    /// 回顶部按钮（TASK-051）：正文滚过一屏后出现，点后平滑滚回顶部。
    @State private var showScrollTop = false
    /// 详情页滚动区的可见高度（TASK-051）：几何回调更新，默认 800
    ///（约一屏），用来判定「滚过一屏」。
    @State private var scrollViewHeight: CGFloat = 800
    @State private var showSnoozeSheet = false
    /// 写信（TASK-031）：回复/全部回复/转发打开的写信页，带预填。
    @State private var showCompose = false
    @State private var composePrefill: ComposePrefill?
    @State private var previewURL: URL?
    @State private var toastMessage: String?
    /// 附件下载状态（TASK-033）：正在下的附件 id + 取消用的 Task；
    /// 超大附件先弹确认（pendingLargeAttachment）。
    @State private var downloadingAttachmentIds: Set<String> = []
    @State private var downloadTasks: [String: Task<Void, Never>] = [:]
    /// 附件下载进度（TASK-041）：附件 id → 已下 / 总大小（0…1）；
    /// 总大小未知时没有这一项，行上退回转圈。
    @State private var downloadFractions: [String: Double] = [:]
    /// 已下载到临时文件的附件（TASK-042）：附件 id → 临时文件 URL，
    /// 分享用同一份文件，不多下一份；详情页退出时统一删（见 onDisappear）。
    @State private var downloadedFileURLs: [String: URL] = [:]
    @State private var pendingLargeAttachment: MailAttachment?
    /// 超大附件先确认再下：阈值由 Hark 定（见 TASK-033 汇报），先按 10 MB 做。
    private static let largeAttachmentConfirmBytes = 10 * 1024 * 1024

    init(message: MailMessage, store: MailStore) {
        self.message = message
        self.store = store
        _isStarred = State(initialValue: message.isStarred)
    }

    /// 正文是不是中文（中文不翻译，和原来一样）。
    private var isBodyChinese: Bool {
        let text = detail?.plainText ?? message.body
        let letters = text.unicodeScalars.filter { !$0.properties.isWhitespace }
        guard !letters.isEmpty else { return true }
        let cjkCount = letters.filter { isCJK($0) }.count
        return cjkCount * 2 >= letters.count
    }

    /// 当前要渲染的完整 HTML（原文 / 译文 / 阅读模式三路）。
    private var currentHTML: String? {
        guard let detail else { return nil }
        let isDark = colorScheme == .dark
        switch mode {
        case .original:
            return MailHTML.build(detail: detail, isDark: isDark, loadRemoteImages: loadRemoteImages)
        case .translated:
            return MailHTML.wrapPlainText(translatedText ?? detail.plainText, isDark: isDark)
        case .reading:
            // 阅读模式（TASK-066，v2）：放大字号；纯文本本身不带图，
            // 远程图片已去掉。
            return MailHTML.wrapPlainText(detail.plainText, isDark: isDark, fontSize: 18)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    topBar
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            headerSection
                            unsubscribeSection
                            bodySection
                            attachmentsSection
                        }
                        .id("top")
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                        .padding(.bottom, 110)
                    }
                    .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, newY in
                        // 下滑藏胶囊，上滑/回顶再出现。
                        if newY <= 0 {
                            showCapsule = true
                        } else if newY > lastScrollOffset + 4 {
                            showCapsule = false
                        } else if newY < lastScrollOffset - 4 {
                            showCapsule = true
                        }
                        lastScrollOffset = newY
                        // TASK-051：滚过一屏（可见高度）出现回顶部按钮；
                        // 短正文滚不到一屏，按钮不会出现。
                        showScrollTop = newY > scrollViewHeight
                    }
                    .onScrollGeometryChange(for: CGFloat.self, of: { $0.visibleRect.height }) { _, height in
                        scrollViewHeight = height
                    }
                }
                // 底部渐隐遮罩（v2 Detail 稿 150，TASK-070）：盖在正文
                // 之上、底部胶囊之下，不拦截触摸。
                BottomFadeView(height: 150)
                if showCapsule {
                    bottomCapsule
                }
                if showScrollTop {
                    backToTopButton(proxy: proxy)
                        .animation(.easeInOut(duration: 0.2), value: showScrollTop)
                }
                if let toastMessage {
                    Text(toastMessage)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .adaptiveGlass(in: Capsule())
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(Color.v2Background)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .task {
            // 打开详情即标已读（TASK-008 第 7 条、TASK-022 第 4 条）：
            // 走 MailStore.markRead 同一条路，真实邮件后台同步 \Seen 到服务器。
            store.markRead(message)
            detail = await store.fetchMessageDetail(id: message.id)
        }
        .translationTask(
            TranslationSession.Configuration(
                source: nil,
                target: Locale.Language(identifier: "zh-Hans")
            )
        ) { session in
            sessionHolder.session = session
        }
        // 稍后弹层（TASK-067，v2 Snooze 稿）：浮起面板自带遮罩，
        // 用 .overlay 不用 .sheet（见 SnoozeSheet）。
        .overlay {
            if showSnoozeSheet {
                SnoozeSheet(
                    message: message,
                    onPick: { _, until in
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        store.deferMessage(message, until: until)
                        showSnoozeSheet = false
                        dismiss()
                    },
                    onCancel: { showSnoozeSheet = false }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.25), value: showSnoozeSheet)
        .quickLookPreview($previewURL)
        .onDisappear {
            // TASK-042：详情页退出时统一删本页写过的附件临时文件
            //（分享、Quick Look 用的都是这一份，中途不删）。
            cleanDownloadedFiles()
        }
        .alert(
            "下载这个附件？",
            isPresented: Binding(
                get: { pendingLargeAttachment != nil },
                set: { if !$0 { pendingLargeAttachment = nil } }
            ),
            presenting: pendingLargeAttachment
        ) { attachment in
            Button("下载") { startDownload(attachment) }
            Button("取消", role: .cancel) { pendingLargeAttachment = nil }
        } message: { attachment in
            Text("“\(attachment.filename)”\(attachment.sizeText.map { "（\($0)）" } ?? "")，现在下载。")
        }
        .sheet(isPresented: $showCompose) {
            ComposeView(store: store, prefill: composePrefill)
        }
    }

    // MARK: - 顶栏

    /// 左边圆形返回；右边一个胶囊工具组：星标、翻译、阅读模式、更多。
    /// v2 Detail 稿：返回 38 玻璃圆，胶囊高 38、按钮各 38 宽、图标 22。
    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Color.primaryText)
                    .frame(width: 38, height: 38)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .adaptiveGlass(in: Circle())
            Spacer()
            HStack(spacing: 0) {
                Button { toggleStar() } label: {
                    Image(systemName: isStarred ? "star.fill" : "star")
                        .font(.system(size: 22))
                        .foregroundStyle(isStarred ? Color.starGold : Color.primaryText)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                if isTranslating {
                    ProgressView()
                        .frame(width: 38, height: 38)
                } else {
                    Button { toggleTranslation() } label: {
                        Image(systemName: "translate")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.primaryText)
                            .frame(width: 38, height: 38)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .background(mode == .translated ? Color.primaryText.opacity(0.12) : .clear, in: Circle())
                    .disabled(isBodyChinese || sessionHolder.session == nil)
                }
                Button { toggleReadingMode() } label: {
                    Image(systemName: "doc.plaintext")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.primaryText)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .background(mode == .reading ? Color.primaryText.opacity(0.12) : .clear, in: Circle())
                Menu {
                    // 回复 / 全部回复 / 转发（TASK-031）：点后打开写信页并预填。
                    Button("回复") { openCompose(.reply) }
                    Button("全部回复") { openCompose(.replyAll) }
                    Button("转发") { openCompose(.forward) }
                    Button("标为未读") {
                        store.markUnread(message)
                        dismiss()
                    }
                    Button("移到废纸篓", role: .destructive) {
                        store.deleteMessage(message)
                        dismiss()
                    }
                    Button("复制发件人地址") {
                        UIPasteboard.general.string = message.senderAddress
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showToast("已复制发件人地址")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.primaryText)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .adaptiveGlass(in: Capsule())
        }
        .padding(.horizontal, ThemeSize.listMargin)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - 头部

    /// 头部（TASK-066，v2 Detail 稿）：主题 20 半粗行高 1.35；
    /// 发件人头像 36、名字 14.5 中粗、「收件人 我 ⌄」12 弱化灰、
    /// 日期 12 弱化灰顶对齐；主题到发件人行间距 20。
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(message.subject)
                .font(ThemeFont.detailSubject)
                .lineSpacing(ThemeFont.detailSubjectLineSpacing)
                .foregroundStyle(Color.primaryText)
            HStack(alignment: .top, spacing: ThemeSize.avatarTextSpacing) {
                SenderAvatarView(
                    email: message.senderAddress,
                    name: message.senderName,
                    size: 36
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(message.senderName)
                        .font(ThemeFont.senderName)
                        .foregroundStyle(Color.primaryText)
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            showRecipients.toggle()
                        }
                    } label: {
                        HStack(spacing: 1) {
                            Text("收件人 \(recipientsSummary)")
                            Image(systemName: showRecipients ? "chevron.up" : "chevron.down")
                                .font(.system(size: 14, weight: .medium))
                        }
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(Self.timeText(for: message.date))
                    .font(ThemeFont.dateText)
                    .foregroundStyle(Color.weakText)
                    .padding(.top, 3)
            }
            if showRecipients {
                VStack(alignment: .leading, spacing: 6) {
                    recipientRow(label: "发件人", value: message.senderAddress)
                    recipientRow(label: "收件人", value: recipientsDetail)
                    if let cc = detail?.cc, !cc.isEmpty {
                        recipientRow(label: "抄送", value: cc.joined(separator: "、"))
                    }
                    recipientRow(label: "日期", value: Self.fullDateText(for: message.date))
                }
                .font(.system(size: 13))
                .foregroundStyle(Color.secondaryText)
                .padding(12)
                .background(Color.glassBase, in: RoundedRectangle(cornerRadius: ThemeSize.cardCorner))
            }
        }
    }

    // MARK: - 退订入口

    /// 退订入口（TASK-047）：只在有退订目标的订阅邮件上显示，放在头部
    /// 下方、正文上方，不挡顶栏和底部胶囊；没有该头的邮件不显示。
    /// 演示模式 detail 是 plainOnly，listUnsubscribe 为 nil，不显示。
    @ViewBuilder
    private var unsubscribeSection: some View {
        if let target = Self.unsubscribeTarget(from: detail?.listUnsubscribe) {
            Button { tapUnsubscribe(target) } label: {
                Label("取消订阅", systemImage: "bell.slash")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.secondaryText)
            }
            .buttonStyle(.plain)
        }
    }

    /// 退订目标（TASK-047）：List-Unsubscribe 头解析结果。
    private enum UnsubscribeTarget {
        /// http(s)：系统浏览器（Safari）打开，不走 App 内 WebView，不发凭据。
        case web(URL)
        /// mailto：跳写信页预填收件人（+ 主题，有的话），不自动发送。
        case mail(address: String, subject: String?)
    }

    /// 解析 List-Unsubscribe 头原始值（RFC 8058）：逗号分隔的 `<uri>` 列表，
    /// 如 `<mailto:unsub@example.com?subject=unsubscribe>, <https://example.com/unsub>`。
    /// 两个都有时优先网页链接（一键退订的常规做法）；都解析不出返回 nil。
    private static func unsubscribeTarget(from rawValue: String?) -> UnsubscribeTarget? {
        guard let rawValue, !rawValue.isEmpty else { return nil }
        var webURL: URL?
        var mail: (address: String, subject: String?)?
        var searchFrom = rawValue.startIndex
        while let open = rawValue[searchFrom...].firstIndex(of: "<"),
              let close = rawValue[open...].firstIndex(of: ">") {
            let uri = String(rawValue[rawValue.index(after: open)..<close])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = uri.lowercased()
            if lower.hasPrefix("mailto:") {
                if mail == nil { mail = parseMailto(uri) }
            } else if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
                if webURL == nil { webURL = URL(string: uri) }
            }
            searchFrom = rawValue.index(after: close)
            if searchFrom >= rawValue.endIndex { break }
        }
        if let webURL { return .web(webURL) }
        if let mail { return .mail(address: mail.address, subject: mail.subject) }
        return nil
    }

    /// 解析 `mailto:地址?subject=主题`：地址去百分号编码，主题取 query 里的
    /// subject（没有就 nil）；地址为空或不像邮箱时返回 nil。
    private static func parseMailto(_ uri: String) -> (address: String, subject: String?)? {
        let afterScheme = uri.dropFirst("mailto:".count)
        let addressPart = afterScheme.split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
        let address = (addressPart.removingPercentEncoding ?? addressPart)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty, address.contains("@") else { return nil }
        var subject: String?
        if let qIndex = afterScheme.firstIndex(of: "?") {
            let query = afterScheme[afterScheme.index(after: qIndex)...]
            for pair in query.split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                if kv.count == 2, kv[0].lowercased() == "subject" {
                    subject = String(kv[1]).removingPercentEncoding
                }
            }
        }
        return (address, subject)
    }

    /// 点退订：网页目标用系统浏览器打开；mailto 目标跳写信页预填，不自动发送。
    private func tapUnsubscribe(_ target: UnsubscribeTarget) {
        switch target {
        case .web(let url):
            UIApplication.shared.open(url)
        case .mail(let address, let subject):
            composePrefill = ComposePrefill(
                recipients: [ComposeRecipient(name: "", address: address)],
                subject: subject ?? "",
                body: "",
                accountId: message.accountId
            )
            showCompose = true
        }
    }

    private func recipientRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .frame(width: 44, alignment: .leading)
                .foregroundStyle(Color.weakText)
            Text(value)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 「收件人 我」：To 里有自己的账号地址就显示「我」，否则显示对方。
    private var recipientsSummary: String {
        guard let detail, !detail.to.isEmpty else { return "我" }
        if let account = store.accounts.first(where: { $0.id == message.accountId }),
           detail.to.contains(account.emailAddress) {
            return "我"
        }
        if detail.to.count == 1 { return detail.to[0] }
        return "\(detail.to[0]) 等 \(detail.to.count) 人"
    }

    private var recipientsDetail: String {
        guard let detail, !detail.to.isEmpty else { return "我" }
        return detail.to.joined(separator: "、")
    }

    // MARK: - 正文

    private var bodySection: some View {
        Group {
            if let html = currentHTML {
                MailBodyWebView(html: html, height: $bodyHeight)
                    .frame(height: bodyHeight)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
            if isTranslating {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在翻译…")
                        .font(.subheadline)
                        .foregroundStyle(Color.secondaryText)
                }
            }
            if let translationError {
                Text(translationError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    // MARK: - 附件

    private var attachmentsSection: some View {
        Group {
            if let detail, !detail.attachments.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(detail.attachments) { attachment in
                        if attachment.mimeType.lowercased().hasPrefix("image/") {
                            // 图片附件（TASK-066，v2 Detail 稿）：160 高圆角图卡。
                            imageAttachmentCard(attachment)
                        } else if downloadingAttachmentIds.contains(attachment.id) {
                            // 正在下：真实进度（有总数时）+ 取消，不再是可点的行。
                            // TASK-041：总数已知显示百分比 + 确定进度条；
                            // 总数未知（BODYSTRUCTURE 没报大小）退回转圈。
                            HStack(spacing: 12) {
                                attachmentRowContent(attachment, statusText: downloadStatusText(for: attachment))
                                Spacer()
                                if let fraction = downloadFractions[attachment.id] {
                                    VStack(alignment: .trailing, spacing: 2) {
                                        ProgressView(value: fraction)
                                            .frame(width: 72)
                                        Text("\(Int((fraction * 100).rounded()))%")
                                            .font(ThemeFont.dateText)
                                            .foregroundStyle(Color.weakText)
                                    }
                                } else {
                                    ProgressView()
                                }
                                Button("取消") { cancelDownload(attachment) }
                                    .font(.subheadline)
                                    .foregroundStyle(Color.primaryText)
                            }
                            .padding(12)
                            .background(Color.glassBase, in: RoundedRectangle(cornerRadius: ThemeSize.cardCorner))
                        } else {
                            // 平时：点行打开 Quick Look；已下载过的行右边
                            // 再给一个分享入口（TASK-042），用同一份临时文件，
                            // 能发给别人、存到文件 App；没下载的不显示。
                            HStack(spacing: 12) {
                                Button { tapAttachment(attachment) } label: {
                                    HStack(spacing: 12) {
                                        attachmentRowContent(attachment, statusText: attachment.sizeText)
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.footnote)
                                            .foregroundStyle(Color.weakText)
                                    }
                                }
                                .buttonStyle(.plain)
                                if let fileURL = downloadedFileURLs[attachment.id] {
                                    ShareLink(item: fileURL) {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.subheadline)
                                            .foregroundStyle(Color.primaryText)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("分享\(attachment.filename)")
                                }
                            }
                            .padding(12)
                            .background(Color.glassBase, in: RoundedRectangle(cornerRadius: ThemeSize.cardCorner))
                        }
                    }
                }
            }
        }
    }

    /// 图片附件卡（TASK-066，v2 Detail 稿）：160 高、圆角 14 的图卡。
    /// 有图直接显示（演示邮件自带数据，或已下载到临时文件）；
    /// 没图显示占位卡（稿子里的蓝渐变 + 文件名/大小），点按下载。
    /// 小图（≤10 MB 且大小已知）打开详情时自动下，大图/大小未知
    /// 只占位、点按再下（和 TASK-033 的确认阈值同数）。
    /// 点开进 Quick Look（自带分享），卡上不再另放分享入口。
    @ViewBuilder
    private func imageAttachmentCard(_ attachment: MailAttachment) -> some View {
        if let image = imageFor(attachment) {
            Button { tapAttachment(attachment) } label: {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("打开图片附件\(attachment.filename)")
        } else {
            Button { tapAttachment(attachment) } label: {
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [Color.imageCardTop, Color.imageCardMid, Color.imageCardBottom],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                    // 占位卡文字（v2 Detail 稿）：12 小标签（字距 1、弱化）
                    // + 22 粗标题（文件名）；小标签是大小或「点按下载」，
                    // 下载中在小标签行后跟进度。
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            if let sizeText = attachment.sizeText {
                                Text(sizeText)
                                    .font(.system(size: 12))
                                    .tracking(1)
                                    .opacity(0.85)
                            } else if !downloadingAttachmentIds.contains(attachment.id) {
                                Text("点按下载")
                                    .font(.system(size: 12))
                                    .tracking(1)
                                    .opacity(0.85)
                            }
                            if downloadingAttachmentIds.contains(attachment.id) {
                                ProgressView()
                                    .tint(.white)
                                if let fraction = downloadFractions[attachment.id] {
                                    Text("\(Int((fraction * 100).rounded()))%")
                                        .font(ThemeFont.dateText)
                                }
                            }
                        }
                        Text(attachment.filename)
                            .font(.system(size: 22, weight: .bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(16)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("下载图片附件\(attachment.filename)")
            .task {
                // 小图自动下：已有图/正在下/已下过的不重复下。
                guard imageFor(attachment) == nil,
                      !downloadingAttachmentIds.contains(attachment.id),
                      downloadedFileURLs[attachment.id] == nil,
                      let size = attachment.size,
                      size <= Self.largeAttachmentConfirmBytes else { return }
                startDownload(attachment, openAfterDownload: false)
            }
        }
    }

    /// 图片附件要显示的图：演示邮件自带数据，或已下载到临时文件
    ///（下载完数据就丢，只留文件，见 TASK-033；从文件读图显示）。
    private func imageFor(_ attachment: MailAttachment) -> UIImage? {
        if let data = attachment.data, let image = UIImage(data: data) {
            return image
        }
        if let url = downloadedFileURLs[attachment.id] {
            return UIImage(contentsOfFile: url.path)
        }
        return nil
    }
    /// 没总数时只写「正在下载…」。抽成函数，不在 ForEach 的 ViewBuilder
    /// 里写 if 赋值（编译器推断会失败）。
    private func downloadStatusText(for attachment: MailAttachment) -> String {
        if let fraction = downloadFractions[attachment.id] {
            return "正在下载… \(Int((fraction * 100).rounded()))%"
        }
        return "正在下载…"
    }

    /// 附件行共用的图标 + 文件名 + 大小/状态（TASK-033：下载中和平时共用）。
    private func attachmentRowContent(_ attachment: MailAttachment, statusText: String?) -> some View {        HStack(spacing: 12) {
            Image(systemName: "doc")
                .foregroundStyle(Color.secondaryText)
            VStack(alignment: .leading, spacing: 2) {
                Text(attachment.filename)
                    .font(.subheadline)
                    .foregroundStyle(Color.primaryText)
                    .lineLimit(1)
                if let statusText {
                    Text(statusText)
                        .font(ThemeFont.dateText)
                        .foregroundStyle(Color.weakText)
                }
            }
        }
    }

    /// 回顶部按钮（TASK-051）：右下角 40 圆玻璃按钮，和顶栏圆按钮
    /// 同一样式（ThemeSize.roundButton + adaptiveGlass 圆形）；
    /// 只在滚过一屏后出现（showScrollTop），点后平滑滚回顶部，
    /// 回到顶部后按钮自己消失。放在底部胶囊上方（bottom 92），
    /// 不挡操作栏和正文；短正文不出现。图标 + 无障碍标签，无文字。
    private func backToTopButton(proxy: ScrollViewProxy) -> some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.3)) {
                        proxy.scrollTo("top", anchor: .top)
                    }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.primaryText)
                        .frame(width: ThemeSize.roundButton, height: ThemeSize.roundButton)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .adaptiveGlass(in: Circle())
                .accessibilityLabel("回顶部")
            }
        }
        .padding(.trailing, ThemeSize.listMargin)
        .padding(.bottom, 92)
        .transition(.opacity)
    }

    // MARK: - 底部悬浮胶囊

    /// 底部悬浮胶囊（TASK-066，v2 Detail 稿）：184×46 玻璃胶囊，
    /// 左右两键各占一半（图标 18 + 文字 13.5 中粗），中间 1×26 分隔线，
    /// 底边距 28；滚动下滑时藏起（showCapsule）。
    private var bottomCapsule: some View {
        HStack(spacing: 0) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showSnoozeSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .font(.system(size: 18))
                    Text("稍后")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
            Rectangle()
                .fill(Color.separator)
                .frame(width: 1, height: 26)
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                store.completeMessage(message)
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 18))
                    Text("完成")
                        .font(.system(size: 13.5, weight: .medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.primaryText)
        .frame(width: 184, height: 46)
        .adaptiveGlass(in: Capsule())
        .padding(.bottom, 28)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    // MARK: - 动作

    /// 回复方式（TASK-031）。
    private enum ReplyKind {
        case reply
        case replyAll
        case forward
    }

    /// 打开写信页并预填（TASK-031）：收件人/主题/引用正文。
    /// 全部回复的收件人要原信 To 列表，详情还没取到时只剩发件人
    /// （详情一般在点菜单前已取到，见汇报）。
    private func openCompose(_ kind: ReplyKind) {
        composePrefill = makePrefill(kind)
        showCompose = true
    }

    private func makePrefill(_ kind: ReplyKind) -> ComposePrefill {
        let sender = ComposeRecipient(name: message.senderName, address: message.senderAddress)
        let quoted = quotedBody()
        switch kind {
        case .reply:
            return ComposePrefill(
                recipients: [sender],
                subject: Self.prefixedSubject(message.subject, prefix: "Re:"),
                body: quoted,
                accountId: message.accountId,
                title: "回复"
            )
        case .replyAll:
            var recipients = [sender]
            let ownAddress = store.accounts.first { $0.id == message.accountId }?.emailAddress.lowercased()
            for address in detail?.to ?? [] {
                let lower = address.lowercased()
                guard lower != sender.address.lowercased(), lower != ownAddress,
                      !recipients.contains(where: { $0.address.lowercased() == lower }) else { continue }
                recipients.append(ComposeRecipient(name: "", address: address))
            }
            return ComposePrefill(
                recipients: recipients,
                subject: Self.prefixedSubject(message.subject, prefix: "Re:"),
                body: quoted,
                accountId: message.accountId,
                title: "全部回复"
            )
        case .forward:
            return ComposePrefill(
                recipients: [],
                subject: Self.prefixedSubject(message.subject, prefix: "Fw:"),
                body: quoted,
                accountId: message.accountId,
                title: "转发"
            )
        }
    }

    /// 主题加前缀，已有（不区分大小写）不重复加。
    private static func prefixedSubject(_ subject: String, prefix: String) -> String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = prefix.dropLast().lowercased() // "re" / "fw"
        if trimmed.lowercased().hasPrefix(key + ":") { return subject }
        return "\(prefix) \(subject)"
    }

    /// 引用原文（TASK-031）：发件人、时间、原文，纯文本。
    private func quotedBody() -> String {
        let text = detail?.plainText ?? message.body
        return "\n\n---\n发件人：\(message.senderName) <\(message.senderAddress)>\n时间：\(Self.fullDateText(for: message.date))\n\n\(text)"
    }

    private func toggleStar() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.toggleStar(message)
        isStarred.toggle()
    }

    private func toggleReadingMode() {
        mode = mode == .reading ? .original : .reading
    }

    /// 翻译按钮：整页切换译文/原文（沿用现有 Apple Translation 逻辑），
    /// 翻译中有轻量进度提示。
    private func toggleTranslation() {
        if mode == .translated {
            mode = .original
            return
        }
        guard let detail else { return }
        isTranslating = true
        translationError = nil
        let text = detail.plainText
        let holder = sessionHolder
        Task.detached {
            guard let session = holder.session else {
                await MainActor.run { isTranslating = false }
                return
            }
            do {
                let response = try await session.translate(text)
                await MainActor.run {
                    translatedText = response.targetText
                    mode = .translated
                    isTranslating = false
                }
            } catch {
                await MainActor.run {
                    translationError = "翻译失败：\(error.localizedDescription)"
                    isTranslating = false
                }
            }
        }
    }

    /// 附件点一下（TASK-033）：已有数据直接打开；已下到临时文件的
    /// 直接打开（不重复下）；没有就现下；超过阈值先弹确认。
    /// TASK-041 起下载中显示真实百分比（分块取，每块调一次进度回调）。
    private func tapAttachment(_ attachment: MailAttachment) {
        if attachment.data != nil {
            openAttachment(attachment)
            return
        }
        if let url = downloadedFileURLs[attachment.id] {
            previewURL = url
            return
        }
        if let size = attachment.size, size > Self.largeAttachmentConfirmBytes {
            pendingLargeAttachment = attachment
            return
        }
        startDownload(attachment)
    }

    /// 现下一个附件：只下这一个 part（BODY.PEEK，不标已读），
    /// 下完写临时文件给 Quick Look，数据不留内存。
    /// TASK-041：分块取，每取完一块更新一次行上的真实百分比；
    /// 总数未知时不更新，行上保持转圈。
    /// openAfterDownload：点按下载时下完打开 Quick Look；图片卡
    /// 自动下载时只写文件不打开（TASK-066），免得自动弹预览。
    private func startDownload(_ attachment: MailAttachment, openAfterDownload: Bool = true) {
        guard downloadingAttachmentIds.insert(attachment.id).inserted else { return }
        let task = Task {
            do {
                let data = try await store.fetchAttachmentData(
                    message: message, attachment: attachment
                ) { downloaded, total in
                    if let total, total > 0 {
                        downloadFractions[attachment.id] = min(1, Double(downloaded) / Double(total))
                    }
                }
                try Task.checkCancellation()
                await MainActor.run { openAttachmentData(data, attachment: attachment, openPreview: openAfterDownload) }
            } catch is CancellationError {
                // 用户点的取消：静默回 idle，不弹提示。
            } catch {
                await MainActor.run { showToast("下载失败：\(MailStore.chineseError(error))") }
            }
            await MainActor.run {
                downloadingAttachmentIds.remove(attachment.id)
                downloadTasks.removeValue(forKey: attachment.id)
                downloadFractions.removeValue(forKey: attachment.id)
            }
        }
        downloadTasks[attachment.id] = task
    }

    /// 取消下载：Task 取消后静默回 idle；TASK-041 起分块取，
    /// 取消在块之间检查，不再取下一块，已下的块直接丢掉。
    private func cancelDownload(_ attachment: MailAttachment) {
        downloadTasks[attachment.id]?.cancel()
        downloadTasks.removeValue(forKey: attachment.id)
        downloadingAttachmentIds.remove(attachment.id)
        downloadFractions.removeValue(forKey: attachment.id)
    }

    /// 附件点开：数据写临时文件，Quick Look 打开。
    private func openAttachment(_ attachment: MailAttachment) {
        guard let data = attachment.data else {
            showToast("附件数据还没取到，请重试")
            return
        }
        openAttachmentData(data, attachment: attachment)
    }

    /// 下载好的数据写临时文件给 Quick Look（TASK-033：数据不留内存）。
    /// TASK-042：写好的文件 URL 按附件记下来，行上的分享入口就用
    /// 这一份，不多下一份；文件在详情页退出时统一删（见 onDisappear），
    /// Quick Look 关掉时不再删——否则分享会指到已删的文件。
    /// openPreview 为 false 时只写文件记 URL，不打开预览（图片卡自动下载用）。
    private func openAttachmentData(_ data: Data, attachment: MailAttachment, openPreview: Bool = true) {
        let safeName = attachment.filename
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(safeName.isEmpty ? "附件" : safeName)
        do {
            try data.write(to: url, options: .atomic)
            downloadedFileURLs[attachment.id] = url
            if openPreview {
                previewURL = url
            }
        } catch {
            showToast("附件打不开，请重试")
        }
    }

    /// 详情页退出时删掉本页写过的所有附件临时文件（TASK-042）：
    /// 分享完、Quick Look 关掉后都不单独删，只在这里统一清，
    /// 分享中途文件不会被删；App 被杀掉时残留的由系统清临时目录。
    private func cleanDownloadedFiles() {
        for url in downloadedFileURLs.values {
            try? FileManager.default.removeItem(at: url)
        }
        downloadedFileURLs.removeAll()
    }

    private func showToast(_ text: String) {
        toastMessage = text
        Task {
            try? await Task.sleep(for: .seconds(2))
            if toastMessage == text { toastMessage = nil }
        }
    }

    private func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v)
            || (0x3400...0x4DBF).contains(v)
            || (0x3000...0x30FF).contains(v)
            || (0xFF00...0xFFEF).contains(v)
    }

    /// 今天显示时分，否则月-日（和列表行同一口径）。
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

    private static func fullDateText(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "zh_CN")
        return formatter.string(from: date)
    }
}
