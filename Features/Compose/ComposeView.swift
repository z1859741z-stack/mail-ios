import SwiftMail
import SwiftUI
import UniformTypeIdentifiers

/// 写信：选发件账号，填收件人（联系人联想、胶囊 token）、抄送/密送
/// （TASK-057，默认收起）、主题、正文，发送按钮
/// 真的经 SMTP 发出去。发完在本地记一条已发送，服务器已发送箱同步以后再说。
///
/// TASK-012 打磨：收件人联想取自已收邮件的发件人（不读通讯录）；
/// 草稿自动保存到 UserDefaults（发送成功后清除）；发送成功播纸飞机
/// 上滑动画再退出；发送失败可重试；列表风格与收件箱一致。
struct ComposeView: View {
    let store: MailStore
    /// 写信预填（TASK-031）：回复/全部回复/转发时带过来的收件人/主题/正文；
    /// nil 表示新写。
    let prefill: ComposePrefill?

    init(store: MailStore, prefill: ComposePrefill? = nil) {
        self.store = store
        self.prefill = prefill
    }

    @Environment(\.dismiss) private var dismiss
    @State private var selectedAccountId: UUID?
    /// 收件人胶囊（TASK-012）。
    @State private var recipients: [ComposeRecipient] = []
    @State private var toInput = ""
    /// 抄送/密送胶囊（TASK-057）：默认收起，点「抄送」「密送」展开。
    @State private var ccRecipients: [ComposeRecipient] = []
    @State private var ccInput = ""
    @State private var bccRecipients: [ComposeRecipient] = []
    @State private var bccInput = ""
    @State private var showCc = false
    @State private var showBcc = false
    @State private var subject = ""
    @State private var bodyText = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    /// 发送成功动画（TASK-012）：纸飞机上滑淡出，播完退出。
    @State private var showSendAnimation = false
    @State private var planeLifted = false
    @State private var draftLoaded = false
    @State private var saveDraftTask: Task<Void, Never>?
    /// 已选附件（TASK-052）：只放内存，不进草稿、不进 SwiftData。
    @State private var attachments: [ComposeAttachment] = []
    @State private var isShowingFileImporter = false
    /// 超限文件名（TASK-052）：超 10 MB 的文件不静默丢掉，弹提示告诉用户。
    @State private var oversizeMessage: String?

    /// 单个附件上限（TASK-052）：10 MB，和收附件的确认阈值（TASK-033）同数。
    private static let maxAttachmentBytes = 10 * 1024 * 1024

    /// 草稿存 UserDefaults 的 key（TASK-012）：只存收件人/主题/正文/
    /// 发件账号，不存凭据。
    private static let draftKey = "composeDraft"

    private var selectedAccount: Account? {
        if let selectedAccountId {
            return store.accounts.first { $0.id == selectedAccountId }
        }
        return store.accounts.first
    }

    /// 联系人联想（TASK-012）：已收邮件的发件人，按地址去重；
    /// 按输入过滤（姓名/地址包含，不区分大小写），已加进任一栏胶囊的
    /// 不再出现（收件人/抄送/密送三栏共用同一套写法，TASK-057）。
    private var allAddedAddresses: Set<String> {
        Set((recipients + ccRecipients + bccRecipients).map { $0.address.lowercased() })
    }

