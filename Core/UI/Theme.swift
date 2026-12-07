import SwiftUI

/// 设计令牌（docs/design/SPEC.md「设计令牌」）：
/// 颜色、字号、尺寸只在这里定义，视图里不写死 RGB。
/// 浅色 / 深色两套值，`dynamic` 按系统外观切换。
extension Color {
    /// 深浅两套值的语义色。
    private static func dynamic(light: Color, dark: Color) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }

    /// 0–255 的 RGB 写起来短一点。
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> Color {
        Color(red: r / 255, green: g / 255, blue: b / 255, opacity: a)
    }

    // MARK: - 页面

    /// 页面背景：浅 #E7EAF0 / 深 #0E1013。
    static let pageBackground = dynamic(light: rgb(231, 234, 240), dark: rgb(14, 16, 19))

    /// 玻璃底：浅 白 22% / 深 #282A2F 20%。
    static let glassBase = dynamic(light: .white.opacity(0.22), dark: rgb(40, 42, 47, 0.20))

    /// 分隔线：浅 rgba(120,125,135,.14) / 深 白 8%（v2 各稿 --line，TASK-070 对稿统一）。
    static let separator = dynamic(light: rgb(120, 125, 135, 0.14), dark: .white.opacity(0.08))

    // MARK: - 文字

    /// 主文字：浅 #17181A / 深 #ECEDEF。
    static let primaryText = dynamic(light: rgb(23, 24, 26), dark: rgb(236, 237, 239))

    /// 次要文字：浅 #5E6166 / 深 #A9ACB1。
    static let secondaryText = dynamic(light: rgb(94, 97, 102), dark: rgb(169, 172, 177))

    /// 弱化（日期/分组标题）：浅 #686C73 / 深 #8A8E94（v2 稿，
    /// TASK-065：旧 #A4A7AC 对比度太低，见 HARK-NOTES）。
    static let weakText = dynamic(light: rgb(104, 108, 115), dark: rgb(138, 142, 148))

    /// 已读标题：浅 #4B4F55 / 深 #B4B7BC（v2 稿 ink2，
    /// TASK-065：旧值浅 #4B4E53 / 深 #C2C5C9）。
    static let readTitle = dynamic(light: rgb(75, 79, 85), dark: rgb(180, 183, 188))

    /// v2 底色（Main / Detail / Compose 稿 --bg）：浅白 / 深 #0E1013。
    /// v2 收件箱顶部渐变（Main 稿）：浅 #DDE2EB → #EEF0F5 → 白；
    /// 深 #23272F → #16191E → #0E1013。
    static let v2Top1 = dynamic(light: rgb(221, 226, 235), dark: rgb(35, 39, 47))
    static let v2Top2 = dynamic(light: rgb(238, 240, 245), dark: rgb(22, 25, 30))
    static let v2Background = dynamic(light: rgb(255, 255, 255), dark: rgb(14, 16, 19))

    /// 胶囊底（v2 稿 --chip）：浅 rgba(60,70,95,.09) / 深 白 10%。
    static let chipBackground = dynamic(light: rgb(60, 70, 95, 0.09), dark: .white.opacity(0.10))

    /// 写信顶部渐变（Compose 稿）：浅 #E3E7EE → #F1F3F7；
    /// 深 #23272F → #16191E（与收件箱同款深色）。
    static let composeTop1 = dynamic(light: rgb(227, 231, 238), dark: rgb(35, 39, 47))
    static let composeTop2 = dynamic(light: rgb(241, 243, 247), dark: rgb(22, 25, 30))

    /// 图片附件占位卡渐变（Detail 稿里的图片卡底色）：
    /// #1F3A5F → #3C6E8F → #9DBFCB。
    static let imageCardTop = rgb(31, 58, 95)
    static let imageCardMid = rgb(60, 110, 143)
    static let imageCardBottom = rgb(157, 191, 203)

    /// v2 强调蓝（Swipe 稿 --accent）：浅 #2460C4 / 深 #7FB0F5。
    static let v2Accent = dynamic(light: rgb(36, 96, 196), dark: rgb(127, 176, 245))

    /// 设置圆钮蓝渐变（Main 稿）：#CFE6FA → #7DB0E6 → #5E94D6。
    static let settingsGradientTop = rgb(207, 230, 250)
    static let settingsGradientMid = rgb(125, 176, 230)
    static let settingsGradientBottom = rgb(94, 148, 214)
    /// 设置圆钮笑脸描边（Main 稿）：#1E3A64。
    static let settingsFace = rgb(30, 58, 100)

    /// 问候区小色点（Main 稿）：粉 #C9788B / 绿 #7C8A5E /
    /// 橙 #D08A52 / 蓝 #5A7BA3。
    static let greetingDotPink = rgb(201, 120, 139)
    static let greetingDotGreen = rgb(124, 138, 94)
    static let greetingDotOrange = rgb(208, 138, 82)
    static let greetingDotBlue = rgb(90, 123, 163)

    /// 稍后提示条时钟图标（Swipe 稿）：#4F7C64。
    static let snoozeToastIcon = rgb(79, 124, 100)

    /// 稍后弹层底色（Snooze 稿 --sheet）：浅 白 94% / 深 #222429 94%。
    static let snoozeSheetBackground = dynamic(light: .white.opacity(0.94), dark: rgb(34, 36, 41, 0.94))

    /// 稍后弹层选项图标色（Snooze 稿 --later）：浅 #4F7C64 / 深 #8FB8A0。
    static let snoozeLater = dynamic(light: rgb(79, 124, 100), dark: rgb(143, 184, 160))

    /// 稍后弹层选项图标圆底（Snooze 稿）：rgba(110,154,130,.18)，深浅同值。
    static let snoozeIconBackground = rgb(110, 154, 130, 0.18)

    /// 设置页底色（Settings 稿 --bg）：浅 #F4F5F8 / 深 #0E1013。
    static let settingsPageBackground = dynamic(light: rgb(244, 245, 248), dark: rgb(14, 16, 19))

    /// 设置页分组卡片底色（Settings 稿 --card）：浅 白 90% / 深 #2C2E34 70%。
    static let settingsCardBackground = dynamic(light: .white.opacity(0.9), dark: rgb(44, 46, 52, 0.7))

    /// 设置页分组卡片描边（Settings 稿 --cardb）：浅白 / 深 白 8%。
    static let settingsCardBorder = dynamic(light: .white, dark: .white.opacity(0.08))

    /// 设置页开关开启色（Settings 稿 --on）：浅 #2E9E57 / 深 #3DBB6A。
    static let settingsToggleOn = dynamic(light: rgb(46, 158, 87), dark: rgb(61, 187, 106))

    /// 设置页外观三段切换选中段底色（Settings 稿 .seg span.on）：
    /// 浅 --cardb 白 / 深 白 16%（TASK-070 对稿统一）。
    static let settingsSegSelected = dynamic(light: .white, dark: .white.opacity(0.16))

    /// 搜索高亮（TASK-050）：搜索结果里命中词的强调色，只改颜色 + 半粗，
    /// 不用底色，不跳。v2 稿（TASK-067）：mark 用 --accent，和 v2Accent
    /// 同值；Hark 想换品牌蓝时只改这一处。
    static let searchHighlight = Color.v2Accent

    // MARK: - 状态色

    /// 星标金：浅 #D9A441 / 深 #E0B55C。
    static let starGold = dynamic(
        light: Color(red: 0.85, green: 0.64, blue: 0.26),
        dark: Color(red: 0.88, green: 0.71, blue: 0.36)
    )

    /// 稍后绿：浅 #6E9A82 / 深 #8FB8A0。
    static let laterGreen = dynamic(
        light: Color(red: 0.43, green: 0.60, blue: 0.51),
        dark: Color(red: 0.56, green: 0.72, blue: 0.63)
    )

    /// 删除红：浅深同色 #CF3F39（v2 稿 Swipe 左滑删除底色，
    /// TASK-065：旧 #E2554F）。
    static let deleteRed = Color(red: 0.81, green: 0.25, blue: 0.22)

    /// 未读角标：浅深同色 #E2554F（与删除红同值，语义分开）。
    static let unreadBadge = Color(red: 0.89, green: 0.33, blue: 0.31)

    /// 完成灰：浅 #9AA0A6 / 深 #8E9296。
    static let doneGray = dynamic(
        light: Color(red: 0.60, green: 0.63, blue: 0.65),
        dark: Color(red: 0.56, green: 0.57, blue: 0.59)
    )

    // MARK: - 背景光斑

    /// 背景光斑色（SPEC：蓝 #7DB0D6 50%、金 #D9A441 32%、
    /// 绿 #6E9A82 38%、淡紫 #9682D2 28%；深色模式浓度减半）。
    /// `darkFactor` 由调用方按 colorScheme 传 0.5。
    static func spotBlue(darkFactor: CGFloat = 1) -> Color {
        rgb(125, 176, 214, 0.50 * darkFactor)
    }

    static func spotGold(darkFactor: CGFloat = 1) -> Color {
        rgb(217, 164, 65, 0.32 * darkFactor)
    }

    static func spotGreen(darkFactor: CGFloat = 1) -> Color {
        rgb(110, 154, 130, 0.38 * darkFactor)
    }

    static func spotPurple(darkFactor: CGFloat = 1) -> Color {
        rgb(150, 130, 210, 0.28 * darkFactor)
    }
}

