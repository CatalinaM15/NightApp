import EventKit
import Foundation
import Testing
@testable import NightLoop

@MainActor
@Suite("Calendar integration")
struct CalendarIntegrationTests {
    private let day = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func event(_ id: String, allDay: Bool = false) -> NightLoopCalendarEvent {
        NightLoopCalendarEvent(id: id, title: id, startDate: day, endDate: day.addingTimeInterval(3600),
            isAllDay: allDay, calendarTitle: "Work", calendarColor: CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1))
    }

    @Test func firstConnectionLoadsEventsAndRefreshesAccessWithoutRestarting() async {
        let source = CalendarIntegrationSource()
        source.permissionState = .notDetermined
        source.result = [event("connected")]
        let model = TomorrowEventsViewModel(source: source)
        await model.requestAccess(for: day)
        #expect(source.permissionRequests == 1)
        #expect(source.accessRefreshes == 1)
        #expect(model.permissionState == .fullAccess)
        #expect(model.events.map(\.id) == ["connected"])
        #expect(!model.isLoading)
    }

    @Test func checkAgainRefreshesExternalPermissionChangesWithoutRequestingAgain() async {
        let source = CalendarIntegrationSource()
        source.permissionState = .denied
        let settings = CalendarSettingsViewModel(source: source)
        let model = TomorrowEventsViewModel(source: source)
        source.onRefreshAccess = { source.permissionState = .fullAccess }
        source.result = [event("after-settings")]
        let (signals, continuation) = AsyncStream<Void>.makeStream()
        let observer = NotificationCenter.default.addObserver(forName: .calendarAccessDidChange, object: nil, queue: nil) { _ in
            continuation.yield(())
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
            continuation.finish()
        }
        settings.checkAgain()
        var iterator = signals.makeAsyncIterator()
        _ = await iterator.next()
        await model.refresh(for: day)
        #expect(settings.permissionState == .fullAccess)
        #expect(model.events.map(\.id) == ["after-settings"])
        #expect(source.permissionRequests == 0)
        #expect(source.accessRefreshes == 2)
    }

    @Test func refreshForwardsDateAndMultipleCalendarSelectionAndReplacesOldEvents() async {
        let source = CalendarIntegrationSource()
        let model = TomorrowEventsViewModel(source: source)
        let selection = CalendarSelection(includesAll: false, identifiers: ["work", "home"])
        source.result = [event("first")]
        await model.refresh(for: day, selection: selection)
        #expect(source.lastDate == day)
        #expect(source.lastSelection == selection)
        #expect(model.events.map(\.id) == ["first"])
        #expect(source.permissionRequests == 0)
        source.result = [event("updated")]
        let tomorrow = day.addingTimeInterval(86400)
        await model.refresh(for: tomorrow, selection: selection, entireWeek: true)
        #expect(source.lastDate == tomorrow)
        #expect(source.lastEntireWeek)
        #expect(model.events.map(\.id) == ["updated"])
        source.result = []
        await model.refresh(for: tomorrow, selection: CalendarSelection(includesAll: false))
        #expect(model.events.isEmpty)
        #expect(source.lastSelection?.identifiers.isEmpty == true)
    }

    @Test(arguments: [CalendarPermissionState.denied, .restricted, .writeOnly, .notDetermined])
    func lostPermissionClearsCachedEventsWithoutReadingOrRequesting(state: CalendarPermissionState) async {
        let source = CalendarIntegrationSource()
        source.result = [event("private")]
        let model = TomorrowEventsViewModel(source: source)
        await model.refresh(for: day)
        source.permissionState = state
        await model.refresh(for: day)
        #expect(model.permissionState == state)
        #expect(model.events.isEmpty)
        #expect(model.calendars.isEmpty)
        #expect(source.fetches == 1)
        #expect(source.permissionRequests == 0)
        #expect(!model.isLoading)
    }

    @Test(arguments: [false, true])
    func revokedAccessDuringARefreshCannotLeaveStaleAppointments(throwsError: Bool) async {
        let source = CalendarIntegrationSource()
        source.result = [event("private")]
        let model = TomorrowEventsViewModel(source: source)
        await model.refresh(for: day)
        source.onFetch = {
            source.permissionState = .denied
            if throwsError { throw CalendarSyncError.accessUnavailable }
        }
        await model.refresh(for: day)
        #expect(model.permissionState == .denied)
        #expect(model.events.isEmpty)
        #expect(model.calendars.isEmpty)
    }

    @Test func transientErrorsCanRecoverAndRequestsDoNotRepeatDeniedPrompts() async {
        let source = CalendarIntegrationSource()
        let model = TomorrowEventsViewModel(source: source)
        source.onFetch = { throw CalendarSyncError.invalidDayRange }
        await model.refresh(for: day)
        #expect(model.errorMessage != nil)
        #expect(!model.isLoading)
        source.onFetch = nil
        source.result = [event("recovered")]
        await model.refresh(for: day)
        #expect(model.errorMessage == nil)
        #expect(model.events.count == 1)
        source.permissionState = .denied
        await model.requestAccess(for: day)
        #expect(source.permissionRequests == 0)
        source.permissionState = .notDetermined
        await model.requestAccess(for: day)
        #expect(source.permissionRequests == 1)
        #expect(model.permissionState == .fullAccess)
    }

    @Test func dayTimelineExcludesAllDayEventsButKeepsNightAgendaAndReadOnlyIdentity() async {
        let source = CalendarIntegrationSource()
        source.result = [event("timed"), event("all-day", allDay: true)]
        let model = TomorrowEventsViewModel(source: source)
        await model.refresh(for: day)
        let timeline = DayTimelineItem.appointments(model.events)
        #expect(model.events.count == 2)
        #expect(timeline.map(\.id) == ["timed"])
        #expect(timeline.allSatisfy { $0.scheduledTaskID == nil && $0.occurrenceID == nil })
    }

    @Test func largeMixedScheduleKeepsEveryItemAndDoesNotInventFreeTimeInOverlaps() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = calendar.startOfDay(for: day)
        let appointments = (0..<2000).map { index in
            NightLoopCalendarEvent(id: "calendar-\(index)", title: "Meeting", startDate: start.addingTimeInterval(Double(index % 1400) * 60),
                endDate: start.addingTimeInterval(Double(index % 1400 + 20) * 60), isAllDay: false, calendarTitle: "Work",
                calendarColor: CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1))
        }
        let task = ScheduledTask(title: "Task", iconName: "book", startDate: start.addingTimeInterval(10 * 3600), durationMinutes: 30)
        let segments = DayTimelineLayout.segments(for: DayTimelineItem.tasks([task]) + DayTimelineItem.appointments(appointments), on: start, calendar: calendar)
        #expect(segments.filter { $0.item != nil }.count == 2001)
        #expect(Set(segments.map(\.id)).count == segments.count)
        #expect(segments.filter { $0.item == nil }.count == 1)
        #expect(segments.filter { $0.overlapsPrevious }.count == 2000)
        #expect(task.completedAt == nil)
    }
}
