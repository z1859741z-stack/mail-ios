# 架构（Hark 维护，Muse 只读）

## 目标
自用 iOS 邮件客户端：统一收件箱管理 QQ 邮箱、Gmail、Outlook；iOS 26 原生液态玻璃；一键/自动翻译（设备端、离线、免费）。只给伊森自己用，侧载安装。

## 技术选型（已定）
- 语言/UI：Swift 6 + SwiftUI，最低 iOS 26.0。液态玻璃只用系统原生组件（NavigationStack、TabView、toolbar、`.glassEffect`、`.buttonStyle(.glass)`），不自绘假玻璃。
- 工程：XcodeGen（`project.yml`），不提交 `.xcodeproj`。
- 存储：SwiftData（邮件头、正文缓存、账号元数据）。密码/授权码/OAuth token 只进 Keychain，绝不进 SwiftData、日志、仓库。
- 翻译：Apple Translation 框架（`TranslationSession` / `.translationTask`），设备端离线，不接任何在线翻译 API。
- 邮件协议：IMAP（收）+ SMTP（发）。库的选择在 TASK-002 评估后由 Hark 定，TASK-001 不引入任何第三方依赖。

## 目录
```
project.yml
App/            入口、App 级状态
Features/
  Inbox/        统一收件箱、列表、筛选
  Message/      邮件详情、翻译
  Compose/      写信
  Accounts/     添加/管理账号
Core/
  Models/       数据模型（SwiftData）
  Mail/         协议层抽象：MailProvider 协议 + 各实现
  Security/     Keychain 封装
Resources/
```

## 账号接入顺序（路线图）
- v1：QQ 邮箱（imap.qq.com:993 / smtp.qq.com:465，授权码）+ Gmail（imap.gmail.com:993 / smtp.gmail.com:465，应用专用密码）。统一收件箱、读、发、翻译。
- v2：Outlook（outlook.office365.com，必须 OAuth2 XOAUTH2，微软已关基础认证）。
- v3：打磨：分类（人/通知/推广）、搜索、后台刷新、手势、小组件。

## 规矩
- `MailProvider` 协议隔离协议细节，UI 只依赖协议；没接真实账号前用 `MockMailProvider`。
- 所有网络调用 async/await；主线程只做 UI。
- 用户可见文字一律中文。
- 每个 PR 必须通过 `.github/workflows/build.yml`（模拟器编译，不签名）。
