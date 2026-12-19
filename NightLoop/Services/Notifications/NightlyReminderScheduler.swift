import Foundation
import UserNotifications

struct NightlyReminderTime: Equatable {
    let hour: Int
    let minute: Int

    init(hour: Int, minute: Int) {
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
    }

    var dateComponents: DateComponents {
        DateComponents(hour: hour, minute: minute)
    }

    /// One evening per upcoming day, skipping days already closed: a repeating trigger can't check that when it fires.
    func upcoming(from now: Date, closed: Set<String>, days: Int = 7, calendar: Calendar = .autoupdatingCurrent) -> [(key: String, fireDate: Date)] {
        let today = calendar.startOfDay(for: now)
        return (0..<days).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let fire = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day), fire > now else { return nil }
            let key = CivilDay(date: day, calendar: calendar).key
            return closed.contains(key) ? nil : (key, fire)
        }
    }
}

enum NightlyReminderError: LocalizedError {
    case permissionDenied

    var errorDescription: String? {
        "Notifications are disabled for HomeBase. You can enable them in System Settings."
    }
}

actor NightlyReminderScheduler {
    static let shared = NightlyReminderScheduler()
    static let identifier = "nightloop.nightly-ritual"

    private let center = UNUserNotificationCenter.current()

    func requestPermissionIfNeeded() async throws -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return try await center.requestAuthorization(options: [.alert, .sound])
        case .denied:
            return false
        case .authorized, .provisional, .ephemeral:
            return true
        @unknown default:
            return false
        }
    }

    func enable(at time: NightlyReminderTime, closedDays: Set<String> = []) async throws {
        guard try await requestPermissionIfNeeded() else { throw NightlyReminderError.permissionDenied }
        try await schedule(at: time, closedDays: closedDays)
    }

    func synchronize(isEnabled: Bool, time: NightlyReminderTime, closedDays: Set<String> = []) async {
        if isEnabled {
            try? await enable(at: time, closedDays: closedDays)
        } else {
            await disable()
        }
    }

    func disable() async {
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(Self.identifier) }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    private func schedule(at time: NightlyReminderTime, closedDays: Set<String>) async throws {
        await disable()
        let calendar = Calendar.autoupdatingCurrent
        for evening in time.upcoming(from: .now, closed: closedDays, calendar: calendar) {
            let content = UNMutableNotificationContent()
            content.title = "Cierra tu día"
            content.body = "Marca tus hábitos en Daily y pulsa Cerrar día."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: evening.fireDate),
                repeats: false
            )
            try await center.add(UNNotificationRequest(identifier: "\(Self.identifier).\(evening.key)", content: content, trigger: trigger))
        }
    }
}
