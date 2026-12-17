import EventKit
import Foundation
@testable import NightLoop

@MainActor
final class CalendarIntegrationSource: CalendarEventSource {
    var permissionState: CalendarPermissionState = .fullAccess
    var result: [NightLoopCalendarEvent] = []
    var onRefreshAccess: (() -> Void)?
    private(set) var accessRefreshes = 0
    var onFetch: (() throws -> Void)?
    private(set) var lastDate: Date?
    private(set) var lastSelection: CalendarSelection?
    private(set) var lastEntireWeek = false
    private(set) var fetches = 0
    private(set) var permissionRequests = 0

    func refreshAccess() {
        accessRefreshes += 1
        onRefreshAccess?()
    }
    func availableCalendars() -> [EKCalendar] { [] }
    func fetchEvents(on date: Date, calendar: Calendar, selection: CalendarSelection, entireWeek: Bool) throws -> [NightLoopCalendarEvent] {
        fetches += 1
        lastDate = date
        lastSelection = selection
        lastEntireWeek = entireWeek
        try onFetch?()
        return result
    }
    func requestFullAccess() async throws -> Bool {
        permissionRequests += 1
        permissionState = .fullAccess
        return true
    }
}
