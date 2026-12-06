import Foundation
import SwiftMail

/// 邮箱文件夹角色映射（TASK-013）。
/// 163 / QQ 的文件夹是中文名（已发送 / 草稿箱 / 已删除 / 垃圾邮件），
/// SwiftMail 自带的名字兜底只认英文，且 `Mailbox.Info.name` 是 Modified UTF-7
/// 形式（如 `&XfJT0ZAB-` = 已发送），所以判定前先解码。
/// 顺序：SPECIAL-USE 属性优先（RFC 6154），再按名字。
enum MailboxRole: String, CaseIterable {
    case sent
    case drafts
    case trash
    case junk
    /// 归档：SPECIAL-USE \Archive，或 Gmail 的 \All（All Mail，
    /// 移出 INBOX 就是归档），中文名兜底「已归档/归档」。
    case archive

    /// 界面显示的中文名。
    var displayName: String {
        switch self {
        case .sent: return "已发送"
        case .drafts: return "草稿箱"
        case .trash: return "已删除"
        case .junk: return "垃圾邮件"
        case .archive: return "已归档"
        }
    }
}

enum MailboxFolders {
    /// 判定一个文件夹的角色；都不命中返回 nil（普通文件夹，如 INBOX）。
    static func role(for mailbox: Mailbox.Info) -> MailboxRole? {
        let attributes = mailbox.attributes
        if attributes.contains(.sent) { return .sent }
        if attributes.contains(.drafts) { return .drafts }
        if attributes.contains(.trash) { return .trash }
        if attributes.contains(.junk) { return .junk }
        // Gmail 的 All Mail 带 \All：移进去就是归档（移出 INBOX）。
        if attributes.contains(.archive) { return .archive }
        if attributes.contains(.all) { return .archive }
        return role(forName: mailbox.name)
    }

    /// 只按名字判定：先解 Modified UTF-7，再取最后一段路径比对。
    /// 中文名按包含匹配（`INBOX.已发送` 这种带前缀的也能命中），
    /// 英文名按整段相等匹配，避免 `Sent` 误命中 `Sentimental` 之类的文件夹。
    static func role(forName name: String) -> MailboxRole? {
        let decoded = ModifiedUTF7.decode(name)
        let last = decoded
            .components(separatedBy: CharacterSet(charactersIn: "/."))
            .filter { !$0.isEmpty }
            .last ?? decoded
        let lower = last.lowercased()
        if last.contains("已发送") || last.contains("发件箱")
            || ["sent", "sent messages", "sent items", "sent mail"].contains(lower) {
            return .sent
        }
        if last.contains("草稿") || lower == "drafts" {
            return .drafts
        }
        if last.contains("已删除") || last.contains("废纸篓") || last.contains("回收站")
            || ["trash", "deleted messages", "deleted items"].contains(lower) {
            return .trash
        }
        if last.contains("垃圾")
            || ["junk", "spam", "junk e-mail"].contains(lower) {
            return .junk
        }
        if last.contains("已归档") || last.contains("归档")
            || ["archive", "archives", "all mail"].contains(lower) {
            return .archive
        }
        return nil
    }
}

/// Modified UTF-7（RFC 3501 §5.1.3）：IMAP 协议层文件夹名的编码。
/// 非 ASCII 字符编成 `&` + base64（`,` 代替 `/`，无补位 `=`）+ `-`，
/// `&-` 表示字面 `&`。SwiftMail 的 `Mailbox.Info.name` 只做了 lossy UTF-8，
/// 没有解这一层，中文文件夹名到 App 里还是 `&...-` 形式，所以这里自己解。
enum ModifiedUTF7 {
    static func decode(_ string: String) -> String {
        guard string.contains("&") else { return string }
        var result = ""
        result.reserveCapacity(string.count)
        var index = string.startIndex
        while index < string.endIndex {
            let ch = string[index]
            guard ch == "&" else {
                result.append(ch)
                index = string.index(after: index)
                continue
            }
            let next = string.index(after: index)
            if next < string.endIndex, string[next] == "-" {
                result.append("&")
                index = string.index(after: next)
                continue
            }
            guard let dash = string[next...].firstIndex(of: "-") else {
                result.append(contentsOf: string[index...])
                break
            }
            result.append(decodeChunk(String(string[next..<dash])))
            index = string.index(after: dash)
        }
        return result
    }

    /// 一段 `&...-` 里的 base64 解成 UTF-16BE 再转 String；
    /// 解不开就返回空串（调用方按不命中处理，不崩）。
    private static func decodeChunk(_ chunk: String) -> String {
        var base64 = chunk.replacingOccurrences(of: ",", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64), !data.isEmpty else { return "" }
        var units: [UInt16] = []
        units.reserveCapacity(data.count / 2)
        for i in stride(from: 0, to: data.count - 1, by: 2) {
            units.append(UInt16(data[i]) << 8 | UInt16(data[i + 1]))
        }
        return String(decoding: units, as: UTF16.self)
    }
}