    private func suggestions(for input: String) -> [ComposeRecipient] {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        let added = allAddedAddresses
        var seen: Set<String> = []
        return store.messages.compactMap { message -> ComposeRecipient? in
            let address = message.senderAddress.lowercased()
            guard !address.isEmpty, !added.contains(address), seen.insert(address).inserted else {
                return nil
            }
            return ComposeRecipient(name: message.senderName, address: message.senderAddress)
        }
        .filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.address.localizedCaseInsensitiveContains(query)
        }
        .prefix(5)
        .map { $0 }
    }

    /// 发出去的地址串：胶囊 + 还没来得及进胶囊的输入（收件人/抄送/
    /// 密送三栏共用，TASK-057）。
    private func addresses(of list: [ComposeRecipient], plus input: String) -> [String] {
        var result = list.map(\.address)
        let typed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if !typed.isEmpty { result.append(typed) }
        return result
    }

    private var allRecipientAddresses: [String] {
        addresses(of: recipients, plus: toInput)
    }

    private var canSend: Bool {
        selectedAccount != nil
            && !allRecipientAddresses.isEmpty
            && !bodyText.trimmingCharacters(in: .whitespaces).isEmpty
            && !isSending
    }

    /// 草稿最后保存时间（TASK-066，v2）：底部工具条右边
    /// 显示「草稿已保存 HH:mm」；没存过草稿不显示。
    @State private var lastDraftSavedAt: Date?

    /// 附件大小中文显示（TASK-052）：10.2 MB / 800 KB / 12 B。
    private static func formattedSize(_ bytes: Int) -> String {
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / 1024 / 1024)
        }
        if bytes >= 1024 {
            return String(format: "%.0f KB", Double(bytes) / 1024)
        }
        return "\(bytes) B"
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            composeBackground
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if store.accounts.isEmpty {
                            Text("还没有添加账号，请先去设置里添加 QQ 或 Gmail 账号。")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.secondaryText)
                                .padding(.horizontal, 24)
                                .padding(.top, 16)
                        } else {
                            labeledRow(label: "来自") {
                                fromMenu
                            }
                        }
                        labeledRow(label: "收件人", labelTopPadding: 14) {
                            recipientField(recipients: $recipients, input: $toInput)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if !showCc || !showBcc {
                                Button("抄送 / 密送") {
                                    showCc = true
                                    showBcc = true
                                }
                                .font(.system(size: 13))
                                .foregroundStyle(Color.weakText)
                                .buttonStyle(.plain)
                                .padding(.top, 4)
                            }
                        }
                        if showCc {
                            labeledRow(label: "抄送", labelTopPadding: 14) {
                                recipientField(recipients: $ccRecipients, input: $ccInput)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        if showBcc {
                            labeledRow(label: "密送", labelTopPadding: 14) {
                                recipientField(recipients: $bccRecipients, input: $bccInput)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        labeledRow(label: "主题") {
                            TextField("主题", text: $subject)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.primaryText)
                        }
                        TextEditor(text: bodyEditorBinding)
                            .font(.system(size: 15))
                            .lineSpacing(10.5)
                            .scrollContentBackground(.hidden)
                            .background(Color.clear)
                            .frame(minHeight: 200)
                            .padding(.horizontal, 24)
                            .padding(.top, 18)
                        if let quote = quotedDisplay {
                            quoteSection(quote)
                        }
                        if !attachments.isEmpty {
                            attachmentChips
                        }
                        if let errorMessage {
                            HStack(spacing: 8) {
                                Text(errorMessage)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.red)
                                Button("重试") {
                                    Task { await send() }
                                }
                                .font(.system(size: 14, weight: .semibold))
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 16)
                        }
                    }
                    .padding(.bottom, 110)
                }
            }
            bottomToolbar
        }
        .overlay {
            if showSendAnimation {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(.primary)
                    .offset(y: planeLifted ? -280 : 0)
                    .opacity(planeLifted ? 0 : 1)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.7)) { planeLifted = true }
                    }
            }
        }
        .onAppear { loadDraftIfNeeded() }
        .onChange(of: recipients) { scheduleDraftSave() }
        .onChange(of: toInput) { scheduleDraftSave() }
        .onChange(of: ccRecipients) { scheduleDraftSave() }
        .onChange(of: ccInput) { scheduleDraftSave() }
        .onChange(of: bccRecipients) { scheduleDraftSave() }
        .onChange(of: bccInput) { scheduleDraftSave() }
        .onChange(of: subject) { scheduleDraftSave() }
        .onChange(of: bodyText) { scheduleDraftSave() }
        .onChange(of: selectedAccountId) { scheduleDraftSave() }
        .fileImporter(
            isPresented: $isShowingFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handlePickedFiles(result)
        }
        .alert(
            "附件过大",
            isPresented: Binding(
                get: { oversizeMessage != nil },
                set: { if !$0 { oversizeMessage = nil } }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(oversizeMessage ?? "")
        }
    }

    // MARK: - 顶栏 / 工具条（TASK-066，v2 Compose 稿）

    /// 顶栏：左 取消玻璃胶囊、中间标题、右 发送实心圆钮（向上箭头，
    /// 按稿子）；发送中显示转圈，不可点时半透明。
    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Text("取消")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.primaryText)
                    .frame(height: 36)
                    .padding(.horizontal, 16)
                    .adaptiveGlass(in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("取消")
            Spacer()
            Button {
                Task { await send() }
            } label: {
                Group {
                    if isSending {
                        ProgressView()
                            .tint(Color.v2Background)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 20, weight: .semibold))
                    }
                }
                .foregroundStyle(Color.v2Background)
                .frame(width: 36, height: 36)
                .background { Circle().fill(Color.primaryText) }
                .shadow(color: Color(red: 20 / 255, green: 30 / 255, blue: 50 / 255, opacity: 0.28), radius: 14, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .opacity(canSend ? 1 : 0.35)
            .accessibilityLabel("发送")
        }
        .overlay(alignment: .center) {
            Text(composeTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.primaryText)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }

    /// 写信页顶栏标题：新邮件 / 回复 / 全部回复 / 转发（预填里带）。
    private var composeTitle: String {
        prefill?.title ?? "新邮件"
    }

    /// 写信背景（TASK-066，v2 Compose 稿）：顶部 #E3E7EE → #F1F3F7
    ///（10%）→ 白（26% 起到底），深色同款三段。
    private var composeBackground: some View {
        LinearGradient(
            stops: [
                .init(color: Color.composeTop1, location: 0),
                .init(color: Color.composeTop2, location: 0.10),
                .init(color: Color.v2Background, location: 0.26),
                .init(color: Color.v2Background, location: 1),
            ],
            startPoint: .top, endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    /// 底部小工具条（TASK-066，v2 Compose 稿）：玻璃圆角条，左 附件、
    /// 抄送、密送，右「草稿已保存 HH:mm」；抄送/密送只展开不收起，
    /// 已展开时给胶囊底提示状态。
    private var bottomToolbar: some View {
        HStack(spacing: 2) {
            Button { isShowingFileImporter = true } label: {
                Image(systemName: "paperclip")
                    .font(.system(size: 20))
                    .foregroundStyle(Color.primaryText)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加附件")
            Button { showCc = true } label: {
                Text("抄送")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.readTitle)
                    .frame(height: 32)
                    .padding(.horizontal, 12)
                    .background { Capsule().fill(showCc ? Color.chipBackground : .clear) }
            }
            .buttonStyle(.plain)
            Button { showBcc = true } label: {
                Text("密送")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color.readTitle)
                    .frame(height: 32)
                    .padding(.horizontal, 12)
                    .background { Capsule().fill(showBcc ? Color.chipBackground : .clear) }
            }
            .buttonStyle(.plain)
            Spacer()
            if let savedAt = lastDraftSavedAt {
                Text("草稿已保存 \(Self.savedTimeText(savedAt))")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
                    .padding(.trailing, 12)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(height: 48)
        .frame(maxWidth: .infinity)
        .adaptiveGlass(in: RoundedRectangle(cornerRadius: 24))
        .padding(.horizontal, 20)
        .padding(.bottom, 28)
    }

    private static func savedTimeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 行（TASK-066，v2 Compose 稿）

    /// 一行（.fr）：标签 44 宽 13 弱化灰 + 内容，底部分隔线，
    /// 最小高 46，左右 24。labelTopPadding 让标签和内容首行对齐：
    /// 单行内容 10，胶囊栏首行 14。
    private func labeledRow<Content: View>(
        label: String, labelTopPadding: CGFloat = 10,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Color.weakText)
                .frame(width: 44, alignment: .leading)
                .padding(.top, labelTopPadding)
            content()
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .frame(minHeight: 46, alignment: .top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) {
            Rectangle().fill(Color.separator).frame(height: 1)
        }
    }

    /// 发件账号选择（Menu + Picker）：色点 + 邮箱 + 下箭头。
    private var fromMenu: some View {
        Menu {
            Picker("发件账号", selection: $selectedAccountId) {
                Text("请选择").tag(UUID?.none)
                ForEach(store.accounts) { account in
                    Text("\(account.displayName)（\(account.emailAddress)）")
                        .tag(UUID?.some(account.id))
                }
            }
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(selectedAccount?.color ?? Color(red: 47 / 255, green: 123 / 255, blue: 214 / 255))
                    .frame(width: 8, height: 8)
                Text(selectedAccount?.emailAddress ?? "请选择账号")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.primaryText)
                Image(systemName: "chevron.down")
                    .font(.system(size: 15))
                    .foregroundStyle(Color.weakText)
            }
        }
        .buttonStyle(.plain)
    }

    /// 收件人/抄送/密送栏：胶囊一行一项 + 输入框 + 联想列表。
    private func recipientField(recipients: Binding<[ComposeRecipient]>, input: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(recipients.wrappedValue) { recipient in
                recipientToken(recipient, in: recipients)
            }
            TextField("输入姓名或邮箱，点联想添加", text: input)
                .font(.system(size: 14))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.emailAddress)
                .onSubmit { addTokenFromInput(input: input, recipients: recipients) }
            ForEach(suggestions(for: input.wrappedValue)) { contact in
                Button {
                    addRecipient(contact, to: recipients, input: input)
                } label: {
                    HStack {
                        Text(contact.name.isEmpty ? contact.address : contact.name)
                            .foregroundStyle(Color.primaryText)
                        Spacer()
                        Text(contact.address)
                            .font(.subheadline)
                            .foregroundStyle(Color.secondaryText)
                    }
                }
            }
        }
    }

    /// 收件人胶囊（v2 稿 .tk）：28 高、头像 20、名字 13.5 中粗、× 18。
    private func recipientToken(_ recipient: ComposeRecipient, in list: Binding<[ComposeRecipient]>) -> some View {
        HStack(spacing: 6) {
            SenderAvatarView(email: recipient.address, name: recipient.name, size: 20)
            Text(recipient.displayName)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color.primaryText)
            Button {
                list.wrappedValue.removeAll { $0.id == recipient.id }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.weakText)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("移除 \(recipient.displayName)")
        }
        .frame(height: 28)
        .padding(.leading, 4)
        .padding(.trailing, 6)
        .background { Capsule().fill(Color.chipBackground) }
    }

    /// 引用原文（TASK-066，v2 Compose 稿）：预填正文里 "\n\n---\n"
    /// 之后的部分单独显示在编辑器下方，不可编辑；编辑器只编上面
    /// 的回复，发送时两段拼回去（bodyText 仍是完整正文）。
    private var bodyEditorBinding: Binding<String> {
        Binding(
            get: { Self.headPart(of: bodyText) },
            set: { bodyText = $0 + Self.quotePart(of: bodyText) }
        )
    }

    private static func headPart(of text: String) -> String {
        if let range = text.range(of: "\n\n---\n") { return String(text[..<range.lowerBound]) }
        return text
    }

    private static func quotePart(of text: String) -> String {
        if let range = text.range(of: "\n\n---\n") { return String(text[range.lowerBound...]) }
        return ""
    }

    /// 引用原文的显示内容：标题「发件人名 · HH:mm 写道：」+ 原文。
    /// 格式对不上时退回「引用原文」+ 原样文字，不丢内容。
    private var quotedDisplay: (header: String, body: String)? {
        let quote = Self.quotePart(of: bodyText)
        guard !quote.isEmpty else { return nil }
        let lines = quote.dropFirst("\n\n---\n".count).components(separatedBy: "\n")
        guard lines.count >= 2, lines[0].hasPrefix("发件人："), lines[1].hasPrefix("时间：") else {
            return ("引用原文", lines.joined(separator: "\n"))
        }
        let senderLine = lines[0].dropFirst("发件人：".count)
        let name: String
        if let ltRange = senderLine.range(of: " <") {
            name = String(senderLine[..<ltRange.lowerBound])
        } else {
            name = String(senderLine)
        }
        let timeLine = lines[1].dropFirst("时间：".count)
        let time = timeLine.count >= 5 ? String(timeLine.suffix(5)) : String(timeLine)
        let rest = lines.dropFirst(2).joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ("\(name) · \(time) 写道：", rest)
    }

    private func quoteSection(_ quote: (header: String, body: String)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(quote.header)
                .font(.system(size: 12.5))
                .foregroundStyle(Color.weakText)
            if !quote.body.isEmpty {
                Text(quote.body)
                    .font(.system(size: 13.5))
                    .lineSpacing(13.5 * 0.65)
                    .foregroundStyle(Color.weakText)
                    .padding(.leading, 14)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 26)
    }

    /// 附件 chips（TASK-066，v2 Compose 稿）：34 高胶囊，文件图标 +
    /// 文件名 + 大小 + × 移除；点 × 只从本次写信里去掉。
    private var attachmentChips: some View {
        FlowLayout(spacing: 8) {
            ForEach(attachments) { attachment in
                HStack(spacing: 6) {
                    Image(systemName: "doc")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.readTitle)
                    Text(attachment.filename)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color.primaryText)
                        .lineLimit(1)
                    Text(Self.formattedSize(attachment.data.count))
                        .font(.system(size: 12))
                        .foregroundStyle(Color.weakText)
                    Button {
                        attachments.removeAll { $0.id == attachment.id }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Color.weakText)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除附件\(attachment.filename)")
                }
                .frame(height: 34)
                .padding(.leading, 10)
                .padding(.trailing, 8)
                .background { Capsule().fill(Color.chipBackground) }
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 22)
    }
    private func addRecipient(_ contact: ComposeRecipient, to recipients: Binding<[ComposeRecipient]>, input: Binding<String>) {
        guard !recipients.wrappedValue.contains(where: { $0.address.lowercased() == contact.address.lowercased() }) else {
            input.wrappedValue = ""
            return
        }
        recipients.wrappedValue.append(contact)
        input.wrappedValue = ""
    }

    /// 回车/提交时把输入框里的文字收进胶囊（须含 @，否则留在框里等用户改）。
    private func addTokenFromInput(input: Binding<String>, recipients: Binding<[ComposeRecipient]>) {
        let typed = input.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.contains("@") else { return }
        addRecipient(ComposeRecipient(name: "", address: typed), to: recipients, input: input)
    }

    // MARK: - 草稿自动保存（TASK-012）

    private struct Draft: Codable {
        var recipients: [ComposeRecipient]
        /// 抄送/密送（TASK-057）：只存地址串，不存凭据；带默认值，
        /// 老草稿（没这两个字段）仍能解出来。
        var ccRecipients: [ComposeRecipient] = []
        var bccRecipients: [ComposeRecipient] = []
        var subject: String
        var body: String
        var accountId: UUID?

        var isEmpty: Bool {
            recipients.isEmpty && ccRecipients.isEmpty && bccRecipients.isEmpty
                && subject.isEmpty && body.isEmpty
        }
    }

    private func loadDraftIfNeeded() {
        guard !draftLoaded else { return }
        draftLoaded = true
        // 预填优先（TASK-031）：回复/转发进来时直接用预填内容，不读旧草稿；
        // 预填内容随后经自动保存进草稿，关掉重进也能恢复，不丢。
        if let prefill {
            recipients = prefill.recipients
            subject = prefill.subject
            bodyText = prefill.body
            if let accountId = prefill.accountId,
               store.accounts.contains(where: { $0.id == accountId }) {
                selectedAccountId = accountId
            }
            return
        }
        guard let data = UserDefaults.standard.data(forKey: Self.draftKey),
              let draft = try? JSONDecoder().decode(Draft.self, from: data),
              !draft.isEmpty else { return }
        recipients = draft.recipients
        ccRecipients = draft.ccRecipients
        bccRecipients = draft.bccRecipients
        if !ccRecipients.isEmpty { showCc = true }
        if !bccRecipients.isEmpty { showBcc = true }
        subject = draft.subject
        bodyText = draft.body
        if let accountId = draft.accountId,
           store.accounts.contains(where: { $0.id == accountId }) {
            selectedAccountId = accountId
        }
    }

    /// 输入防抖 0.5 秒再存，免得每敲一个字都写一次 UserDefaults。
    private func scheduleDraftSave() {
        guard draftLoaded else { return }
        saveDraftTask?.cancel()
        saveDraftTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveDraft()
        }
    }

    private func saveDraft() {
        let draft = Draft(
            recipients: recipients, ccRecipients: ccRecipients, bccRecipients: bccRecipients,
            subject: subject, body: bodyText,
            accountId: selectedAccountId
        )
        if draft.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.draftKey)
            lastDraftSavedAt = nil
            return
        }
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: Self.draftKey)
            // 底部工具条显示「草稿已保存 HH:mm」（TASK-066，v2）。
            lastDraftSavedAt = Date()
        }
    }

    private func clearDraft() {
        UserDefaults.standard.removeObject(forKey: Self.draftKey)
    }

    // MARK: - 附件（TASK-052）

    /// 文件 App 选完文件：逐个读进内存；超 10 MB 的不加，攒到提示里一次告诉用户；
    /// 读不到的也报出来，不静默丢掉。MIME 按扩展名取，取不到按通用二进制算。
    private func handlePickedFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else {
            errorMessage = "无法读取所选文件，请重试"
            return
        }
        var oversize: [String] = []
        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                errorMessage = "无法读取「\(url.lastPathComponent)」，请重试"
                continue
            }
            if data.count > Self.maxAttachmentBytes {
                oversize.append(url.lastPathComponent)
                continue
            }
            let mimeType = UTType(filenameExtension: url.pathExtension.lowercased())?.preferredMIMEType
                ?? "application/octet-stream"
            attachments.append(ComposeAttachment(
                filename: url.lastPathComponent, mimeType: mimeType, data: data
            ))
        }
        if !oversize.isEmpty {
            oversizeMessage = "「\(oversize.joined(separator: "」「"))」超过 10 MB，未添加。"
        }
    }

    // MARK: - 发送

    private func send() async {
        guard let account = selectedAccount else { return }
        isSending = true
        errorMessage = nil
        let toText = allRecipientAddresses.joined(separator: ", ")
        let ccText = addresses(of: ccRecipients, plus: ccInput).joined(separator: ", ")
        let bccText = addresses(of: bccRecipients, plus: bccInput).joined(separator: ", ")
        let swiftMailAttachments = attachments.map {
            Attachment(filename: $0.filename, mimeType: $0.mimeType, data: $0.data)
        }
        if let error = await store.sendMail(from: account, toText: toText, ccText: ccText, bccText: bccText, subject: subject, body: bodyText, attachments: swiftMailAttachments) {
            errorMessage = error
            isSending = false
            return
        }
        isSending = false
        clearDraft()
        // 纸飞机上滑动画（TASK-012）：播完退出，不再弹「已发送」框。
        showSendAnimation = true
        try? await Task.sleep(for: .milliseconds(750))
        dismiss()
    }
}

