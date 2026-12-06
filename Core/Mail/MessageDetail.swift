import Foundation

/// 邮件详情页要的一整套正文数据（TASK-008）：
/// HTML 正文、纯文本正文（翻译/阅读模式用）、内嵌图片、附件、收件人。
/// 只在详情页打开时取，不进列表、不进 SwiftData 缓存；
/// 附件数据只在内存里，点开才写临时文件给 Quick Look。
struct MessageDetail: Sendable {
    /// HTML 正文（有 HTML 邮件时）；纯文本邮件为 nil。
    var htmlBody: String?
    /// 纯文本正文（HTML 邮件是去标签后的文本；纯文本邮件是原文）。
    var plainText: String
    /// 内嵌图片：cid → 解码后的数据。HTML 里的 `cid:xxx` 引用
    /// 详情页替换成 data URL（本地数据，不发起网络请求）。
    var inlineImages: [InlineImage]
    /// 附件：文件名、大小、类型、数据（fetchMessage 已整封取下，
    /// 数据本来就在内存里；点开才写临时文件）。
    var attachments: [MailAttachment]
    /// 收件人地址（To 头）；取不到时详情页显示「我」。
    var to: [String]
    /// 抄送地址（Cc 头）。
    var cc: [String]

    struct InlineImage: Sendable, Hashable {
        /// Content-ID，不带尖括号（与 HTML 里 `cid:xxx` 的 xxx 对应）。
        var contentId: String
        var mimeType: String
        var data: Data
    }

    /// 空详情：取正文失败时显示纯文本 fallback 用。
    static func plainOnly(_ text: String) -> MessageDetail {
        MessageDetail(htmlBody: nil, plainText: text, inlineImages: [], attachments: [], to: [], cc: [])
    }
}

/// 一个附件（TASK-008）：只做展示 + 点开 Quick Look，不改动原数据。
struct MailAttachment: Identifiable, Sendable, Hashable {
    var id: String { filename + "-\(size)" }
    var filename: String
    /// 字节数（BODYSTRUCTURE 报的数；取不到时为 nil，界面显示「大小未知」）。
    var size: Int?
    var mimeType: String
    var data: Data?

    /// 界面显示的大小，如「2.3 MB」「48 KB」；nil 时返回 nil。
    var sizeText: String? {
        guard let size else { return nil }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(size))
    }
}
