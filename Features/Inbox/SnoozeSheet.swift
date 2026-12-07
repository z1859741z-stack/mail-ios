import SwiftUI

/// 稍后时间选择（TASK-025 的内容，TASK-008 抽成共用，TASK-067 按 v2
/// Snooze 稿重做：底部浮起圆角面板；收件箱行左滑和详情页底部「稍后」都用它）。
///
/// 本视图自带全屏遮罩（点遮罩取消、下滑超过 80pt 取消），调用方用
/// .overlay 盖在根视图上，不用 .sheet：sheet 做不出稿子里左右各 8pt、
/// 底部 8pt、圆角 34 的浮起面板。
/// 选完调 onPick（调用方负责写缓存 + 关面板），取消调 onCancel。
struct SnoozeSheet: View {
    let message: MailMessage
    var onPick: (MailMessage, Date) -> Void
    var onCancel: () -> Void

    @State private var showCustomPicker = false
    @State private var customDate = Date().addingTimeInterval(3600)
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            // 稿子遮罩 rgba(14,18,28,.28)，点一下取消。
            Color(red: 14 / 255, green: 18 / 255, blue: 28 / 255, opacity: 0.28)
                .ignoresSafeArea()
                .onTapGesture { onCancel() }
            VStack {
                Spacer()
                panel
                    .offset(y: dragOffset)
                    .gesture(dragGesture)
            }
        }
    }

    /// 下滑取消：拖过 80pt 就关，没过就弹回去。
    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { dragOffset = max(0, $0.translation.height) }
            .onEnded {
                if $0.translation.height > 80 {
                    dragOffset = 0
                    onCancel()
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { dragOffset = 0 }
                }
            }
    }

    /// 浮起面板（Snooze 稿）：左右 8pt、底部 8pt、圆角 34、底色
    /// --sheet（浅 白 94% / 深 #222429 94%），阴影朝上。
    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 拖动手柄：36×5 圆角条。
            RoundedRectangle(cornerRadius: 3)
                .fill(Color.separator)
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 14)
            VStack(alignment: .leading, spacing: 3) {
                Text("稍后回来")
                    .font(.system(size: 17, weight: .semibold))
                Text("\(senderDisplayName) · \(message.subject.isEmpty ? "（无主题）" : message.subject)")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.weakText)
                    .lineLimit(1)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
            divider
            optionRow(icon: "moon", title: "今晚", dateText: tonightText) {
                pick(Self.tonight())
            }
            divider
            optionRow(icon: "sunrise", title: "明早", dateText: "明天 8:00") {
                pick(Self.tomorrowMorning())
            }
            divider
            optionRow(icon: "calendar", title: "下周", dateText: nextMondayText) {
                pick(Self.nextMondayMorning())
            }
            divider
            optionRow(icon: "clock", title: "自选时间", dateText: nil, showChevron: true) {
                withAnimation(.easeOut(duration: 0.2)) { showCustomPicker.toggle() }
            }
            if showCustomPicker {
                VStack(alignment: .leading, spacing: 10) {
                    DatePicker(
                        "时间", selection: $customDate,
                        in: Date()...Date().addingTimeInterval(30 * 24 * 3600),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    Button("稍后到这个时间") { pick(customDate) }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.v2Accent)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
            }
            // 脚注分隔线（Snooze 稿：说明文字上方有 border-top，TASK-070）。
            divider
            Text("到点会回到收件箱顶部，并标上「稍后回来」。")
                .font(.system(size: 12))
                .foregroundStyle(Color.weakText)
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 18)
        }
        // 面板底色带系统材质模糊（Snooze 稿 backdrop-filter
        // blur(30px) saturate(1.6)，TASK-070；颜色仍走 --sheet）。
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 34))
        .background(Color.snoozeSheetBackground, in: RoundedRectangle(cornerRadius: 34))
        .clipShape(RoundedRectangle(cornerRadius: 34))
        .shadow(
            color: Color(red: 10 / 255, green: 20 / 255, blue: 40 / 255, opacity: 0.2),
            radius: 40, x: 0, y: -10
        )
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    /// 稿子里的行间细线（--line）。
    private var divider: some View {
        Rectangle()
            .fill(Color.separator)
            .frame(height: 1)
    }

    /// 选项行（Snooze 稿 .opt）：56 高，图标圆 34（底 rgba(110,154,130,.18)、
    /// 图标色 --later），标题 15 中粗，日期 13 弱化灰。
    private func optionRow(
        icon: String, title: String, dateText: String?,
        showChevron: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color.snoozeIconBackground)
                    Image(systemName: icon)
                        .font(.system(size: 20))
                        .foregroundStyle(Color.snoozeLater)
                }
                .frame(width: 34, height: 34)
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.primaryText)
                Spacer()
                if let dateText {
                    Text(dateText)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.weakText)
                }
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.weakText)
                }
            }
            .frame(height: 56)
            .padding(.horizontal, 22)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 发件人名：为空时用地址兜底，和列表行同款。
    private var senderDisplayName: String {
        message.senderName.isEmpty ? message.senderAddress : message.senderName
    }

    /// 今晚的日期文案：21 点前「21:00」，已过 21 点顺延到明天，
    /// 文案跟着变「明天 21:00」（tonight() 的逻辑同款）。
    private var tonightText: String {
        Calendar.current.isDateInToday(Self.tonight()) ? "21:00" : "明天 21:00"
    }

    /// 下周的日期文案：下周一 8:00，稿子示例「12 月 14 日 8:00」。
    private var nextMondayText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M 月 d 日 H:mm"
        return formatter.string(from: Self.nextMondayMorning())
    }

    private func pick(_ date: Date) {
        onPick(message, date)
    }

    /// 今晚 21:00（已过 21 点就顺延到明天 21 点）。
    static func tonight() -> Date {
        let now = Date()
        let todayNine = Calendar.current.date(
            bySettingHour: 21, minute: 0, second: 0, of: now
        ) ?? now
        if todayNine > now { return todayNine }
        return Calendar.current.date(byAdding: .day, value: 1, to: todayNine) ?? todayNine
    }

    /// 明早 8:00。
    static func tomorrowMorning() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    /// 下周一 8:00。
    static func nextMondayMorning() -> Date {
        Calendar.current.nextDate(
            after: Date(),
            matching: DateComponents(hour: 8, minute: 0, weekday: 2),
            matchingPolicy: .nextTime
        ) ?? Date()
    }
}