/// 写信时已选的附件（TASK-052）：只放内存，不进草稿、不进 SwiftData、不进日志。
/// 发信时转成 SwiftMail 的 `Attachment` 再交给 `MailStore.sendMail`。
struct ComposeAttachment: Identifiable {
    var id = UUID()
    var filename: String
    var mimeType: String
    var data: Data
}

/// 收件人胶囊（TASK-012）：姓名 + 地址；存草稿时一起编进 JSON。
/// TASK-031 起不再 private：预填（ComposePrefill）也要用它组装收件人。
struct ComposeRecipient: Identifiable, Hashable, Codable {
    var id = UUID()
    var name: String
    var address: String

    var displayName: String { name.isEmpty ? address : name }
}

/// 写信预填（TASK-031）：回复/全部回复/转发时带过来的内容。
/// 收件人沿用 ComposeRecipient 胶囊；发件账号默认用原信所在的账号。
/// title 是写信页顶栏标题（TASK-066，v2）：回复 / 全部回复 / 转发 / 新邮件。
struct ComposePrefill {
    var recipients: [ComposeRecipient]
    var subject: String
    var body: String
    var accountId: UUID?
    var title: String = "新邮件"
}

/// 自动换行的胶囊容器（TASK-012）：SwiftUI 没有内置 token 输入框，
/// 胶囊用这个 Layout 排，输入框另起一行。
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(proposal: proposal, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(proposal: proposal, subviews: subviews)
        for (index, point) in result.points.enumerated() {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y),
                proposal: .unspecified
            )
        }
    }

    private func layout(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var points: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return (CGSize(width: maxWidth, height: y + rowHeight), points)
    }
}
