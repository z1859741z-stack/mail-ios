# 架构（Hark 维护，Muse 只读）

## 目标
自用 iOS 邮件客户端：统一收件箱管理 QQ 邮箱、Gmail、Outlook；iOS 26 原生液态玻璃；一键/自动翻译（设备端、离线、免费）。只给伊森自己用，侧载安装。

## 技术选型（已定）
- 语言/UI：Swift 6 + SwiftUI，**最低 iOS 26.0**（伊森 2026-12-07 01:50 改定，原为 18.0；不再做 18–25 回退）。iOS 26 上用原生液态玻璃（`.glassEffect`、`.buttonStyle(.glass)` 等），一律包在 `if #available(iOS 26, *)` 里，iOS 18–25 回退到 `.ultraThinMaterial` / `.borderedProminent`；统一封装成 `View.adaptiveGlass()`、`adaptiveGlassButtonStyle()` 之类的工具，别在各处散写判断。NavigationStack、TabView、toolbar 在 26 上自动是玻璃，不用管。
- 工程：XcodeGen（`project.yml`），不提交 `.xcodeproj`。
- 存储：SwiftData（邮件头、正文缓存、账号元数据）。密码/授权码/OAuth token 只进 Keychain，绝不进 SwiftData、日志、仓库。
- 翻译：Apple Translation 框架（`TranslationSession` / `.translationTask`，iOS 18 起可用），设备端离线，不接任何在线翻译 API。
- 纯免费：不引入任何付费服务、付费 SDK 或需要付费账号的依赖。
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
- 最低 iOS 26，直接用 iOS 26 API，不写 `#available` 回退。
- `MailProvider` 协议隔离协议细节，UI 只依赖协议；没接真实账号前用 `MockMailProvider`。
- 所有网络调用 async/await；主线程只做 UI。
- 用户可见文字一律中文。
- 每个 PR 必须通过 `.github/workflows/build.yml`（模拟器编译，不签名）。

## App 图标（伊森 2026-12-06：简约，别太 AI 味）
- v1 出包前必须有图标，由 Muse 在 v1 最后一个任务里顺手做（或单独起一个任务）。
- 风格：扁平极简。纯色底 + 一个几何化信封（或信封+一道折线），线条粗细统一，居中留白充足。不要渐变、发光、3D、阴影、拟物、人物或吉祥物、AI 插画质感。
- 配色：底色一个沉稳主色（如深靛蓝 #1F3A5F 或墨绿），图形纯白；两色以内。
- 用代码画（SVG → 1024×1024 PNG，脚本留在 `tools/icon/`），不用 AI 生图。
- 按 iOS 18 提供浅色 / 深色 / 着色（tinted）三套，放进 Assets.xcassets 的 AppIcon。

## 性能与同步（伊森 2026-12-07 01:58 批准，参考他转来的原型 README 第九节，只取原则）
- 列表只拉元数据（发件人、主题、摘要、日期、标记），分页每页 30 封，滚到底再取；正文、附件进详情才下载。
- 先显示 SwiftData 缓存，后台静默同步；启动一次、回前台一次、下拉刷新；不高频轮询。
- IMAP 拉取、MIME/HTML 解析、摘要生成都在后台执行，主线程只更新 UI。
- 图片：头像与正文图片异步加载，内存 + 磁盘缓存，降采样到显示尺寸；收到内存警告清内存缓存；磁盘缓存设上限并定期清理。
- 附件按需下载，可取消，限制大小。
- 一行邮件最多一层玻璃/模糊，阴影从简。
- 网络失败指数退避重试，不连续重连，失败轻提示不卡界面。
- 冲突规则：服务器为准（别的客户端读过、删过、移过，这边跟着变）；只有 5 秒撤销窗口内尚未提交的本地操作以本地为准。
- 凭据只存 Keychain（已做）。
