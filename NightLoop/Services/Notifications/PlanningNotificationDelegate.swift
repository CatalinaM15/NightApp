import AppKit
import Combine
import UserNotifications

@MainActor
final class PlanningNotificationDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate, ObservableObject {
    @Published var destination: String?
    @Published var timelineDate: Date?
    @Published var navigationRevision = 0

    func applicationWillFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let destination = response.notification.request.content.userInfo["destination"] as? String
        let timestamp = response.notification.request.content.userInfo["timelineDate"] as? Double
        await MainActor.run {
            self.destination = destination
            self.timelineDate = timestamp.map { Date(timeIntervalSince1970: $0) }
            self.navigationRevision += 1
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }
}
