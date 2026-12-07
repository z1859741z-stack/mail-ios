import SwiftMail
import SwiftUI
import UniformTypeIdentifiers

/// 写信（v2 Compose 稿：取消 / 标题 / 发送圆钮；来自、收件人胶囊一行一项、
/// 抄送 / 密送折叠、主题、正文、附件胶囊；底部小工具条 + 「草稿已保存」）。
/// 原有功能：选发件账号，填收件人（联系人联想、胶囊 token）、抄送/密送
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
    /// 取消时有内容：问保留 / 丢弃草稿（v2：丢弃草稿从右上垃圾桶挪到这里）。
    @State private var showCancelConfirm = false
    /// 草稿上次保存时间（Compose 稿底部「草稿已保存 HH:mm」）。
    @State private var draftSavedAt: Date?

    /// 单个附件上限（TASK-052）：10 MB，和收附件的确认阈值（TASK-033）同数。
    private static let maxAttachmentBytes = 10 * 1024 * 1024

    /// 草稿存 UserDefaults 的 key（TASK-012）：只存收件人/主题/正文/
    /// 发件账号，不存凭据。
    private static let draftKey = "composeDraft"

    private var selectedAccount: Account? {
        if let selectedAccountId {
            return fromAccounts.first { $0.id == selectedAccountId }
        }
        return fromAccounts.first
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

    /// 顶部标题（Compose 稿）：回复 / 转发 / 写信。
    private var screenTitle: String {
        guard prefill != nil else { return "写信" }
        let lower = subject.trimmingCharacters(in: .whitespaces).lowercased()
        if lower.hasPrefix("re:") { return "回复" }
        if lower.hasPrefix("fw:") || lower.hasPrefix("fwd:") { return "转发" }
        return "写信"
    }

    /// 发件账号可选范围：演示模式下用虚构账号（只显示，演示模式不真的发信）；
    /// 否则是真实账号。
    private var fromAccounts: [Account] {
        store.demoMode ? store.displayAccounts : store.accounts
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            V2PageBackground(topStop: 0.10, bgStop: 0.26)
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        fromRow
                        fieldRow("收件人") {
                            tokenField(recipients: $recipients, input: $toInput, placeholder: "添加收件人")
                        } trailing: {
                            // 抄送 / 密送入口（TASK-057）：默认收起，点一下两栏一起展开。
                            if !showCc && !showBcc {
                                Button("抄送 / 密送") {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showCc = true
                                        showBcc = true
                                    }
                                }
                                .font(.system(size: 13))
                                .foregroundStyle(Color.weakText)
                                .frame(minHeight: 32)
                                .buttonStyle(.plain)
                            }
                        }
                        if showCc {
                            fieldRow("抄送") {
                                tokenField(recipients: $ccRecipients, input: $ccInput, placeholder: "添加抄送")
                            } trailing: { EmptyView() }
                        }
                        if showBcc {
                            fieldRow("密送") {
                                tokenField(recipients: $bccRecipients, input: $bccInput, placeholder: "添加密送")
                            } trailing: { EmptyView() }
                        }
                        fieldRow("主题") {
                            TextField("主题", text: $subject)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.v2Ink)
                        } trailing: { EmptyView() }

                        TextEditor(text: $bodyText)
                            .font(.system(size: 15))
                            .foregroundStyle(Color.v2Ink)
                            .lineSpacing(15 * 0.4)
                            .scrollContentBackground(.hidden)
                            .scrollDisabled(true)
                            .frame(minHeight: 240)
                            .padding(.horizontal, 19)
                            .padding(.top, 10)
                            .accessibilityLabel("正文")

                        attachmentChips

                        if let errorMessage {
                            HStack(spacing: 12) {
                                Text(errorMessage)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color.deleteRed)
                                Spacer()
                                Button("重试") {
                                    Task { await send() }
                                }
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.v2Accent)
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 24)
                            .padding(.top, 14)
                        }
                    }
                    .padding(.bottom, 110)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            bottomToolbar
        }
        .overlay {
            if showSendAnimation {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Color.v2Ink)
                    .offset(y: planeLifted ? -280 : 0)
                    .opacity(planeLifted ? 0 : 1)
                    .onAppear {
                        withAnimation(.easeInOut(duration: 0.7)) { planeLifted = true }
                    }
            }
        }
        .confirmationDialog("这封信还没发出", isPresented: $showCancelConfirm, titleVisibility: .visible) {
            Button("保留草稿") {
                saveDraftTask?.cancel()
                saveDraft()
                dismiss()
            }
            Button("丢弃草稿", role: .destructive) {
                discardDraft()
                dismiss()
            }
            Button("继续编辑", role: .cancel) {}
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

    // MARK: - 顶栏 / 来自 / 字段行（Compose 稿）

    /// 左 玻璃「取消」胶囊 / 中 标题 / 右 墨色圆形发送钮（纸飞机）。
    private var header: some View {
        HStack {
            Button {
                if hasContent { showCancelConfirm = true } else { dismiss() }
            } label: {
                Text("取消")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.v2Ink)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .adaptiveGlass(in: Capsule())
            }
            .buttonStyle(.plain)
            Spacer()
            Text(screenTitle)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.v2Ink)
            Spacer()
            Button {
                Task { await send() }
            } label: {
                ZStack {
                    Circle().fill(Color.v2Ink)
                    if isSending {
                        ProgressView().tint(Color.v2Background)
                    } else {
                        Image(systemName: "paperplane")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color.v2Background)
                    }
                }
                .frame(width: 36, height: 36)
                .shadow(color: Color(red: 20 / 255, green: 30 / 255, blue: 50 / 255).opacity(0.28), radius: 7, y: 4)
                .opacity(canSend || isSending ? 1 : 0.35)
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("发送")
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    /// 「来自」行：账号色点 + 地址 + 下箭头，点开选发件账号。
    private var fromRow: some View {
        fieldRow("来自") {
            if fromAccounts.isEmpty {
                Text("还没有添加账号，请先去设置里添加。")
                    .font(.system(size: 14))
                    .foregroundStyle(Color.weakText)
            } else {
                Menu {
                    Picker("发件账号", selection: $selectedAccountId) {
                        ForEach(fromAccounts) { account in
                            Text("\(account.displayName)（\(account.emailAddress)）")
                                .tag(UUID?.some(account.id))
                        }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(selectedAccount?.color ?? Color.v2Accent)
                            .frame(width: 8, height: 8)
                        Text(selectedAccount?.emailAddress ?? "请选择")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.v2Ink)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color.weakText)
                    }
                }
                .buttonStyle(.plain)
            }
        } trailing: { EmptyView() }
    }

    /// 一行字段（.fr）：左 44 宽 13 号弱化灰标签，右内容，最小高 46，底部细线。
    /// 没有表单分组线，只有这一道 --line。
    private func fieldRow<Content: View, Trailing: View>(
        _ label: String,
        @ViewBuilder content: () -> Content,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                Text(label)
                    .font(.system(size: 13))
                    .foregroundStyle(Color.weakText)
                    .frame(width: 44, alignment: .leading)
                content()
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(minHeight: 46)
            Rectangle()
                .fill(Color.v2Line)
                .frame(height: 1)
        }
    }

    // MARK: - 附件胶囊 / 底部工具条（Compose 稿）

    /// 已选附件（TASK-052）：胶囊卡片（文件图标 + 名字 + 大小 + ×），可逐个移除。
    @ViewBuilder
    private var attachmentChips: some View {
        if !attachments.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(attachments) { attachment in
                    HStack(spacing: 6) {
                        Image(systemName: "doc")
                            .font(.system(size: 13))
                            .foregroundStyle(Color.v2Ink2)
                        Text(attachment.filename)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color.v2Ink)
                            .lineLimit(1)
                        Text(Self.formattedSize(attachment.data.count))
                            .font(.system(size: 12))
                            .foregroundStyle(Color.weakText)
                        Button {
                            attachments.removeAll { $0.id == attachment.id }
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(Color.weakText)
                                .frame(width: 18, height: 18)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("移除附件\(attachment.filename)")
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 8)
                    .frame(height: 34)
                    .background(Color.v2Chip, in: Capsule())
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            Text("单个附件不超过 10 MB，超大文件请先压缩或换网盘链接。")
                .font(.system(size: 12))
                .foregroundStyle(Color.weakText)
                .padding(.horizontal, 24)
                .padding(.top, 8)
        }
    }

    /// 底部玻璃小工具条：回形针（添加附件）/ 抄送 / 密送 / 右边「草稿已保存 HH:mm」。
    private var bottomToolbar: some View {
        HStack(spacing: 2) {
            Button {
                isShowingFileImporter = true
            } label: {
                Image(systemName: "paperclip")
                    .font(.system(size: 17))
                    .foregroundStyle(Color.v2Ink)
                    .frame(width: 40, height: 40)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加附件")
            toolbarToggle("抄送", isOn: $showCc)
            toolbarToggle("密送", isOn: $showBcc)
            Spacer(minLength: 4)
            if let draftSavedAt {
                Text("草稿已保存 \(Self.clockText(draftSavedAt))")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.weakText)
                    .lineLimit(1)
                    .padding(.trailing, 12)
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(height: 48)
        .adaptiveGlass(in: Capsule())
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func toolbarToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { isOn.wrappedValue.toggle() }
        } label: {
            Text(title)
                .font(.system(size: 13.5, weight: isOn.wrappedValue ? .semibold : .regular))
                .foregroundStyle(isOn.wrappedValue ? Color.v2Ink : Color.v2Ink2)
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(isOn.wrappedValue ? Color.v2Chip : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private static func clockText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 收件人胶囊（TASK-012，TASK-057 抽成三栏共用）

    /// 胶囊 token（20 圆首字母头像 + 名字 + ×）+ 输入框 + 联想列表：
    /// 收件人/抄送/密送三栏同一套写法。
    private func tokenField(recipients: Binding<[ComposeRecipient]>, input: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if !recipients.wrappedValue.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(recipients.wrappedValue) { recipient in
                        HStack(spacing: 6) {
                            Text(Self.initial(of: recipient))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(tokenColor(for: recipient), in: Circle())
                            Text(recipient.displayName)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(Color.v2Ink)
                                .lineLimit(1)
                            Button {
                                recipients.wrappedValue.removeAll { $0.id == recipient.id }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(Color.weakText)
                                    .frame(width: 18, height: 18)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("移除 \(recipient.displayName)")
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 6)
                        .frame(height: 28)
                        .background(Color.v2Chip, in: Capsule())
                    }
                }
            }
            TextField(placeholder, text: input)
                .font(.system(size: 14))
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
                            .font(.system(size: 14))
                            .foregroundStyle(Color.v2Ink)
                        Spacer()
                        Text(contact.address)
                            .font(.system(size: 12))
                            .foregroundStyle(Color.weakText)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private static func initial(of recipient: ComposeRecipient) -> String {
        let source = recipient.displayName.trimmingCharacters(in: .whitespaces)
        guard let first = source.first else { return "?" }
        return String(first).uppercased()
    }

    private func tokenColor(for recipient: ComposeRecipient) -> Color {
        if store.demoMode, let color = DemoAvatarPalette.colors[recipient.name] { return color }
        return SenderAvatarView.color(for: recipient.address)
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
               fromAccounts.contains(where: { $0.id == accountId }) {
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
           fromAccounts.contains(where: { $0.id == accountId }) {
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
            draftSavedAt = nil
            return
        }
        if let data = try? JSONEncoder().encode(draft) {
            UserDefaults.standard.set(data, forKey: Self.draftKey)
            draftSavedAt = Date()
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
        draftSavedAt = nil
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
