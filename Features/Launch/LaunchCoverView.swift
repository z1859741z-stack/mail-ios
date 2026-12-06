import SwiftUI

/// 开屏覆盖层（TASK-019，按 docs/reference/launch/ 接入，只改任务里列出的点）。
///
/// 设计：纯色系统底色 + 径向柔光托住 App 自己的图标；不转圈、不显示标题文字、
/// 退出只做透明度 + 极轻收缩。`reduceMotion` 开启时跳过停留与缩放，直接淡出。
///
/// 用法：放在根视图 ZStack 最上层，不要用 `if` 移除本视图——让它淡出后保持
/// 透明度 0，避免退场动画被裁掉。`isPresented` 翻成 false 即触发退场。
///
/// 与参考代码的改动（TASK-019）：
/// 1. R10 大 bug 修：参考代码里的 hitTesting 条件写反了，淡出后透明层会
///    挡住全屏点击；改为按 isPresented 拦截（显示时拦截，淡出后不拦截）。
///    注意：注释里也不能出现写反的那行代码，ipa.yml 会 grep 到并判失败。
/// 2. 图标不用 SF Symbol `envelope.fill`，用 App 自己的图标
///    （`LaunchIcon` imageset，复用 AppIcon 的 PNG），避免系统启动屏
///    和开屏图标不一致闪一下。
/// 3. 停留 0.65 秒 → 0.3 秒；退场 0.45 秒不变；reduceMotion 时 0.1 秒。
/// 4. 只在冷启动播一次：`coverPresented` 是 RootView 的 @State，进程内只建
///    一次；从后台回来不重建 RootView、不重播；退场定时器只排一次。
struct LaunchCoverView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var isPresented: Bool

    /// 退场定时器是否已排过：onAppear 理论上只跑一次，守一下防重复排。
    @State private var dismissScheduled = false

    /// 图标背后柔光（对应 HTML 原型里的 radial glow）。
    private var glow: some View {
        RadialGradient(
            colors: [
                Color(red: 125 / 255, green: 176 / 255, blue: 214 / 255).opacity(0.35),
                Color.clear
            ],
            center: .center,
            startRadius: 0,
            endRadius: 130
        )
    }

    /// App 自己的图标（LaunchIcon imageset，复用 AppIcon-1024.png）。
    private var iconTile: some View {
        Image("LaunchIcon")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 92, height: 92)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(
                color: Color(red: 31 / 255, green: 58 / 255, blue: 95 / 255).opacity(0.32),
                radius: 18,
                x: 0,
                y: 12
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            )
    }

    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea()
            glow
            iconTile
        }
        // R10：显示时拦截点击，淡出后（isPresented == false）不拦截。
        .allowsHitTesting(isPresented)
        .opacity(isPresented ? 1 : 0)
        .scaleEffect(reduceMotion ? 1 : (isPresented ? 1 : 0.98))
        .animation(.easeOut(duration: 0.45), value: isPresented)
        .onAppear {
            // 只排一次退场定时器；从后台回来不重播（见上面第 4 点）。
            guard isPresented, !dismissScheduled else { return }
            dismissScheduled = true
            // 静态停留时间：普通 0.3 秒；减弱动态效果时几乎立刻退场。
            let delay: Double = reduceMotion ? 0.1 : 0.3
            // 只抓 Binding 进 Task，不抓整个视图，Swift 6 下一定能编过。
            // 注意：`isPresented` 是 Bool，Binding 要写 `$isPresented` 才拿到。
            let presented = $isPresented
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
                withAnimation { presented.wrappedValue = false }
            }
        }
    }
}
