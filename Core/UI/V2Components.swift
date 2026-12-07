import SwiftUI

/// v2 设计稿共用小部件（docs/design/v2/）：设置圆钮的笑脸、
/// 底部撤销提示条、胶囊按钮。只在主 App 用，小组件不编这个文件。

/// 笑脸线条（Main / Settings 稿的设置圆钮）：viewBox 24，
/// 两只眼 M8.5 9.5v1.5 / M15.5 9.5v1.5，嘴 M8.5 14.5 c1.8 1.8 5.2 1.8 7 0。
struct SmileFaceShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 24
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * s, y: rect.minY + y * s)
        }
        var path = Path()
        path.move(to: p(8.5, 9.5))
        path.addLine(to: p(8.5, 11))
        path.move(to: p(15.5, 9.5))
        path.addLine(to: p(15.5, 11))
        path.move(to: p(8.5, 14.5))
        path.addCurve(to: p(15.5, 14.5), control1: p(10.3, 16.3), control2: p(13.7, 16.3))
        return path
    }
}

/// 设置圆钮 / 设置页头像：蓝色径向渐变圆 + 深蓝笑脸。
struct SmileBadge: View {
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        stops: [
                            .init(color: Color(red: 207 / 255, green: 230 / 255, blue: 250 / 255), location: 0),
                            .init(color: Color(red: 125 / 255, green: 176 / 255, blue: 230 / 255), location: 0.6),
                            .init(color: Color(red: 94 / 255, green: 148 / 255, blue: 214 / 255), location: 1),
                        ],
                        center: UnitPoint(x: 0.35, y: 0.3),
                        startRadius: 0, endRadius: size * 0.75
                    )
                )
                .shadow(color: Color(red: 80 / 255, green: 130 / 255, blue: 200 / 255).opacity(0.35), radius: 5, y: 2)
            SmileFaceShape()
                .stroke(
                    Color(red: 30 / 255, green: 58 / 255, blue: 100 / 255),
                    style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
                )
                .frame(width: size * 0.53, height: size * 0.53)
        }
        .frame(width: size, height: size)
    }
}

/// 底部撤销提示条（Swipe 稿）：左右 24 的玻璃长条，高 44，
/// 左边小图标 + 13 号字，右边「撤销」小胶囊（蓝色加粗）。
/// 没有撤销时只显示文字。
struct V2UndoToast: View {
    let icon: String?
    var iconColor: Color = .v2Later
    let text: String
    var undo: (() -> Void)?

    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(iconColor)
            }
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.v2Ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let undo {
                Button("撤销", action: undo)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.v2Accent)
                    .padding(.horizontal, 13)
                    .frame(height: 32)
                    .background(Color.v2Chip, in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(height: 44)
        .adaptiveGlass(in: Capsule())
        .padding(.horizontal, 24)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// 设计稿里虚构人物/订阅号的头像色（演示模式专用，按发件人名匹配）。
/// 只放虚构名字，绝不放真实人名。
enum DemoAvatarPalette {
    private static func hex(_ value: UInt32) -> Color {
        Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    static let colors: [String: Color] = [
        "何佳怡": hex(0xC9788B), "周子航": hex(0x8A7DB8), "速达快递": hex(0xD08A52),
        "晨光日报": hex(0x7C8A5E), "食谱周刊": hex(0xB5675A), "影音拾光": hex(0x5E9C94),
        "青云银行": hex(0x5A7BA3), "读书会": hex(0x7B7F8A), "旅行手记": hex(0x8A7DB8),
        "社区公告": hex(0x9A8466), "天气小站": hex(0x5A8FB0), "云端笔记": hex(0x6E8A7C),
        "苏晴": hex(0x5E9C94), "赵天宇": hex(0x6C8EBF), "志愿者协会": hex(0x7C8A5E),
    ]
}
