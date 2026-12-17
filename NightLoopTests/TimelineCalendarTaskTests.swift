import EventKit
import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
struct TimelineCalendarTaskTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func makeEvent(_ draft: ScheduledTaskDraft, allDay: Bool = false, civilCalendar: Calendar = .autoupdatingCurrent) throws -> EKEvent {
        let store = EKEventStore()
        let destination = EKCalendar(for: .event, eventStore: store)
        return try TimelineCalendarTask.makeEvent(draft: draft, allDay: allDay, calendar: destination,
            eventStore: store, civilCalendar: civilCalendar)
    }

    @Test func movingExistingTaskRemovesLocalCopyAndPreservesCompletion() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        var draft = ScheduledTaskDraft(startingAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        draft.title = "Planned task"
        let task = try ScheduledTaskStore.save(draft, in: context)
        let completedAt = draft.startDate.addingTimeInterval(60)
        try ScheduledTaskStore.setCompleted(true, for: task, at: completedAt, in: context)
        let occurrence = try #require(ScheduledTaskRecurrence.occurrences(tasks: [task], schedules: [], records: [], on: draft.startDate).first)
        let event = try makeEvent(draft)
        try context.transaction {
            try TimelineCalendarTask.stageReplacement(of: occurrence, with: event, in: context)
            try context.save()
        }
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
        let completion = try #require(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).first)
        #expect(completion.completedAt == completedAt)
        #expect(completion.eventID == NightLoopCalendarEvent.identity(calendarID: event.calendar.calendarIdentifier,
            eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier, start: event.startDate))
    }

    @Test func movingRepeatingOccurrenceKeepsOtherOccurrencesAndRejectsRetry() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        var draft = ScheduledTaskDraft(startingAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        draft.title = "Daily task"
        draft.repeatWeekdaysMask = 127
        let task = try ScheduledTaskStore.save(draft, in: context)
        let schedules = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>())
        let occurrence = try #require(ScheduledTaskRecurrence.occurrences(tasks: [task], schedules: schedules, records: [], on: draft.startDate).first)
        draft.repeatWeekdaysMask = 0
        let event = try makeEvent(draft)
        try context.transaction {
            try TimelineCalendarTask.stageReplacement(of: occurrence, with: event, in: context)
            try context.save()
        }
        let records = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>())
        #expect(ScheduledTaskRecurrence.occurrences(tasks: [task], schedules: schedules, records: records, on: draft.startDate).isEmpty)
        let tomorrow = Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: draft.startDate)!
        #expect(ScheduledTaskRecurrence.occurrences(tasks: [task], schedules: schedules, records: records, on: tomorrow).count == 1)
        #expect(throws: ScheduledTaskError.self) {
            try TimelineCalendarTask.stageReplacement(of: occurrence, with: event, in: context)
        }
    }

    @Test func timedTaskKeepsTitleDurationIconAndRepeatDays() throws {
        var draft = ScheduledTaskDraft(startingAt: Date(timeIntervalSinceReferenceDate: 800_000_000), durationMinutes: 90)
        draft.title = "  Study  "
        draft.repeatWeekdaysMask = RoutineWeekday.monday.bit | RoutineWeekday.sunday.bit
        let event = try makeEvent(draft)
        #expect(event.title == "Study")
        #expect(event.startDate == draft.startDate)
        #expect(event.endDate.timeIntervalSince(event.startDate) == 5400)
        #expect(!event.isAllDay)
        #expect(TimelineCalendarTask.icon(from: event.url) == draft.iconName)
        let rule = try #require(event.recurrenceRules?.first)
        #expect(rule.frequency == .weekly)
        #expect(rule.daysOfTheWeek?.map(\.dayOfTheWeek) == [.monday, .sunday])
    }

    @Test func allDayUsesSelectedLocalDateAndDoesNotRepeat() throws {
        let localCalendar = Calendar.autoupdatingCurrent
        let start = localCalendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 12))!
        var draft = ScheduledTaskDraft(startingAt: start)
        draft.title = "All day"
        draft.repeatWeekdaysMask = 127
        let event = try makeEvent(draft, allDay: true)
        #expect(event.isAllDay)
        #expect(event.startDate == localCalendar.startOfDay(for: start))
        let nextDay = try #require(localCalendar.date(byAdding: .day, value: 1, to: event.startDate))
        // EventKit may normalize an all-day end to 23:59:59 rather than exclusive midnight.
        #expect(event.endDate > event.startDate && event.endDate <= nextDay)
        #expect(localCalendar.isDate(event.endDate.addingTimeInterval(-1), inSameDayAs: start))
        #expect(event.recurrenceRules?.isEmpty != false)
    }

    @Test func doctorVisitUsesOneDateAndRejectsEarlierEndTime() throws {
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 10))!
        let timeOnAnotherDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 11, minute: 30))!
        let end = try DoctorAppointmentService.sameDayEnd(start: start, endTime: timeOnAnotherDay, calendar: calendar)
        #expect(calendar.isDate(start, inSameDayAs: end))
        #expect(end.timeIntervalSince(start) == 90 * 60)
        #expect(throws: CalendarSyncError.self) {
            try DoctorAppointmentService.sameDayEnd(start: start, endTime: start.addingTimeInterval(-3600), calendar: calendar)
        }
    }

    @Test func nonRepeatingTaskHasNoRuleAndInvalidDraftsAreRejected() throws {
        var draft = ScheduledTaskDraft(startingAt: .now)
        draft.title = "Task"
        #expect(try makeEvent(draft).recurrenceRules?.isEmpty != false)
        draft.durationMinutes = 0
        #expect(throws: ScheduledTaskError.self) { try makeEvent(draft) }
        #expect(TimelineCalendarTask.icon(from: URL(string: "https://example.com")) == nil)
        #expect(TimelineCalendarTask.icon(from: URL(string: "homebase://timeline-task?icon=unknown")) == nil)
    }
}
