import SwiftUI

/// 液态玻璃自适应封装（TASK-015：最低 iOS 26，不再做 18–25 回退）。
///
/// 直接用 iOS 26 原生玻璃：`.glassEffect` / `.buttonStyle(.glass)`。
/// 其他文件不要直接写 `.glassEffect`，一律走这里，保持一处。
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
