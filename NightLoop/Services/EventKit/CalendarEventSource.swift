import EventKit
import Foundation

@MainActor
protocol CalendarEventSource {
    var permissionState: CalendarPermissionState { get }
    func refreshAccess()
    func availableCalendars() -> [EKCalendar]
    func fetchEvents(on date: Date, calendar: Calendar, selection: CalendarSelection, entireWeek: Bool) throws -> [NightLoopCalendarEvent]
    func requestFullAccess() async throws -> Bool
}
