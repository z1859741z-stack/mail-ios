import BackgroundTasks
import Foundation
import UserNotifications

/// 后台刷新任务标识：Info.plist 的 BGTaskSchedulerPermittedIdentifiers
/// 和 UIBackgroundModes（fetch）也要登记，见 project.yml。
private let refreshTaskIdentifier = "com.z1859741z.mailapp.refresh"
/// 设置开关的 UserDefaults 键（默认开）。
private let refreshEnabledKey = "backgroundRefreshEnabled"
/// 一次后台刷新最多发几条通知（多了只发最新的几封，免得刷屏）。
private let maxNotificationsPerRefresh = 5

/// BGTask 不是 Sendable，不能把它发进 Task 闭包；包一层
/// @unchecked Sendable，只在主线程（@MainActor 方法里）碰它。
private final class RefreshTaskBox: @unchecked Sendable {
    let task: BGAppRefreshTask
    init(_ task: BGAppRefreshTask) { self.task = task }
}

/// TASK-018：v3 后台刷新（BGAppRefreshTask + 本地通知）。
///
/// 刷新间隔、流量策略走系统调度，不自己保活；App 被杀后下次打开
/// 照常同步（注册在 App 启动时做，缓存里的邮件不会丢）。
/// 通知只含发件人 + 主题，不含正文内容；点通知进对应邮件详情。
@MainActor
final class BackgroundRefreshManager: NSObject, UNUserNotificationCenterDelegate {
    /// 单例本身只是个引用（nonisolated），方法调用都在 @MainActor 里；
    /// 这样非隔离的 register（启动时同步调）也能拿到它。
    nonisolated static let shared = BackgroundRefreshManager()

    nonisolated override init() { super.init() }

