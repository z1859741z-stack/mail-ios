import SwiftUI

/// 稍后面板（v2 Snooze 稿；TASK-025 的内容，TASK-008 抽成共用：
/// 收件箱行左滑和详情页底部「稍后」都用它）。
/// 底部浮起的圆角面板：标题「稍后回来」+ 发件人 · 主题；
/// 今晚 / 明早 / 下周 / 自选时间四行，每行右边带日期；底下一句说明。
/// 选完调 onPick（调用方负责写缓存 + 关面板），取消调 onCancel（下滑关掉也算取消）。
struct SnoozeSheet: View {
    let message: MailMessage
    var onPick: (MailMessage, Date) -> Void
    var onCancel: () -> Void

    @State private var showCustom = false
    @State private var customDate = Date().addingTimeInterval(3600)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text("稍后回来")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.v2Ink)
                Text("\(message.senderName.isEmpty ? message.senderAddress : message.senderName) · \(message.subject)")
                    .font(.system(size: 13))
                    .foregroundStyle(Color.weakText)
                    .lineLimit(1)
            }
            .padding(.horizontal, 22)
            .padding(.top, 24)
            .padding(.bottom, 14)

            divider
            optionRow(icon: "moon", title: "今晚", detail: Self.detailText(for: Self.tonight())) {
                pick(Self.tonight())
            }
            divider
            optionRow(icon: "sun.max", title: "明早", detail: Self.detailText(for: Self.tomorrowMorning())) {
                pick(Self.tomorrowMorning())
            }
            divider
            optionRow(icon: "calendar", title: "下周", detail: Self.detailText(for: Self.nextMondayMorning())) {
                pick(Self.nextMondayMorning())
            }
            divider
            optionRow(icon: "clock", title: "自选时间", detail: nil, chevron: true) {
                withAnimation(.easeInOut(duration: 0.2)) { showCustom.toggle() }
            }
            if showCustom {
                HStack(spacing: 12) {
                    DatePicker(
                        "时间", selection: $customDate,
                        in: Date()...Date().addingTimeInterval(30 * 24 * 3600),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    Spacer()
                    Button("稍后到这个时间") { pick(customDate) }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.v2Accent)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 8)
            }
            divider
            Text("到点会回到收件箱顶部，并标上「稍后回来」。")
                .font(.system(size: 12))
                .foregroundStyle(Color.weakText)
                .padding(.horizontal, 22)
                .padding(.top, 12)
                .padding(.bottom, 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.height(showCustom ? 430 : 380), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(34)
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.v2Line)
            .frame(height: 1)
    }

    /// 一行选项（.opt）：34 圆淡绿底图标 + 15 中粗标题 + 右侧 13 弱化灰日期，高 56。
    private func optionRow(icon: String, title: String, detail: String?, chevron: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.v2Later)
                    .frame(width: 34, height: 34)
                    .background(Color.laterGreen.opacity(0.18), in: Circle())
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.v2Ink)
                Spacer()
                if let detail {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundStyle(Color.weakText)
                }
                if chevron {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.weakText)
                        .rotationEffect(.degrees(showCustom ? 180 : 0))
                }
            }
            .padding(.horizontal, 22)
            .frame(height: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func pick(_ date: Date) {
        onPick(message, date)
    }

    /// 行右边的日期（稿子：「21:00」「明天 8:00」「12 月 14 日 8:00」）。
    static func detailText(for date: Date) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.dateFormat = "H:mm"
        let time = formatter.string(from: date)
        if calendar.isDateInToday(date) { return time }
        if calendar.isDateInTomorrow(date) { return "明天 \(time)" }
        formatter.dateFormat = "M 月 d 日 H:mm"
        return formatter.string(from: date)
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
