import SwiftUI
import UserNotifications

final class AlertDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var openAgenda = false

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                             didReceive response: UNNotificationResponse) async {
        guard response.notification.request.identifier.hasPrefix(AlertSchedule.prefix),
              response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        await MainActor.run { openAgenda = true }
    }
}

@MainActor
final class FollowUpNotifications: ObservableObject {
    @Published private(set) var notice: String?
    private var next: AlertSchedule?
    private var syncing = false

    static func authorize() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined: return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        default: return false
        }
    }

    // 한 번에 한 작업만 실행해 미루기와 완료가 연달아 일어나도 마지막 상태로 맞춘다.
    func refresh(_ schedule: AlertSchedule) {
        next = schedule
        guard !syncing else { return }
        syncing = true
        Task {
            while let snapshot = next {
                next = nil
                let warning = await apply(snapshot)
                if next == nil { notice = warning }
            }
            syncing = false
        }
    }

    private func apply(_ schedule: AlertSchedule) async -> String? {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier)
        let now = Date.now
        let expired = schedule.obsolete(in: pending, now: now)
        if !expired.isEmpty { center.removePendingNotificationRequests(withIdentifiers: expired) }

        let valid = Set(schedule.requests.map(\.identifier))
        let old = await center.deliveredNotifications().map(\.request.identifier).filter {
            $0.hasPrefix(AlertSchedule.prefix) && !valid.contains($0)
        }
        if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }

        let requests = schedule.upcoming(now: now)
        guard !requests.isEmpty else { return nil }
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: break
        default: return "알림이 꺼져 있어요. 설정에서 또봐의 알림을 허용해 주세요."
        }

        let content = UNMutableNotificationContent()
        content.title = "또봐"
        content.body = "챙길 일이 있어요. 앱에서 확인해 주세요."
        content.sound = .default
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        var failed = false
        for item in requests where !pending.contains(item.identifier) && item.date > .now {
            if next != nil { break }
            let parts = calendar.dateComponents(in: .gmt, from: item.date)
            let match = DateComponents(calendar: calendar, timeZone: .gmt, year: parts.year,
                                       month: parts.month, day: parts.day, hour: parts.hour,
                                       minute: parts.minute, second: parts.second)
            let trigger = UNCalendarNotificationTrigger(dateMatching: match, repeats: false)
            do {
                try await center.add(UNNotificationRequest(identifier: item.identifier,
                                                           content: content, trigger: trigger))
            } catch { failed = true }
        }
        if failed { return "일부 알림을 예약하지 못했어요. 앱을 다시 열면 재시도해요." }
        if schedule.requests.filter({ $0.date > now }).count > AlertSchedule.capacity {
            return "가까운 알림 60개부터 예약해요. 앱을 다시 열면 다음 알림도 채워져요."
        }
        return nil
    }
}
