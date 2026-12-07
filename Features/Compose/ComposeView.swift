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

    private var hasContent: Bool {
        !recipients.isEmpty || !toInput.isEmpty
            || !ccRecipients.isEmpty || !ccInput.isEmpty
            || !bccRecipients.isEmpty || !bccInput.isEmpty
            || !subject.isEmpty || !bodyText.isEmpty
            || !attachments.isEmpty
    }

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
        NavigationStack {
            ZStack {
                ThemeBackgroundSpots()
                List {
                    if store.accounts.isEmpty {
                        Section {
                            Text("还没有添加账号，请先去设置里添加 QQ 或 Gmail 账号。")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Section("发件账号") {
                            Picker("发件账号", selection: $selectedAccountId) {
                                Text("请选择").tag(UUID?.none)
                                ForEach(store.accounts) { account in
                                    Text("\(account.displayName)（\(account.emailAddress)）")
                                        .tag(UUID?.some(account.id))
                                }
                            }
                        }
                    }

                    Section("收件人") {
                        tokenField(recipients: $recipients, input: $toInput, placeholder: "输入姓名或邮箱，点联想添加")
                        // 抄送/密送入口（TASK-057）：默认收起，点一下展开输入行；
                        // 展开后按钮消失，空着不发，不占地方。
                        HStack(spacing: 16) {
                            if !showCc {
                                Button("抄送") { showCc = true }
                                    .foregroundStyle(.secondary)
                            }
                            if !showBcc {
                                Button("密送") { showBcc = true }
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    // 抄送（TASK-057）：和收件人同一套胶囊 + 联想写法。
                    if showCc {
                        Section("抄送") {
                            tokenField(recipients: $ccRecipients, input: $ccInput, placeholder: "输入姓名或邮箱，点联想添加")
                        }
                    }

                    // 密送（TASK-057）：和收件人同一套胶囊 + 联想写法。
                    if showBcc {
                        Section("密送") {
                            tokenField(recipients: $bccRecipients, input: $bccInput, placeholder: "输入姓名或邮箱，点联想添加")
                        }
                    }

                    Section("主题") {
                        TextField("主题", text: $subject)
                    }

                    Section("正文") {
                        TextEditor(text: $bodyText)
                            .frame(minHeight: 200)
                    }

                    // 附件（TASK-052）：文件 App 选文件，已选的列在正文下面，可逐个移除。
                    Section {
                        ForEach(attachments) { attachment in
                            HStack {
                                Image(systemName: "paperclip")
                                    .foregroundStyle(.secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(attachment.filename)
                                        .lineLimit(1)
                                    Text(Self.formattedSize(attachment.data.count))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    attachments.removeAll { $0.id == attachment.id }
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("移除附件\(attachment.filename)")
                            }
                        }
                        Button {
                            isShowingFileImporter = true
                        } label: {
                            Label("添加附件", systemImage: "paperclip")
                        }
                        .accessibilityLabel("添加附件")
                    } header: {
                        Text("附件")
                    } footer: {
                        Text("单个附件不超过 10 MB，超大文件请先压缩或换网盘链接。")
                    }

                    if let errorMessage {
                        Section {
                            Text(errorMessage)
                                .foregroundStyle(.red)
                            Button("重试") {
                                Task { await send() }
                            }
                        }
                    }

                    Section {
                        Button {
                            Task { await send() }
                        } label: {
                            HStack {
                                Spacer()
                                if isSending {
                                    ProgressView()
                                } else {
                                    Text("发送")
                                        .fontWeight(.semibold)
                                }
                                Spacer()
                            }
                        }
                        .disabled(!canSend)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .navigationTitle("写信")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                if hasContent {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            discardDraft()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .accessibilityLabel("丢弃草稿")
                    }
                }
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
    }

    // MARK: - 收件人胶囊（TASK-012，TASK-057 抽成三栏共用）

    /// 胶囊 token + 输入框 + 联想列表：收件人/抄送/密送三栏同一套写法。
    @ViewBuilder
    private func tokenField(recipients: Binding<[ComposeRecipient]>, input: Binding<String>, placeholder: String) -> some View {
        // 已选胶囊：点 × 移除。
        if !recipients.wrappedValue.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(recipients.wrappedValue) { recipient in
                    HStack(spacing: 4) {
                        Text(recipient.displayName)
                            .font(.subheadline)
                        Button {
                            recipients.wrappedValue.removeAll { $0.id == recipient.id }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("移除 \(recipient.displayName)")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background {
                        Capsule().fill(Color.primary.opacity(0.10))
                    }
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 4, trailing: 16))
        }
        TextField(placeholder, text: input)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.emailAddress)
            .onSubmit { addTokenFromInput(input: input, recipients: recipients) }
        // 联想列表：来自已收邮件的发件人。
        ForEach(suggestions(for: input.wrappedValue)) { contact in
            Button {
                addRecipient(contact, to: recipients, input: input)
            } label: {
                HStack {
                    Text(contact.name.isEmpty ? contact.address : contact.name)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(contact.address)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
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
            return
        }
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: Self.draftKey)
        }
    }

    private func clearDraft() {
        UserDefaults.standard.removeObject(forKey: Self.draftKey)
    }

    /// 丢弃草稿：清空所有栏位并删掉已存的草稿。
    private func discardDraft() {
        recipients = []
        toInput = ""
        ccRecipients = []
        ccInput = ""
        bccRecipients = []
        bccInput = ""
        showCc = false
        showBcc = false
        subject = ""
        bodyText = ""
        attachments = []
        errorMessage = nil
        clearDraft()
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
struct ComposePrefill {
    var recipients: [ComposeRecipient]
    var subject: String
    var body: String
    var accountId: UUID?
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
