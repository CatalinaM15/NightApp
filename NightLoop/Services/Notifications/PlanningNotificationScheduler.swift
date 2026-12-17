import Foundation
import UserNotifications

@MainActor
final class PlanningNotificationScheduler {
    static let shared = PlanningNotificationScheduler()
    private let center = UNUserNotificationCenter.current()
    private let prefix = "homebase.planning."
    private var isSynchronizing = false

    func synchronize(alerts: [PlanningNotification], overdueCount: Int, overdueDate: Date?, now: Date = .now) async throws {
        guard !isSynchronizing else { return }
        isSynchronizing = true
        defer { isSynchronizing = false }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let pending = await center.pendingNotificationRequests()
        try Task.checkCancellation()
        let ids = Set(alerts.map { prefix + $0.id })
        let obsolete = pending.filter { $0.identifier.hasPrefix(prefix) && !$0.identifier.hasPrefix(prefix + "overdue.") && !ids.contains($0.identifier) }
        center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier))
        for alert in alerts {
            try Task.checkCancellation()
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            content.userInfo = ["destination": alert.destination]
            if let date = alert.timelineDate { content.userInfo["timelineDate"] = date.timeIntervalSince1970 }
            let components = Calendar.autoupdatingCurrent.dateComponents([.year, .month, .day, .hour, .minute, .second], from: alert.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            try await center.add(UNNotificationRequest(identifier: prefix + alert.id, content: content, trigger: trigger))
        }
        let defaults = UserDefaults.standard
        if PlanningNotificationPlan.shouldAlertOverdue(count: overdueCount, lastAlert: defaults.object(forKey: "timelineOverdueLastAlert") as? Date, now: now) {
            let content = UNMutableNotificationContent()
            content.title = "Your timeline needs a check"
            content.body = "You have \(overdueCount) overdue tasks. Take a moment to review your schedule."
            content.sound = .default
            content.userInfo = ["destination": "timeline", "timelineDate": (overdueDate ?? now).timeIntervalSince1970]
            try await center.add(UNNotificationRequest(identifier: prefix + "overdue." + CivilDay(date: now).key, content: content, trigger: nil))
            defaults.set(now, forKey: "timelineOverdueLastAlert")
        }
    }
}
