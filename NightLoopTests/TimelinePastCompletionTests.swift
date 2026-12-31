import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Complete earlier timeline items")
struct TimelinePastCompletionTests {
    @Test func completesOnlyEndedUnfinishedItemsAndUndoPreservesExistingCompletions() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let existingStamp = now.addingTimeInterval(-500)
        func occurrence(_ title: String, start: TimeInterval, completedAt: Date? = nil) -> ScheduledTaskOccurrence {
            let task = ScheduledTask(title: title, iconName: "book", startDate: now.addingTimeInterval(start), durationMinutes: 30)
            task.completedAt = completedAt
            context.insert(task)
            var draft = ScheduledTaskDraft(startingAt: task.startDate)
            draft.title = title
            draft.durationMinutes = 30
            return ScheduledTaskOccurrence(task: task, originDate: task.startDate, dayKey: "2026-12-26",
                draft: draft, completedAt: completedAt, isRecurring: false)
        }
        let ended = occurrence("Ended", start: -3600)
        let boundary = occurrence("Just ended", start: -1800)
        let running = occurrence("Running", start: -60)
        let future = occurrence("Future", start: 3600)
        let done = occurrence("Already done", start: -3600, completedAt: existingStamp)
        let recurring = ScheduledTaskOccurrence(task: ended.task, originDate: ended.originDate,
            dayKey: "2026-12-25", draft: ended.draft, completedAt: nil, isRecurring: true)
        let occurrences = [ended, boundary, running, future, done, recurring]
        func event(_ id: String, end: TimeInterval) -> DayTimelineItem {
            DayTimelineItem(id: id, title: id, iconName: "calendar", startDate: now.addingTimeInterval(end - 1800),
                endDate: now.addingTimeInterval(end), subtitle: "Calendar", calendarID: "work")
        }
        try CalendarEventCompletionStore.setCompleted(true, eventID: "done-event", at: existingStamp, in: context)
        let items = DayTimelineItem.occurrences(occurrences) + [event("past-event", end: -1),
            event("running-event", end: 600), event("future-event", end: 3600), event("done-event", end: -1)]
        let completion = TimelinePastCompletion(occurrences: occurrences, items: items,
            completedEventIDs: ["done-event"], before: now)
        #expect(completion.count == 4)
        let undo = try completion.complete(at: now, in: context)
        #expect(ended.task.completedAt == now)
        #expect(boundary.task.completedAt == now)
        #expect(!running.task.isCompleted)
        #expect(!future.task.isCompleted)
        #expect(done.task.completedAt == existingStamp)
        #expect(try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()).first?.completedAt == now)
        #expect(Set(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).map(\.eventID)) == ["past-event", "done-event"])
        try undo()
        #expect(!ended.task.isCompleted)
        #expect(!boundary.task.isCompleted)
        #expect(done.task.completedAt == existingStamp)
        #expect(try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()).first?.completedAt == nil)
        let remaining = try context.fetch(FetchDescriptor<CalendarEventCompletion>())
        #expect(remaining.count == 1)
        #expect(remaining.first?.eventID == "done-event")
        #expect(remaining.first?.completedAt == existingStamp)
    }

    @Test func earlierReachesBackThirtyDaysAcrossRepeats() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        func date(_ month: Int, _ day: Int, _ hour: Int = 9) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
        }
        let tooOld = ScheduledTask(title: "Old", iconName: "book", startDate: date(10, 1), durationMinutes: 30)
        let daily = ScheduledTask(title: "Daily", iconName: "book", startDate: date(11, 1), durationMinutes: 30)
        context.insert(tooOld); context.insert(daily)
        var draft = ScheduledTaskDraft(task: daily)
        draft.repeatWeekdaysMask = RoutineSchedule.allDaysMask
        let schedule = ScheduledTaskSchedule(taskID: daily.id, draft: draft, effectiveDay: date(11, 1), calendar: calendar)
        context.insert(schedule)
        let found = TimelinePastCompletion.earlier(viewing: date(12, 29), now: date(12, 29, 12), tasks: [tooOld, daily],
            schedules: [schedule], records: [], completedEventIDs: [], events: { _ in [] }, calendar: calendar)
        #expect(found.count == 31) // 30 earlier days plus this morning
        #expect(found.tasks.allSatisfy { $0.task.id == daily.id })
        let undo = try found.complete(in: context)
        #expect(try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()).filter { $0.completedAt != nil }.count == 31)
        try undo()
        #expect(try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()).filter { $0.completedAt != nil }.isEmpty)
    }

    @Test func wakeAndSleepAreNeverPending() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let tasks = ["despertar", "Dormir ", "Leer"].map {
            ScheduledTask(title: $0, iconName: "moon.stars", startDate: now.addingTimeInterval(-3600), durationMinutes: 30)
        }
        tasks.forEach { container.mainContext.insert($0) }
        let occurrences = tasks.map {
            ScheduledTaskOccurrence(task: $0, originDate: $0.startDate, dayKey: "2027-01-15",
                draft: ScheduledTaskDraft(task: $0), completedAt: nil, isRecurring: false)
        }
        let items = DayTimelineItem.occurrences(occurrences)
        #expect(items.map(\.iconName) == ["sunrise", "bed.double", "moon.stars"])
        let found = TimelinePastCompletion(occurrences: occurrences, items: items, completedEventIDs: [], before: now)
        #expect(found.tasks.map(\.task.title) == ["Leer"])
    }

    @Test func emptyAndFutureTimelineHaveNoCandidates() {
        let now = Date.now
        let future = DayTimelineItem(id: "future", title: "Future", iconName: "calendar", startDate: now.addingTimeInterval(60),
            endDate: now.addingTimeInterval(3600), subtitle: "Calendar", calendarID: "work")
        #expect(TimelinePastCompletion(occurrences: [], items: [], completedEventIDs: [], before: now).count == 0)
        #expect(TimelinePastCompletion(occurrences: [], items: [future], completedEventIDs: [], before: now).count == 0)
    }
}
