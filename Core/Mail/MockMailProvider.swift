import Foundation
import SwiftUI

/// 假数据实现：3 个假账号（QQ / Gmail / Outlook 各一），共 20 封中英日混合假邮件，
/// 日期分布在最近 7 天。没接真实账号前，UI 就用它。
struct MockMailProvider: MailProvider {
    let accounts: [Account]
    private let messages: [MailMessage]

    init() {
        let qq = Account(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            displayName: "QQ 邮箱",
            emailAddress: "123456789@qq.com",
            type: .qq,
            color: .red
        )
        let gmail = Account(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            displayName: "Gmail",
            emailAddress: "ethan.demo@gmail.com",
            type: .gmail,
            color: .blue
        )
        let outlook = Account(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            displayName: "Outlook",
            emailAddress: "ethan.demo@outlook.com",
            type: .outlook,
            color: .orange
        )
        self.accounts = [qq, gmail, outlook]

        func hoursAgo(_ hours: Double) -> Date {
            Date().addingTimeInterval(-hours * 3600)
        }

        self.messages = [
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "腾讯视频", senderAddress: "service@v.qq.com",
                subject: "您的会员即将到期，记得续费",
                snippet: "尊敬的用户，您的腾讯视频 VIP 会员还有 3 天到期……",
                body: "尊敬的用户：\n\n您的腾讯视频 VIP 会员还有 3 天到期，到期后将无法继续观看会员专享内容。如需继续使用，请及时续费。\n\n感谢您的支持！",
                date: hoursAgo(1), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "GitHub", senderAddress: "noreply@github.com",
                subject: "[mail-ios] A new pull request was opened",
                snippet: "Hark opened a pull request: architecture, CI and TASK-001…",
                body: "Hi,\n\nHark opened a pull request in z1859741z-stack/mail-ios: \"Architecture, CI build check and TASK-001\".\n\nPlease review the changes when you have time.\n\nThanks,\nThe GitHub Team",
                date: hoursAgo(2), isRead: false, isStarred: true
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "Microsoft 365", senderAddress: "no-reply@microsoft.com",
                subject: "Your monthly usage summary is ready",
                snippet: "Here is a summary of your Microsoft 365 usage this month…",
                body: "Hello,\n\nYour Microsoft 365 monthly usage summary is ready. You used OneDrive storage, Outlook mail and Teams meetings this month.\n\nSign in to view the full report.",
                date: hoursAgo(3), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "京东", senderAddress: "jd@jd.com",
                subject: "您的订单已发货，预计明天送达",
                snippet: "您购买的商品已经发出，快递单号 JD123456789……",
                body: "亲爱的用户：\n\n您购买的商品已经发出，快递单号 JD123456789，预计明天送达，请保持电话畅通。\n\n感谢您选择京东！",
                date: hoursAgo(5), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "Apple", senderAddress: "no_reply@email.apple.com",
                subject: "Your Apple ID was used to sign in",
                snippet: "Your Apple ID was used to sign in to iCloud on a new device…",
                body: "Dear customer,\n\nYour Apple ID was used to sign in to iCloud on a new device. If this was you, no action is needed. If you do not recognise this activity, please change your password immediately.",
                date: hoursAgo(8), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "山田太郎", senderAddress: "taro.yamada@example.jp",
                subject: "週末の予定について",
                snippet: "今週末の食事の件ですが、土曜日の夜はいかがでしょうか……",
                body: "こんにちは、\n\n今週末の食事の件ですが、土曜日の夜はいかがでしょうか。場所は新宿駅の近くが便利だと思います。\n\nご返信をお待ちしています。\n\n山田太郎",
                date: hoursAgo(12), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "中国移动", senderAddress: "10086@139.com",
                subject: "11 月话费账单已出，请查收",
                snippet: "尊敬的用户，您 11 月的话费账单已生成，本月消费 49.9 元……",
                body: "尊敬的用户：\n\n您 11 月的话费账单已生成，本月消费 49.90 元，套餐内流量剩余 120GB。账单详情请登录中国移动 App 查看。",
                date: hoursAgo(26), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "Netflix", senderAddress: "info@mailer.netflix.com",
                subject: "New this week: shows we think you will love",
                snippet: "Fresh titles just landed, including a new documentary series…",
                body: "Hi there,\n\nNew titles just landed this week, including a new documentary series and two movies we think you will love.\n\nOpen Netflix to start watching.",
                date: hoursAgo(30), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "LinkedIn", senderAddress: "notifications@linkedin.com",
                subject: "You appeared in 5 searches this week",
                snippet: "Your profile is getting noticed. See who has been viewing it…",
                body: "Hi,\n\nYou appeared in 5 searches this week. Your profile is getting noticed by recruiters in your area.\n\nSee who has been viewing your profile.",
                date: hoursAgo(33), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "哔哩哔哩", senderAddress: "bilibili@bilibili.com",
                subject: "您关注的 UP 主更新了新视频",
                snippet: "您关注的 UP 主刚刚发布了新视频，快来看看吧……",
                body: "亲爱的 B 站用户：\n\n您关注的 UP 主刚刚发布了新视频，标题是《三分钟看懂液态玻璃设计》，快来看看吧！",
                date: hoursAgo(40), isRead: false, isStarred: true
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "佐藤花", senderAddress: "hana.sato@example.jp",
                subject: "旅行の写真を送ります",
                snippet: "先週の京都旅行の写真を送ります。紅葉がとてもきれいでした……",
                body: "おはようございます。\n\n先週の京都旅行の写真を送ります。紅葉がとてもきれいでしたので、ぜひ見てください。\n\nまた一緒に旅行に行きましょう。\n\n佐藤花",
                date: hoursAgo(50), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "Amazon", senderAddress: "shipment-tracking@amazon.com",
                subject: "Your order has shipped",
                snippet: "Good news — your order has shipped and is on its way…",
                body: "Hello,\n\nGood news — your order has shipped and is on its way to you. You can track your package from your Amazon account.\n\nThank you for shopping with us.",
                date: hoursAgo(55), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "12306", senderAddress: "12306@rails.cn",
                subject: "购票成功通知：北京—巴中",
                snippet: "您已成功购买一张火车票，出发时间 12 月 20 日……",
                body: "尊敬的旅客：\n\n您已成功购买一张火车票：北京西—巴中，出发时间 12 月 20 日 08:00，请提前到站取票乘车。\n\n祝您旅途愉快！",
                date: hoursAgo(70), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "Google Drive", senderAddress: "drive-shares-noreply@google.com",
                subject: "Someone shared a document with you",
                snippet: "A colleague shared \"Q4 planning\" with you…",
                body: "Hi,\n\nA colleague shared a document with you: \"Q4 planning\". You can open it in Google Drive and leave comments.\n\nBest regards,\nGoogle Drive",
                date: hoursAgo(80), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "Zoom", senderAddress: "no-reply@zoom.us",
                subject: "Your meeting recording is ready",
                snippet: "The recording for yesterday's team meeting is now available…",
                body: "Hi,\n\nThe recording for yesterday's team meeting is now available. You can watch it or share the link with your team.\n\nThanks,\nZoom",
                date: hoursAgo(90), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: qq.id,
                senderName: "美团", senderAddress: "meituan@meituan.com",
                subject: "您的外卖已送达，祝您用餐愉快",
                snippet: "您的订单已送达，本次消费 32.5 元，欢迎再次光临……",
                body: "亲爱的用户：\n\n您的外卖已送达，本次消费 32.50 元，感谢您的使用，祝您用餐愉快！",
                date: hoursAgo(100), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "Spotify", senderAddress: "no-reply@spotify.com",
                subject: "Your 2026 Wrapped is here",
                snippet: "Your year in music is ready — see your top artists and songs…",
                body: "Hi,\n\nYour 2026 Wrapped is here. Your top artist this year, your most-played song and your total listening minutes are waiting for you.\n\nOpen Spotify to see your Wrapped.",
                date: hoursAgo(110), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "鈴木健一", senderAddress: "kenichi.suzuki@example.jp",
                subject: "会議の日程変更のお知らせ",
                snippet: "来週の会議の日程が変更になりましたので、お知らせします……",
                body: "お世話になっております。\n\n来週の会議の日程が変更になりました。新しい日程は水曜日の午前10時です。ご確認ください。\n\n鈴木健一",
                date: hoursAgo(130), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: gmail.id,
                senderName: "Duolingo", senderAddress: "hello@duolingo.com",
                subject: "You are on a 30-day streak!",
                snippet: "Amazing work! You have practiced for 30 days in a row…",
                body: "Hi,\n\nAmazing work! You have practiced Japanese for 30 days in a row. Keep your streak alive with a quick lesson today.",
                date: hoursAgo(150), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: outlook.id,
                senderName: "Dropbox", senderAddress: "no-reply@dropbox.com",
                subject: "Your storage is almost full",
                snippet: "You have used 90% of your Dropbox storage…",
                body: "Hi,\n\nYou have used 90% of your Dropbox storage. Upgrade your plan or delete some files to free up space.\n\nThanks,\nThe Dropbox Team",
                date: hoursAgo(160), isRead: true, isStarred: false
            ),
        ]
    }

    func fetchInbox() async throws -> [MailMessage] {
        messages.sorted { $0.date > $1.date }
    }

    func fetchBody(id: UUID) async throws -> String {
        guard let message = messages.first(where: { $0.id == id }) else {
            throw MockMailError.messageNotFound
        }
        return message.body
    }
}

private enum MockMailError: Error {
    case messageNotFound
}
