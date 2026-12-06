import SwiftUI

/// 设计令牌（TASK-014，docs/design/SPEC.md「设计令牌」）：
/// 颜色只在这里定义，视图里不写死 RGB。
extension Color {
    /// 深浅两套值的语义色。
    private static func dynamic(light: Color, dark: Color) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }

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

    /// 完成灰：浅 #9AA0A6 / 深 #8E9296。
    static let doneGray = dynamic(
        light: Color(red: 0.60, green: 0.63, blue: 0.65),
        dark: Color(red: 0.56, green: 0.57, blue: 0.59)
    )
}