/// 字号令牌（v2 稿「设计令牌」，TASK-065/066 更新）：发件人 14.5 中粗；
/// 列表标题 15；摘要 14；日期 12；分组标题 13 半粗；详情主题 20 半粗行高 1.35；
/// 详情正文 16 行高 1.65。
enum ThemeFont {
    static let senderName = Font.system(size: 14.5, weight: .medium)
    static let listTitle = Font.system(size: 15)
    static let snippet = Font.system(size: 14)
    static let dateText = Font.system(size: 12)
    static let sectionTitle = Font.system(size: 13, weight: .semibold)
    static let detailSubject = Font.system(size: 20, weight: .semibold)
    static let detailBody = Font.system(size: 16)

    /// 详情主题行高 1.35 → 额外行距。
    static let detailSubjectLineSpacing: CGFloat = 20 * 0.35
    /// 详情正文行高 1.65 → 额外行距。
    static let detailBodyLineSpacing: CGFloat = 16 * 0.65
}

/// 尺寸令牌（SPEC「设计令牌」）。
enum ThemeSize {
    /// 头像 42–44 圆。
    static let avatar: CGFloat = 44
    /// 顶栏/详情圆按钮 40。
    static let roundButton: CGFloat = 40
    /// Tab 胶囊圆角 28。
    static let tabCapsuleCorner: CGFloat = 28
    /// 列表左右边距 20。
    static let listMargin: CGFloat = 20
    /// 头像与文字间距 12（v2 Detail 稿 gap 12，TASK-070 对稿统一）。
    static let avatarTextSpacing: CGFloat = 12
    /// 图片块/操作容器圆角 16–18。
    static let cardCorner: CGFloat = 16
}

