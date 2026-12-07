import Foundation

/// 网易邮箱按后缀连各自服务器（TASK-043，第 4 版审查发现的 bug）：
/// 之前 `.netease` 统一连 imap/smtp.163.com，@126.com、@yeah.net 账号
/// 用 163 主机名会登录失败。三个后缀各连各的服务器（端口不变）：
/// @163.com → imap/smtp.163.com；@126.com → imap/smtp.126.com；
/// @yeah.net → imap/smtp.yeah.net。IMAP 993、SMTP 465，都是隐式 TLS。
///
/// 这是唯一一份后缀→服务器映射：IMAP 收信、SMTP 发信、已发送 APPEND、
/// 后台刷新、验证登录、添加账号页的显示都调这里，不要各写一份。
/// 主机名来源：多家独立资料一致（见任务汇报）；未知后缀默认走 163
///（和修之前一样；AddAccountView 只认这三个后缀才建网易账号）。
enum NeteaseHosts {

    /// 后缀对应的域名：163.com / 126.com / yeah.net；未知默认 163.com。
    static func domain(for emailAddress: String) -> String {
        let lower = emailAddress.lowercased().trimmingCharacters(in: .whitespaces)
        if lower.hasSuffix("@126.com") { return "126.com" }
        if lower.hasSuffix("@yeah.net") { return "yeah.net" }
        return "163.com"
    }

    /// IMAP：imap.<域名>:993。
    static func imap(for emailAddress: String) -> (host: String, port: Int) {
        ("imap." + domain(for: emailAddress), 993)
    }

    /// SMTP：smtp.<域名>:465。
    static func smtp(for emailAddress: String) -> (host: String, port: Int) {
        ("smtp." + domain(for: emailAddress), 465)
    }
}
