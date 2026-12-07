import Foundation
import SwiftUI

/// 虚构数据实现（TASK-017：演示模式用）。
///
/// 3 个虚构账号（晨光 / 云端 / 白鹭），共 30 封虚构邮件，
/// 中文为主、夹少量英文，日期分布在最近 7 天。
/// 规则（见 docs/design/SPEC.md「演示模式」）：人名、公司名、
/// 邮箱域名全部虚构，不得用真实品牌、真实人名、真实邮箱域名，
/// 域名只用 example.com / example.org。订阅类用群发样地址
/// （news / notify / digest 等本地部分），其余算来信。
struct MockMailProvider: MailProvider {
    let accounts: [Account]
    private let messages: [MailMessage]

    init() {
        let morning = Account(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            displayName: "晨光邮箱",
            emailAddress: "hello@example.com",
            type: .qq,
            color: .red
        )
        let cloud = Account(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            displayName: "云端邮箱",
            emailAddress: "me@example.org",
            type: .gmail,
            color: .blue
        )
        let egret = Account(
            id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            displayName: "白鹭邮箱",
            emailAddress: "hi@example.com",
            type: .outlook,
            color: .orange
        )
        self.accounts = [morning, cloud, egret]

        func hoursAgo(_ hours: Double) -> Date {
            Date().addingTimeInterval(-hours * 3600)
        }

        self.messages = [
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "林小雨", senderAddress: "linxiaoyu@example.com",
                subject: "周末去爬山吗？",
                snippet: "这周六天气不错，西山那边有条新开的步道……",
                body: "你好呀：\n\n这周六天气不错，西山那边有条新开的步道，风景很好，全程大概三个小时。你要不要一起去？\n\n早上八点在地铁口集合，记得带水。\n\n林小雨",
                date: hoursAgo(1), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "陈默", senderAddress: "chenmo@example.com",
                subject: "周三例会纪要",
                snippet: "这次例会定了三件事：下周交初稿、周五前确认名单……",
                body: "大家好：\n\n这次例会定了三件事：下周三之前交初稿；周五之前确认参会名单；下个月的排班表由小王先拟一版。\n\n纪要附在后面，有问题随时找我。\n\n陈默",
                date: hoursAgo(2), isRead: false, isStarred: true
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "晨光日报", senderAddress: "news@example.org",
                subject: "早报：今天多云转晴，气温 12–20 度",
                snippet: "今天白天多云转晴，傍晚风力加大，出门记得带件外套……",
                body: "早上好：\n\n今天白天多云转晴，气温 12–20 度，傍晚风力加大，出门记得带件外套。明天有小雨，洗晒请抓紧今天。\n\n晨光日报",
                date: hoursAgo(3), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "苏晴", senderAddress: "suqing@example.org",
                subject: "生日快乐！",
                snippet: "生日快乐！今年的礼物在路上，明天应该就到了……",
                body: "生日快乐！\n\n今年的礼物在路上，明天应该就到了，是一本你之前提过的画册。晚上有空一起吃个饭吗？我请客。\n\n苏晴",
                date: hoursAgo(4), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "赵天宇", senderAddress: "zhaotianyu@example.com",
                subject: "本周进度表",
                snippet: "附件是这周的进度表，红色的三行是延期的部分……",
                body: "你好：\n\n附件是这周的进度表，红色的三行是延期的部分，主要是等对方确认。下周一上午我们碰一下，看看怎么赶。\n\n赵天宇",
                date: hoursAgo(6), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "云端笔记", senderAddress: "notify@example.com",
                subject: "你的笔记已同步到云端",
                snippet: "刚刚同步了 3 条笔记，最近一次同步在 10 分钟前……",
                body: "你好：\n\n刚刚同步了 3 条笔记，最近一次同步在 10 分钟前，全部完成，没有冲突。你可以在任何设备上查看。\n\n云端笔记",
                date: hoursAgo(7), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "韩冬", senderAddress: "handong@example.org",
                subject: "分享一篇读书笔记",
                snippet: "上周读完的那本书，里面有一章讲时间管理的办法很实用……",
                body: "你好：\n\n上周读完的那本书，里面有一章讲时间管理的办法很实用，我整理了一页笔记发你。核心就一句话：先做最难的那件。\n\n有空聊聊。\n\n韩冬",
                date: hoursAgo(9), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "吴晓晓", senderAddress: "wuxiaoxiao@example.com",
                subject: "旅行照片回来啦",
                snippet: "照片在附件里，两张是在湖边拍的，落日特别好看……",
                body: "你好呀：\n\n照片在附件里，两张是在湖边拍的，落日特别好看；还有一张是早市上拍的，摊主笑得特别开心。\n\n下次一起去！\n\n吴晓晓",
                date: hoursAgo(13), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "旅行手记", senderAddress: "digest@example.org",
                subject: "本周精选：三条适合新手的徒步路线",
                snippet: "这周整理了三条路线，都在两小时车程内，难度不高……",
                body: "你好：\n\n这周整理了三条适合新手的徒步路线，都在两小时车程内，难度不高，沿途都有补给点。第一条最推荐，秋天去最好。\n\n旅行手记",
                date: hoursAgo(15), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "周子航", senderAddress: "zhouzihang@example.com",
                subject: "周六踢球还缺一个人",
                snippet: "这周六下午三点，老地方，还缺一个守门员，你来吗……",
                body: "你好：\n\n这周六下午三点，老地方踢球，还缺一个守门员，你来吗？踢完一起去吃面，我请。\n\n周子航",
                date: hoursAgo(18), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "读书会", senderAddress: "newsletter@example.com",
                subject: "本月书单：五本短篇小说",
                snippet: "这个月我们读短篇小说，选了五本，每本都不厚……",
                body: "你好：\n\n这个月我们读短篇小说，选了五本，每本都不厚，一周读一本刚刚好。第一本是《海边的客栈》，周五晚上一起聊。\n\n读书会",
                date: hoursAgo(21), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "孙悦", senderAddress: "sunyue@example.org",
                subject: "今天试做的食谱，超好吃",
                snippet: "按你上次说的方法试了番茄炖牛腩，肉炖得特别烂……",
                body: "你好呀：\n\n按你上次说的方法试了番茄炖牛腩，肉炖得特别烂，汤也浓。下次你来我家，我做给你吃，记得带米饭。\n\n孙悦",
                date: hoursAgo(24), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "刘星", senderAddress: "liuxing@example.com",
                subject: "老同学聚会定在下周六",
                snippet: "聚会定在下周六晚上六点，地点还是老地方，能来吗……",
                body: "你好：\n\n老同学聚会定在下周六晚上六点，地点还是老地方。好多人都说来，你也来吧，好久没见了。\n\n刘星",
                date: hoursAgo(28), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "社区公告", senderAddress: "alerts@example.org",
                subject: "本周六小区停水通知",
                snippet: "因管道检修，本周六上午 9 点至下午 3 点停水……",
                body: "各位住户：\n\n因管道检修，本周六上午 9 点至下午 3 点停水，请提前储水。给您带来不便，敬请谅解。\n\n社区公告",
                date: hoursAgo(31), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "宋雅", senderAddress: "songya@example.com",
                subject: "钢琴课调到周日上午",
                snippet: "这周的钢琴课改到周日上午十点，老师说曲子练得不错……",
                body: "你好：\n\n这周的钢琴课改到周日上午十点，老师说曲子练得不错，让你把第二段再顺两遍。别忘了带谱子。\n\n宋雅",
                date: hoursAgo(34), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "青云银行", senderAddress: "alerts@example.com",
                subject: "你的月度账单已生成",
                snippet: "本月账单已生成，共消费 1,286 元，明细请登录查看……",
                body: "尊敬的客户：\n\n你的月度账单已生成，本月共消费 1,286 元，明细请登录查看。如有疑问，请致电客服。\n\n青云银行",
                date: hoursAgo(39), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "何佳怡", senderAddress: "hejiayi@example.org",
                subject: "搬家那天能来搭把手吗",
                snippet: "下个月 5 号搬家，东西不多，就几个箱子和一张桌子……",
                body: "你好：\n\n下个月 5 号搬家，东西不多，就几个箱子和一张桌子，两个人一趟就能搬完。中午我请你吃饭，地方你定。\n\n新家的平面图我放在下面了，你看看桌子往哪边放比较合适。能来的话回我一声就行。\n\n何佳怡",
                date: hoursAgo(0.3), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "陆遥", senderAddress: "luyao@example.com",
                subject: "摄影展的票给你留了一张",
                snippet: "下个月的摄影展，我给你留了一张票，周六上午去看……",
                body: "你好：\n\n下个月的摄影展，我给你留了一张票，周六上午去看，展上有几张拍星空的特别好。看完一起去吃午饭。\n\n陆遥",
                date: hoursAgo(48), isRead: true, isStarred: true
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "食谱周刊", senderAddress: "updates@example.org",
                subject: "本周菜谱：三道快手菜",
                snippet: "这周的三道菜都不超过二十分钟，适合下班回家做……",
                body: "你好：\n\n这周的三道快手菜都不超过二十分钟，适合下班回家做：清炒时蔬、番茄炒蛋、凉拌黄瓜。做法都在正文里。\n\n食谱周刊",
                date: hoursAgo(52), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "顾青", senderAddress: "guqing@example.com",
                subject: "最近在看的几本书",
                snippet: "最近看了三本书，一本讲城市历史，一本是散文集……",
                body: "你好：\n\n最近看了三本书，一本讲城市历史，一本是散文集，还有一本是讲手艺人的。散文集最好看，借你。\n\n顾青",
                date: hoursAgo(56), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "速达快递", senderAddress: "noreply@example.com",
                subject: "你的包裹已送达",
                snippet: "你的包裹已放在门口置物架上，取件码 4826……",
                body: "你好：\n\n你的包裹已送达，放在门口置物架上，取件码 4826。如需帮助，请联系客服。\n\n速达快递",
                date: hoursAgo(62), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "许诺", senderAddress: "xunuo@example.org",
                subject: "周末志愿者活动报名",
                snippet: "这周六上午去敬老院，名额还有三个，你报不报名……",
                body: "你好：\n\n这周六上午去敬老院做志愿者，名额还有三个，你报不报名？主要是陪老人聊天，顺便帮忙打扫。\n\n许诺",
                date: hoursAgo(66), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "影音拾光", senderAddress: "mailer@example.org",
                subject: "本周新片推荐",
                snippet: "这周上了三部新片，一部纪录片，两部剧情片……",
                body: "你好：\n\n这周上了三部新片，一部纪录片，两部剧情片。纪录片讲的是高原上的气象站，画面特别干净，推荐先看这部。\n\n影音拾光",
                date: hoursAgo(74), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "蒋文", senderAddress: "jiangwen@example.com",
                subject: "健身打卡第 30 天",
                snippet: "今天是连续打卡第 30 天，体重轻了两公斤，腰围小了一圈……",
                body: "你好：\n\n今天是连续打卡第 30 天，体重轻了两公斤，腰围小了一圈。坚持果然有用，下个月继续。\n\n蒋文",
                date: hoursAgo(78), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "陶然", senderAddress: "taoran@example.com",
                subject: "阳台的番茄熟了",
                snippet: "阳台种的番茄熟了三个，又红又大，你要不要来尝尝……",
                body: "你好呀：\n\n阳台种的番茄熟了三个，又红又大，你要不要来尝尝？再过一周，黄瓜也该熟了。\n\n陶然",
                date: hoursAgo(90), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "天气小站", senderAddress: "auto-weather@example.com",
                subject: "明天降温，记得加衣服",
                snippet: "明天白天最高 14 度，比今天低 6 度，早晚更凉……",
                body: "你好：\n\n明天白天最高 14 度，比今天低 6 度，早晚更凉，出门记得加件衣服。周末会回暖。\n\n天气小站",
                date: hoursAgo(96), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "王磊", senderAddress: "wanglei@example.com",
                subject: "租房合同续签",
                snippet: "合同下个月到期，房东说租金不变，续一年，你看行吗……",
                body: "你好：\n\n租房合同下个月到期，房东说租金不变，续一年。我觉得可以续，你看行吗？行的话我就回复他了。\n\n王磊",
                date: hoursAgo(104), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: egret.id,
                senderName: "Alex Morgan", senderAddress: "alex@example.com",
                subject: "Weekend hiking plan",
                snippet: "The weather looks great this Saturday. Want to hike the north trail…",
                body: "Hi,\n\nThe weather looks great this Saturday. Want to hike the north trail together? It takes about three hours and the view from the top is lovely.\n\nLet me know!\n\nAlex",
                date: hoursAgo(120), isRead: false, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: morning.id,
                senderName: "Sarah Chen", senderAddress: "sarah@example.org",
                subject: "Book club this Friday",
                snippet: "This Friday we are discussing the short story collection…",
                body: "Hi,\n\nThis Friday we are discussing the short story collection. The meeting starts at 7 pm, and I will bring some snacks.\n\nSee you there!\n\nSarah",
                date: hoursAgo(138), isRead: true, isStarred: false
            ),
            MailMessage(
                id: UUID(), accountId: cloud.id,
                senderName: "David Park", senderAddress: "david@example.com",
                subject: "Project update and next steps",
                snippet: "Here is where we are on the project: the draft is done…",
                body: "Hi,\n\nHere is where we are on the project: the draft is done, and we are waiting for feedback on two sections. Next step is the review meeting on Monday.\n\nBest,\nDavid",
                date: hoursAgo(156), isRead: true, isStarred: false
            ),
        ]
    }

    func fetchInbox() async throws -> [MailMessage] {
        messages.sorted { $0.date > $1.date }
    }

    /// Mock 分页（TASK-016）：按内存列表切片，与真实分页同一口径。
    func fetchInboxPage(page: Int, pageSize: Int) async throws -> [MailMessage] {
        let sorted = messages.sorted { $0.date > $1.date }
        let start = page * pageSize
        guard start < sorted.count else { return [] }
        return Array(sorted[start..<min(start + pageSize, sorted.count)])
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
