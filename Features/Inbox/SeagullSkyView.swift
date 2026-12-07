import SwiftUI

/// 一只海鸥的剪影：两道弧线，flap 越大翅膀扬得越高。
/// flap: 0 = 滑翔（翅膀放平），1 = 扇到最高。
struct SeagullShape: Shape {
    var flap: CGFloat = 0.3

    func path(in rect: CGRect) -> Path {
        let w = rect.width / 2
        let h = rect.height * (0.15 + 0.85 * flap)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addQuadCurve(
            to: CGPoint(x: rect.midX, y: rect.midY),
            control: CGPoint(x: rect.midX - w / 2, y: rect.midY - h)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.midY),
            control: CGPoint(x: rect.midX + w / 2, y: rect.midY - h)
        )
        return path
    }
}

/// 顶部两只小海鸥：只在顶栏/问候区这一条飞，不进列表区。
/// 两只错开相位、一大一小（有远近感），沿平滑弧线绕一圈循环，
/// 翅膀扇动 + 偶尔滑翔，速度慢、不抢眼。
/// 减弱动态效果时停在静止姿态；低电量模式降帧（0.25 秒一帧）。
struct SeagullSkyView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 海鸥颜色（v2 Main 稿 --gull，TASK-070 对稿统一）：
    /// 浅 rgba(130,150,180,.55) / 深 白 40%。动画轨迹与大小不动。
    private var gullColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.4)
            : Color(red: 130 / 255, green: 150 / 255, blue: 180 / 255).opacity(0.55)
    }

    var body: some View {
        if reduceMotion {
            Canvas { context, size in
                drawGull(in: &context, size: size, u: 0.30, scale: 1.0, flap: 0.3)
                drawGull(in: &context, size: size, u: 0.68, scale: 0.7, flap: 0.2)
            }
        } else {
            TimelineView(.animation(minimumInterval: ProcessInfo.processInfo.isLowPowerModeEnabled ? 0.25 : nil)) { timeline in
                Canvas { context, size in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    drawGull(in: &context, size: size, u: position(at: t, phase: 0.0), scale: 1.0, flap: flap(at: t, phase: 0.0))
                    drawGull(in: &context, size: size, u: position(at: t, phase: 0.55), scale: 0.7, flap: flap(at: t, phase: 0.55))
                }
            }
        }
    }

    /// 横穿一圈约 28 秒；u 超出 [0, 1] 时在两端淡出。
    private func position(at time: TimeInterval, phase: Double) -> Double {
        let cycle = 1.2
        var u = (time / 28.0 + phase).truncatingRemainder(dividingBy: cycle)
        if u < 0 { u += cycle }
        return u - 0.1
    }

    /// 扇翅：平时按正弦扇，约每 12 秒滑翔一段（翅膀放平）。
    private func flap(at time: TimeInterval, phase: Double) -> CGFloat {
        let gliding = sin(time * 0.5 + phase * 6.0) > 0.55
        if gliding { return 0.12 }
        return 0.3 + 0.7 * abs(sin(time * 6.0 + phase * 9.0))
    }

    private func drawGull(in context: inout GraphicsContext, size: CGSize, u: Double, scale: CGFloat, flap: CGFloat) {
        let width = 30 * scale
        let height = 12 * scale
        let x = size.width * u
        // 弧线轨迹：中间略高，两端略低。
        let y = size.height * 0.38 + sin(max(0, min(1, u)) * .pi) * size.height * 0.18
        // 两端淡入淡出。
        let edgeFade = min(1, max(0, min(u / 0.08, (1 - u) / 0.08)))
        guard edgeFade > 0 else { return }
        var gullContext = context
        gullContext.opacity = edgeFade
        let rect = CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
        gullContext.stroke(
            SeagullShape(flap: flap).path(in: rect),
            with: .color(gullColor),
            lineWidth: 1.8
        )
    }
}
