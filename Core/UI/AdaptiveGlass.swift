import SwiftUI

/// 液态玻璃自适应封装。
///
/// 全工程唯一的 `if #available(iOS 26, *)` 判断点：iOS 26 用原生液态玻璃，
/// iOS 18–25 回退到毛玻璃材质 / 系统描边按钮。其他文件不要直接写
/// `.glassEffect` / `.buttonStyle(.glass)`，一律走这里。
extension View {

    /// 给视图加液态玻璃背景：iOS 26 用 `.glassEffect`，
    /// iOS 18–25 用 `.ultraThinMaterial`。
    @ViewBuilder
    func adaptiveGlass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
    }

    /// 玻璃按钮样式：iOS 26 用 `.glass` / `.glassProminent`，
    /// iOS 18–25 用 `.borderedProminent`。
    @ViewBuilder
    func adaptiveGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }
}
