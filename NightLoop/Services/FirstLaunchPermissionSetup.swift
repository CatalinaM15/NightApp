import Combine
import Foundation

@MainActor
final class FirstLaunchPermissionSetup: ObservableObject {
    static let completedKey = "initialCalendarAndNotificationSetupCompleted"
    static let remindersCompletedKey = "initialRemindersPermissionSetupCompleted"
    @Published var showsCalendars = false
    @Published var errorMessage: String?
    private let defaults: UserDefaults
    private var isRunning = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func run(
        calendarState: CalendarPermissionState,
        requestCalendar: () async throws -> Bool,
        remindersNeedRequest: Bool,
        requestReminders: () async throws -> Void,
        requestNotifications: () async throws -> Bool
    ) async {
        let needsInitialSetup = !defaults.bool(forKey: Self.completedKey)
        let needsRemindersSetup = !defaults.bool(forKey: Self.remindersCompletedKey)
        guard (needsInitialSetup || needsRemindersSetup), !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        var errors: [String] = []
        var hasCalendarAccess = calendarState == .fullAccess
        if needsInitialSetup && (calendarState == .notDetermined || calendarState == .writeOnly) {
            do { hasCalendarAccess = try await requestCalendar() }
            catch { errors.append("Calendar: \(error.localizedDescription)") }
        }
        if needsRemindersSetup {
            if remindersNeedRequest {
                do { try await requestReminders() }
                catch { errors.append("Reminders: \(error.localizedDescription)") }
            }
            defaults.set(true, forKey: Self.remindersCompletedKey)
        }
        if needsInitialSetup {
            do { _ = try await requestNotifications() }
            catch { errors.append("Notifications: \(error.localizedDescription)") }
        }
        defaults.set(true, forKey: Self.completedKey)
        showsCalendars = needsInitialSetup && hasCalendarAccess
        if !errors.isEmpty { errorMessage = errors.joined(separator: "\n") }
    }
}
