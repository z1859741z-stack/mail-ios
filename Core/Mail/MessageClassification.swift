import Foundation

/// 邮件分类启发式（本地规则，不调服务器接口）。
///
/// 目前只有「订阅」判定：发件人地址像群发/通知类地址时算订阅，
/// 其余算来信（真人发的）。注意：协议层目前只取信封信息，
/// 不取 `List-Unsubscribe` / `List-Id` 头，所以头判定暂无数据来源；
/// 要按头判定，需协议层先取头（以后任务再做）。
extension MailMessage {

    /// 是否订阅类邮件（通知/营销/Newsletter）。
    var isSubscription: Bool {
        Self.isSubscriptionSender(senderAddress)
    }

    /// 按发件人地址判定：本地部分像群发地址即订阅。
    /// 命中不确定时返回 false（默认算来信，别把正常邮件扔进订阅）。
    static func isSubscriptionSender(_ address: String) -> Bool {
        guard let atIndex = address.firstIndex(of: "@") else { return false }
        let local = String(address[..<atIndex]).lowercased()
        if local.contains("noreply") || local.contains("no-reply") || local.contains("no_reply") {
            return true
        }
        let bulkPrefixes = [
            "donotreply", "do-not-reply", "notify", "notification", "notifications",
            "newsletter", "mailer", "digest", "alerts", "updates", "news",
            "marketing", "promo", "offers", "automated", "auto-",
        ]
        for prefix in bulkPrefixes {
            if local == prefix
                || local.hasPrefix(prefix + "-")
                || local.hasPrefix(prefix + "_")
                || local.hasPrefix(prefix + ".") {
                return true
            }
        }
        return false
    }
}
