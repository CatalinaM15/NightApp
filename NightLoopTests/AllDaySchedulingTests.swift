import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Scheduling all-day tasks")
struct AllDaySchedulingTests {
    private func date(_ hour: Int) -> Date {
        Calendar.autoupdatingCurrent.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: hour))!
    }

    @Test func conversionUsesEditedFieldsAndReplacesTheAllDayTask() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let allDay = try AllDayTaskStore.save(title: "Read", iconName: "checklist", date: date(0), in: context)
        var draft = ScheduledTaskDraft(startingAt: date(14), durationMinutes: 45)
        draft.title = "Reading session"
        draft.iconName = ScheduledTaskIcon.allCases.last!.rawValue
        draft.repeatWeekdaysMask = 127
        let scheduled = try AllDayTaskStore.schedule(allDay, draft: draft, in: context)
        #expect(scheduled.title == "Reading session")
        #expect(scheduled.iconName == draft.iconName)
        #expect(scheduled.startDate == date(14))
        #expect(scheduled.durationMinutes == 45)
        #expect(try context.fetchCount(FetchDescriptor<AllDayTask>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTaskSchedule>()) == 1)
        #expect(throws: ScheduledTaskError.scheduleChanged) {
            try AllDayTaskStore.schedule(allDay, draft: draft, in: context)
        }
        let fresh = ModelContext(container)
        #expect(try fresh.fetchCount(FetchDescriptor<AllDayTask>()) == 0)
        #expect(try fresh.fetch(FetchDescriptor<ScheduledTask>()).first?.id == scheduled.id)
    }

    @Test func invalidConversionLeavesTheOriginalIntact() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let allDay = try AllDayTaskStore.save(title: "Read", iconName: "checklist", date: date(0), in: context)
        var draft = ScheduledTaskDraft(startingAt: date(14), durationMinutes: 0)
        draft.title = allDay.title
        #expect(throws: ScheduledTaskError.invalidDuration) {
            try AllDayTaskStore.schedule(allDay, draft: draft, in: context)
        }
        #expect(try context.fetch(FetchDescriptor<AllDayTask>()).first?.id == allDay.id)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
    }

    @Test func timedTaskCanBecomeAllDayWithoutLeavingADuplicate() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        var draft = ScheduledTaskDraft(startingAt: date(14))
        draft.title = "Read"
        _ = try ScheduledTaskStore.save(draft, in: context)
        let occurrence = try #require(try PlanningShortcutService.occurrences(on: date(14), in: context).first)
        let allDay = try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context)
        #expect(allDay.title == "Read")
        #expect(allDay.date == Calendar.autoupdatingCurrent.startOfDay(for: date(14)))
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<AllDayTask>()) == 1)
        #expect(throws: ScheduledTaskError.scheduleChanged) {
            try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context)
        }
    }

    @Test func convertingOneRepeatingOccurrencePreservesFutureOccurrences() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        var draft = ScheduledTaskDraft(startingAt: date(14))
        draft.title = "Repeat"
        draft.repeatWeekdaysMask = 127
        _ = try ScheduledTaskStore.save(draft, in: context)
        let occurrence = try #require(try PlanningShortcutService.occurrences(on: date(14), in: context).first)
        _ = try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context)
        #expect(try PlanningShortcutService.occurrences(on: date(14), in: context).isEmpty)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: date(14))!
        #expect(try PlanningShortcutService.occurrences(on: tomorrow, in: context).count == 1)
        #expect(throws: ScheduledTaskError.scheduleChanged) {
            try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context)
        }
        #expect(try context.fetchCount(FetchDescriptor<AllDayTask>()) == 1)
    }

    @Test func emptyDayDropTargetsCoverShortAndLongDSTDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        for (text, count) in [("2026-03-08", 23), ("2026-11-01", 25)] {
            let day = try ScheduledTaskTimeInput.parse(date: text, time: "12:00", calendar: calendar)
            let segments = DayTimelineLayout.emptyHourSegments(on: day, calendar: calendar)
            let range = try #require(calendar.dateInterval(of: .day, for: day))
            #expect(segments.count == count)
            #expect(segments.first?.startDate == range.start)
            #expect(segments.last?.endDate == range.end)
            #expect(Set(segments.map(\.id)).count == count)
            for pair in zip(segments, segments.dropFirst()) { #expect(pair.0.endDate == pair.1.startDate) }
        }
    }
}
