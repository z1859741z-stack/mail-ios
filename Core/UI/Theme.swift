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

    /// 分隔线：浅 rgba(120,125,135,.16) / 深 白 9%。
    static let separator = dynamic(light: rgb(120, 125, 135, 0.16), dark: .white.opacity(0.09))

    // MARK: - 文字

    /// 主文字：浅 #17181A / 深 #ECEDEF。
    static let primaryText = dynamic(light: rgb(23, 24, 26), dark: rgb(236, 237, 239))

    /// 次要文字：浅 #5E6166 / 深 #A9ACB1。
    static let secondaryText = dynamic(light: rgb(94, 97, 102), dark: rgb(169, 172, 177))

    /// 弱化（日期/分组标题）：v2 稿加深为 浅 #686C73 / 深 #8A8E94
    ///（旧 #A4A7AC 对比度太低，见 docs/design/v2/HARK-NOTES.md）。
    static let weakText = dynamic(light: rgb(104, 108, 115), dark: rgb(138, 142, 148))

    /// 已读标题：浅 #4B4E53 / 深 #C2C5C9。
    static let readTitle = dynamic(light: rgb(75, 78, 83), dark: rgb(194, 197, 201))

    /// 搜索高亮（TASK-050）：搜索结果里命中词的强调色；系统强调蓝，
    /// 深浅自适应，只改颜色 + 半粗，不用底色，不跳。
    /// Hark 想换品牌蓝时只改这一处。
    static let searchHighlight = Color.v2Accent

    // MARK: - v2 设计稿令牌（docs/design/v2/*.dc.html 的 .p / .p.dark 变量）

    /// --bg：浅 #FFFFFF / 深 #0E1013。
    static let v2Background = dynamic(light: rgb(255, 255, 255), dark: rgb(14, 16, 19))
    /// --ink：浅 #17181A / 深 #ECEDEF。
    static let v2Ink = dynamic(light: rgb(23, 24, 26), dark: rgb(236, 237, 239))
    /// --ink2：浅 #4B4F55 / 深 #B4B7BC。
    static let v2Ink2 = dynamic(light: rgb(75, 79, 85), dark: rgb(180, 183, 188))
    /// --line：浅 rgba(120,125,135,.14) / 深 白 8%。
    static let v2Line = dynamic(light: rgb(120, 125, 135, 0.14), dark: .white.opacity(0.08))
    /// --chip：浅 rgba(60,70,95,.09) / 深 白 10%。
    static let v2Chip = dynamic(light: rgb(60, 70, 95, 0.09), dark: .white.opacity(0.10))
    /// --accent：浅 #2460C4 / 深 #7FB0F5。
    static let v2Accent = dynamic(light: rgb(36, 96, 196), dark: rgb(127, 176, 245))
    /// --top1 / --top2：顶部淡灰渐变。
    static let v2Top1 = dynamic(light: rgb(221, 226, 235), dark: rgb(35, 39, 47))
    static let v2Top2 = dynamic(light: rgb(238, 240, 245), dark: rgb(22, 25, 30))
    /// 稍后面板图标色 --later：浅 #4F7C64 / 深 #8FB8A0。
    static let v2Later = dynamic(light: rgb(79, 124, 100), dark: rgb(143, 184, 160))
    /// 左滑删除：#CF3F39（Swipe 稿）。
    static let v2SwipeDelete = rgb(207, 63, 57)
    /// 设置页底色 --bg：浅 #F4F5F8 / 深 #0E1013。
    static let v2SettingsBackground = dynamic(light: rgb(244, 245, 248), dark: rgb(14, 16, 19))
    /// 设置页卡片 --card / --cardb。
    static let v2Card = dynamic(light: .white.opacity(0.9), dark: rgb(44, 46, 52, 0.7))
    static let v2CardBorder = dynamic(light: .white, dark: .white.opacity(0.08))
    /// 设置页三段切换选中段：浅 白 / 深 白 16%。
    static let v2SegmentSelected = dynamic(light: .white, dark: .white.opacity(0.16))
    /// 开关绿 --on：浅 #2E9E57 / 深 #3DBB6A。
    static let v2On = dynamic(light: rgb(46, 158, 87), dark: rgb(61, 187, 106))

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

    /// 删除红：浅深同色 #E2554F。
    static let deleteRed = Color(red: 0.89, green: 0.33, blue: 0.31)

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

/// 字号令牌（SPEC「设计令牌」）：发件人 15 半粗；列表标题 15；
/// 摘要 14；日期 12；分组标题 13 半粗；详情主题 23 半粗行高 1.3；
/// 详情正文 16 行高 1.65。
enum ThemeFont {
    static let senderName = Font.system(size: 15, weight: .semibold)
    static let listTitle = Font.system(size: 15)
    static let snippet = Font.system(size: 14)
    static let dateText = Font.system(size: 12)
    static let sectionTitle = Font.system(size: 13, weight: .semibold)
    static let detailSubject = Font.system(size: 23, weight: .semibold)
    static let detailBody = Font.system(size: 16)

    /// 详情主题行高 1.3 → 额外行距。
    static let detailSubjectLineSpacing: CGFloat = 23 * 0.3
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
    /// 头像与文字间距 13。
    static let avatarTextSpacing: CGFloat = 13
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

/// v2 稿页面背景：顶部 --top1 → --top2（topStop）→ --bg（bgStop）的淡灰渐变。
/// 收件箱/搜索 15% / 38%，写信 10% / 26%。
struct V2PageBackground: View {
    var topStop: CGFloat = 0.15
    var bgStop: CGFloat = 0.38
    var base: Color = .v2Background

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: .v2Top1, location: 0),
                .init(color: .v2Top2, location: topStop),
                .init(color: base, location: bgStop),
            ],
            startPoint: .top, endPoint: .bottom
        )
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