/// 页面背景：底色 + 4 个柔和径向光斑（SPEC「设计令牌」），
/// 玻璃透出光斑。深色模式光斑浓度减半。
struct ThemeBackgroundSpots: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let factor: CGFloat = colorScheme == .dark ? 0.5 : 1
        ZStack {
            Color.pageBackground
            // 蓝左上、金右上、绿左下、淡紫右下，各约半屏宽。
            RadialGradient(
                colors: [Color.spotBlue(darkFactor: factor), .clear],
                center: .init(x: 0.1, y: 0.05), startRadius: 0, endRadius: 320
            )
            RadialGradient(
                colors: [Color.spotGold(darkFactor: factor), .clear],
                center: .init(x: 0.95, y: 0.12), startRadius: 0, endRadius: 280
            )
            RadialGradient(
                colors: [Color.spotGreen(darkFactor: factor), .clear],
                center: .init(x: 0.05, y: 0.85), startRadius: 0, endRadius: 300
            )
            RadialGradient(
                colors: [Color.spotPurple(darkFactor: factor), .clear],
                center: .init(x: 0.95, y: 0.9), startRadius: 0, endRadius: 280
            )
        }
        .ignoresSafeArea()
    }
}

/// 外观模式（TASK-012，设置页「外观」）：跟随系统 / 浅色 / 深色，
/// 存 UserDefaults "appearance"，根视图据此定 preferredColorScheme。
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// 底部渐隐遮罩（v2 各稿）：贴底边，底下 30% 高度是纯底色、
/// 向上渐隐到透明；盖在列表内容之上、浮动底栏/胶囊之下，
/// 不拦截触摸。Main / Search 稿 130、Detail 稿 150
///（Swipe 稿 160 是同一屏、含 toast 时的画法，本轮按 Main 稿 130）。
struct BottomFadeView: View {
    let height: CGFloat

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color.v2Background, location: 0),
                .init(color: Color.v2Background, location: 0.3),
                .init(color: Color.clear, location: 1),
            ],
            startPoint: .bottom, endPoint: .top
        )
        .frame(height: height)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .allowsHitTesting(false)
    }
}
