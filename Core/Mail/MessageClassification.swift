import Foundation

/// 邮件分类（TASK-010）：人 / 通知 / 推广 + 全部（只用于 UI 筛选）。
/// 本地启发式规则，不调服务器接口；命中不确定时默认归「人」，
/// 别把正常邮件扔进推广。
enum MailCategory: String, CaseIterable, Identifiable {
    case all
    case personal
    case notification
    case promotion

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .personal: return "人"
        case .notification: return "通知"
        case .promotion: return "推广"
        }
    }
}

/// 邮件分类启发式（本地规则，不调服务器接口）。
///
/// 「订阅」判定有四个信号，任一命中即订阅：带 `List-Unsubscribe` 头
///（TASK-037）、带 `List-Id` 头、Precedence: bulk 头（TASK-039），
///或发件人地址像群发/通知类地址（noreply 等，见 isSubscriptionSender，
///TASK-039 核实过：noreply 本来就已覆盖，不用另加）。
extension MailMessage {

    /// 是否订阅类邮件（通知/营销/Newsletter）。
    var isSubscription: Bool {
        hasListUnsubscribe || hasListId || hasPrecedenceBulk
            || Self.isSubscriptionSender(senderAddress)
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

    // MARK: - 三分类（TASK-010：人 / 通知 / 推广）

    /// 按任务文件顺序判定（先命中的为准）：
    /// 1. 发件人在「已回复过的地址」里 → 人（通讯录暂无数据源，
    ///    用已发送记录的收件人代替，见调用方传的 repliedAddresses）。
    /// 2. 发件本地部分像营销/订阅（newsletter、marketing、promo…）→ 推广。
    /// 3. 发件本地部分像系统通知（noreply、notify、verify…）→ 通知。
    /// 4. 发件域名是银行、运营商、电商订单/物流、系统通知类 → 通知。
    /// 5. 其余群发地址（isSubscriptionSender）→ 推广。
    /// 6. 带 List-Unsubscribe / List-Id / Precedence: bulk 头 → 推广
    ///    （TASK-037、TASK-039：放最后，只提拔之前都没命中的邮件；
    ///    银行/运营商通知即使带这些头也仍是通知，已回复过的地址仍是人，
    ///    别把正常邮件扔进推广）。
    /// 7. 都不命中 → 人（默认归人，别把正常邮件扔进推广）。
    func category(repliedAddresses: Set<String>) -> MailCategory {
        let address = senderAddress.lowercased()
        if repliedAddresses.contains(address) { return .personal }
        guard let atIndex = address.firstIndex(of: "@") else { return .personal }
        let local = String(address[..<atIndex])
        let domain = String(address[address.index(after: atIndex)...])
        if Self.isMarketingLocalPart(local) { return .promotion }
        if Self.isNotificationLocalPart(local) { return .notification }
        if Self.isNotificationDomain(domain) { return .notification }
        if Self.isSubscriptionSender(senderAddress) { return .promotion }
        if hasListUnsubscribe || hasListId || hasPrecedenceBulk { return .promotion }
        return .personal
    }

    /// 营销/订阅类本地部分：newsletter、marketing、promo、offers、
    /// digest、news、deals、coupon、sale、ads、promo…命中即推广。
    private static func isMarketingLocalPart(_ local: String) -> Bool {
        let parts = [
            "newsletter", "marketing", "promo", "promotion", "offers",
            "digest", "deals", "coupon", "coupons", "sale", "sales",
            "ads", "ad-", "news", "update", "updates", "weekly",
            "monthly", "bulletin", "magazine",
        ]
        return parts.contains { local == $0 || local.hasPrefix($0 + "-")
            || local.hasPrefix($0 + "_") || local.hasPrefix($0 + ".") }
    }

    /// 系统通知类本地部分：noreply、notify、notification、alerts、
    /// verify、verification、security、service、support、
    /// account、billing、system、admin、postmaster、mailer-daemon、
    /// reminder…命中即通知（不是推广）。
    private static func isNotificationLocalPart(_ local: String) -> Bool {
        let parts = [
            "noreply", "no-reply", "no_reply", "donotreply", "do-not-reply",
            "notify", "notification", "notifications", "alerts", "alert",
            "verify", "verification", "security", "service", "support",
            "account", "billing", "system", "admin", "postmaster",
            "mailer-daemon", "reminder", "reminders",
        ]
        return parts.contains { local == $0 || local.hasPrefix($0 + "-")
            || local.hasPrefix($0 + "_") || local.hasPrefix($0 + ".") }
    }

    /// 通知类域名（银行、运营商、电商订单/物流、系统通知）：
    /// 域名或其父域名命中即通知。注意：gmail.com / qq.com 这类
    /// 个人邮箱域名不在表里，真人用这些域名发来的仍算人。
    private static func isNotificationDomain(_ domain: String) -> Bool {
        let domains: Set<String> = [
            // 银行
            "icbc.com.cn", "ccb.com", "abcchina.com", "bankofchina.com",
            "cmbchina.com", "bankcomm.com", "citicbank.com", "cmbc.com.cn",
            "cib.com.cn", "pingan.com", "spdb.com.cn", "psbc.com",
            "cebbank.com", "hxb.com.cn", "unionpay.com", "95559.com.cn",
            // 运营商
            "10086.cn", "chinamobile.com", "chinaunicom.com", "chinatelecom.cn",
            "10010.com", "189.cn", "ct10000.com",
            // 电商订单 / 物流
            "jd.com", "taobao.com", "tmall.com", "pinduoduo.com",
            "meituan.com", "ele.me", "dianping.com", "sf-express.com",
            "yto.net.cn", "zto.com", "yundaex.com", "sto.cn", "deppon.com",
            "jdl.com", "cainiao.com", "alipay.com", "wechat.com",
            "weixin.qq.com", "tenpay.com",
            // 系统通知
            "apple.com", "icloud.com", "microsoft.com", "outlook.com",
            "google.com", "github.com", "steamgames.com",
        ]
        // 精确或父域名匹配：mail.icbc.com.cn 也算 icbc.com.cn。
        return domains.contains { domain == $0 || domain.hasSuffix("." + $0) }
    }
}
