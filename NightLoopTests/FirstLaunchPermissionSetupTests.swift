import Foundation
import Testing
@testable import NightLoop

@Suite("First-launch permissions")
@MainActor
struct FirstLaunchPermissionSetupTests {
    @Test(arguments: [CalendarPermissionState.notDetermined, .writeOnly, .fullAccess, .denied, .restricted])
    func requestsOnlyMissingAccessAndRunsOnce(state: CalendarPermissionState) async throws {
        let name = "FirstLaunchPermissions-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let setup = FirstLaunchPermissionSetup(defaults: defaults)
        var requests: [String] = []
        await setup.run(calendarState: state, requestCalendar: {
            requests.append("calendar")
            return true
        }, remindersNeedRequest: true, requestReminders: {
            requests.append("reminders")
        }, requestNotifications: {
            requests.append("notifications")
            return true
        })
        #expect(requests == ((state == .notDetermined || state == .writeOnly) ? ["calendar", "reminders", "notifications"] : ["reminders", "notifications"]))
        #expect(setup.showsCalendars == (state == .notDetermined || state == .writeOnly || state == .fullAccess))
        #expect(defaults.bool(forKey: FirstLaunchPermissionSetup.completedKey))
        let reopened = FirstLaunchPermissionSetup(defaults: defaults)
        await reopened.run(calendarState: .notDetermined, requestCalendar: {
            Issue.record("Must not repeat calendar setup")
            return true
        }, remindersNeedRequest: true, requestReminders: {
            Issue.record("Must not repeat Reminders setup")
        }, requestNotifications: {
            Issue.record("Must not repeat notification setup")
            return true
        })
        #expect(!reopened.showsCalendars)
    }

    @Test func decliningAccessStillAllowsSetupToFinish() async throws {
        let name = "FirstLaunchPermissions-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let setup = FirstLaunchPermissionSetup(defaults: defaults)
        var requestedNotifications = false
        await setup.run(calendarState: .notDetermined, requestCalendar: { false }, remindersNeedRequest: false, requestReminders: {
            Issue.record("Must not request previously decided Reminders access")
        }, requestNotifications: {
            requestedNotifications = true
            return false
        })
        #expect(requestedNotifications)
        #expect(!setup.showsCalendars)
        #expect(setup.errorMessage == nil)
        #expect(defaults.bool(forKey: FirstLaunchPermissionSetup.completedKey))
    }

    @Test func calendarFailureDoesNotPreventNotificationRequest() async throws {
        let name = "FirstLaunchPermissions-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let setup = FirstLaunchPermissionSetup(defaults: defaults)
        var requestedNotifications = false
        await setup.run(calendarState: .notDetermined, requestCalendar: {
            throw CocoaError(.fileReadUnknown)
        }, remindersNeedRequest: true, requestReminders: {}, requestNotifications: {
            requestedNotifications = true
            return true
        })
        #expect(requestedNotifications)
        #expect(setup.errorMessage != nil)
        #expect(!setup.showsCalendars)
    }

    @Test func addsRemindersWithoutRepeatingCompletedSetup() async throws {
        let name = "FirstLaunchPermissions-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(true, forKey: FirstLaunchPermissionSetup.completedKey)
        let setup = FirstLaunchPermissionSetup(defaults: defaults)
        var requestedReminders = false
        await setup.run(calendarState: .fullAccess, requestCalendar: {
            Issue.record("Calendar setup already completed")
            return true
        }, remindersNeedRequest: true, requestReminders: {
            requestedReminders = true
        }, requestNotifications: {
            Issue.record("Notification setup already completed")
            return true
        })
        #expect(requestedReminders)
        #expect(!setup.showsCalendars)
        #expect(defaults.bool(forKey: FirstLaunchPermissionSetup.remindersCompletedKey))
    }

    @Test func remindersFailureDoesNotPreventNotifications() async throws {
        let name = "FirstLaunchPermissions-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let setup = FirstLaunchPermissionSetup(defaults: defaults)
        var requestedNotifications = false
        await setup.run(calendarState: .denied, requestCalendar: { false }, remindersNeedRequest: true, requestReminders: {
            throw CocoaError(.fileReadUnknown)
        }, requestNotifications: {
            requestedNotifications = true
            return true
        })
        #expect(requestedNotifications)
        #expect(setup.errorMessage?.hasPrefix("Reminders:") == true)
    }
}
