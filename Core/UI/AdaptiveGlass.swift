import SwiftUI

/// 液态玻璃自适应封装（TASK-015：最低 iOS 26，不再做 18–25 回退）。
///
/// 直接用 iOS 26 原生玻璃：`.glassEffect` / `.buttonStyle(.glass)`。
/// 其他文件不要直接写 `.glassEffect`，一律走这里，保持一处。
///
/// 玻璃层数（TASK-036 审计，2026-12-07）：全 App 只有这里调
/// `.glassEffect`，每处一层、互不嵌套；邮件行本身零玻璃、零模糊、
/// 零阴影（原生行风格，SPEC）。允许用玻璃的地方只有：
/// 收件箱顶栏两个圆按钮、删除/稍后等轻提示胶囊、详情页顶栏圆按钮/
/// 工具胶囊/底部胶囊/轻提示、空状态图标块；底栏是系统 TabView 自带
/// 玻璃，不归这里管。新加玻璃前先看这张清单，别往行上叠第二层。
extension View {

    /// 给视图加液态玻璃背景（iOS 26 原生 `.glassEffect`）。
    @ViewBuilder
    func adaptiveGlass<S: Shape>(in shape: S) -> some View {
        self.glassEffect(.regular, in: shape)
    }

    /// 玻璃按钮样式（iOS 26 原生 `.glass` / `.glassProminent`）。
    @ViewBuilder
    func adaptiveGlassButtonStyle(prominent: Bool = false) -> some View {
        if prominent {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.glass)
        }
    }
}
