import SwiftUI

/// 首页与列表行的入场动画修饰（TASK-019，按 docs/reference/launch/ 接入，
/// 幅度刻意压小，见参考 README「动画节奏」）。
///
/// 幅度：透明度 0→1、上移 6pt、整体缩放 0.985→1；弹簧收尾，不用大弹性。
/// `reduceMotion` 开启时直接显示终态，不做位移与缩放。
/// 底部 Tab 是系统原生 TabView（TASK-015），不加任何入场动画
/// （REGRESSIONS R4 底栏规则）。
extension View {

    /// 通用入场：`appeared` 由根视图的开屏状态控制（开屏退场时翻成 true）；
    /// `delay` 用于分层错开（问候区先出、邮件行随后）。
    func entranceAppear(appeared: Bool, delay: Double = 0) -> some View {
        modifier(EntranceModifier(appeared: appeared, delay: delay))
    }

    /// 邮件行入场：按序号错开，最多排到第 12 行，长列表末尾不等队。
    func rowEntrance(appeared: Bool, index: Int) -> some View {
        let capped = min(index, 12)
        return entranceAppear(appeared: appeared, delay: 0.12 + Double(capped) * 0.03)
    }
}

private struct EntranceModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// App 内减弱动画开关（TASK-012，设置页）：与系统设置是「或」的关系，
    /// 任一开着都直接显示终态。
    @AppStorage("reduceMotion") private var appReduceMotion = false
    let appeared: Bool
    let delay: Double

    private var reduceMotion: Bool { systemReduceMotion || appReduceMotion }

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion || appeared ? 1 : 0)
            .offset(y: reduceMotion ? 0 : (appeared ? 0 : 6))
            .scaleEffect(reduceMotion ? 1 : (appeared ? 1 : 0.985))
            .animation(
                .spring(response: 0.5, dampingFraction: 1).delay(delay),
                value: appeared
            )
    }
}
