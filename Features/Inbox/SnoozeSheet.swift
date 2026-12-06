import SwiftUI

/// 稍后时间选择 sheet（TASK-025 的内容，TASK-008 抽成共用：
/// 收件箱行左滑和详情页底部「稍后」都用它）。
/// 选完调 onPick（调用方负责写缓存 + 关 sheet），取消调 onCancel。
struct SnoozeSheet: View {
    let message: MailMessage
    var onPick: (MailMessage, Date) -> Void
    var onCancel: () -> Void

    @State private var customDate = Date().addingTimeInterval(3600)

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button("今晚 21:00") { pick(Self.tonight()) }
                    Button("明早 8:00") { pick(Self.tomorrowMorning()) }
                    Button("下周一 8:00") { pick(Self.nextMondayMorning()) }
                }
                Section("自选时间") {
                    DatePicker(
                        "时间", selection: $customDate,
                        in: Date()...Date().addingTimeInterval(30 * 24 * 3600),
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    Button("稍后到这个时间") { pick(customDate) }
                }
            }
            .navigationTitle("稍后")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { onCancel() }
                }
            }
        }
        .presentationDetents([.medium])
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