    /// 后台刷新开关（默认开）：关了就不注册/调度任务。
    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: refreshEnabledKey) == nil
            ? true
            : UserDefaults.standard.bool(forKey: refreshEnabledKey)
    }

    private var store: MailStore?
    private var refreshTask: Task<Void, Never>?
    private var activeTask: RefreshTaskBox?

    /// App 启动时同步调（MailAppApp.init）：注册后台任务必须在启动
    /// 完成前做；调度与通知授权随后在主线程 Task 里做。
    /// 调度不依赖这里的 store——任务入口直接用注册时传进来的 store，
    /// 所以 App 被系统拉起来跑后台任务时也不会因 store 还没赋值而落空。
    nonisolated static func register(store: MailStore) {
        UNUserNotificationCenter.current().delegate = shared
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: refreshTaskIdentifier, using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            // handle 是非隔离的：BGTask 不能发进 @MainActor 的 Task，
            // 这里直接调，只把装箱后的任务发进主线程。
            BackgroundRefreshManager.shared.handle(task: refreshTask, store: store)
        }
        Task { @MainActor in
            shared.finishSetup(store: store)
        }
    }

    /// 开关变化时调（设置页）：开 → 调度 + 要通知权限；
    /// 关 → 取消已排期的任务（已注册的标识留着，下次开再排）。
    func applyEnabledSetting() {
        if Self.isEnabled {
            schedule()
            requestNotificationAuthorizationIfNeeded()
        } else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshTaskIdentifier)
        }
    }

    private func finishSetup(store: MailStore) {
        self.store = store
        if Self.isEnabled {
            schedule()
            requestNotificationAuthorizationIfNeeded()
        }
    }

    /// 排一次后台刷新：最早 15 分钟后，具体时机由系统定。
    /// 提交失败（比如标识没登记）不报错：下次启动再排。
    /// 不碰实例状态，所以是非隔离的，后台任务入口也能直接调。
    private nonisolated func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// 没问过通知权限时问一次（只在开关开着时调）。
    /// 后台调用时 iOS 会把弹框推迟到 App 下次进前台。
    /// TASK-032：授权要加上 `.badge`，否则 App 图标角标出不来。
    /// 已经授权过的老用户（TASK-032 前只申请了 .alert/.sound，角标
    /// 是关的）：再申请一次，只试一次；系统不弹框就说明得去
    /// 「设置 → 通知 → 邮箱」里手动开角标（真机核实见 TASK-032 汇报）。
    private func requestNotificationAuthorizationIfNeeded() {
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
                return
            }
            guard settings.authorizationStatus == .authorized,
                  settings.badgeSetting == .disabled,
                  !UserDefaults.standard.bool(forKey: "badgeReAuthorizationAttempted") else { return }
            UserDefaults.standard.set(true, forKey: "badgeReAuthorizationAttempted")
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        }
    }

    // MARK: - 后台任务

    /// 后台任务入口：先排下一次（链条不断），再同步一次、发通知。
    /// 非隔离：BGTask 不是 Sendable，不能把它发进 @MainActor 的 Task；
    /// 这里只碰系统 API 和装箱，store 的访问都在主线程 Task 里。
    nonisolated func handle(task: BGAppRefreshTask, store: MailStore) {
        let box = RefreshTaskBox(task)
        schedule()
        Task { @MainActor in
            BackgroundRefreshManager.shared.startRefresh(box: box, store: store)
        }
        task.expirationHandler = { [weak self] in
            Task { @MainActor in self?.expireActiveTask() }
        }
    }

    /// 主线程里真正跑刷新：记下当前任务，同步一次、发通知、收尾。
    private func startRefresh(box: RefreshTaskBox, store: MailStore) {
        self.store = store
        activeTask = box
        refreshTask = Task {
            await self.performRefresh(store: store)
            self.complete(box: box, success: true)
        }
    }

    /// 任务收尾：setTaskCompleted 只调一次，过期和正常完成都走这里认 activeTask。
    private func complete(box: RefreshTaskBox, success: Bool) {
        guard activeTask === box else { return }
        activeTask = nil
        refreshTask = nil
        box.task.setTaskCompleted(success: success)
    }

    /// 系统要收回时间了：取消刷新，本次算失败（下次调度已排好）。
    private func expireActiveTask() {
        refreshTask?.cancel()
        if let box = activeTask {
            complete(box: box, success: false)
        }
    }

    /// 后台刷新一次：拉各账号收件箱第 0 页，新到的未读邮件发本地通知。
    /// 演示模式 / 没加真实账号时不连网、不通知。
    private func performRefresh(store: MailStore) async {
        guard !store.demoMode, !store.accounts.isEmpty else { return }
        let before = store.cachedMessageIds()
        await store.fetchInbox()
        // TASK-032：同步完按缓存未读数更新角标（syncInbox 的 defer 里
        // 已算过一次，这里再调是空操作，只为把后台刷新这条路写明）。
        store.refreshAppBadge()
        let fresh = store.messages
            .filter { !$0.isRead && !before.contains($0.id) }
            .sorted { $0.date > $1.date }
        for message in fresh.prefix(maxNotificationsPerRefresh) {
            postNotification(for: message)
        }
    }

    /// 发一条本地通知：标题是发件人，正文是主题，不含邮件正文内容。
    /// userInfo 带邮件 id，点通知时 InboxView 靠它打开详情。
    private func postNotification(for message: MailMessage) {
        let content = UNMutableNotificationContent()
        content.title = message.senderName.isEmpty ? message.senderAddress : message.senderName
        content.body = message.subject.isEmpty ? "（无主题）" : message.subject
        content.sound = .default
        content.threadIdentifier = message.accountId.uuidString
        content.userInfo = ["messageId": message.id.uuidString]
        let request = UNNotificationRequest(
            identifier: "mail-\(message.id.uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// 点通知：把邮件 id 写进 store，InboxView 看到后打开详情。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        if let idString = response.notification.request.content.userInfo["messageId"] as? String,
           let id = UUID(uuidString: idString) {
            Task { @MainActor in
                BackgroundRefreshManager.shared.store?.pendingDeepLinkMessageId = id
            }
        }
        completionHandler()
    }

    /// 前台收到通知也弹横幅（后台刷新时 App 一般不在前台；真在前台也别静默吞掉）。
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
