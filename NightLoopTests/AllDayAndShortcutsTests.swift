import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("All-day tasks and Shortcuts")
struct AllDayAndShortcutsTests {
    private var calendar: Calendar { .autoupdatingCurrent }
    private func date(_ day: Int = 5, _ hour: Int = 9, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    private func task(_ title: String, at start: Date, duration: Int = 30, repeatMask: Int = 0, in context: ModelContext) throws -> ScheduledTask {
        var draft = ScheduledTaskDraft(startingAt: start, durationMinutes: duration)
        draft.title = title; draft.repeatWeekdaysMask = repeatMask
        return try ScheduledTaskStore.save(draft, in: context)
    }

    @Test func runningLateUsesTodaysClockTime() throws {
        #expect(try PlanningShortcutService.runningLateStart(time: date(1, 14, minute: 25), now: date(5, 9)) == date(5, 14, minute: 25))
        #expect(try PlanningShortcutService.runningLateStart(time: nil, now: date(5, 9)) == date(5, 9))
    }

    private func calendarEvent(_ title: String, at start: Date, allDay: Bool = false, writable: Bool = true) -> NightLoopCalendarEvent {
        NightLoopCalendarEvent(id: "calendar-\(title)-\(start.timeIntervalSinceReferenceDate)", title: title,
            startDate: start, endDate: start.addingTimeInterval(allDay ? 86399 : 1800), isAllDay: allDay,
            calendarTitle: "Personal", calendarColor: CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1),
            calendarID: "personal", eventIdentifier: title, isWritable: writable)
    }

    @Test func closeDayChecklistIncludesCalendarAndAllDayEventsAndCompletesThemLocally() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let local = try task("Local", at: date(5, 8), in: context)
        let visit = calendarEvent("Visit", at: date(5, 9))
        let allDay = calendarEvent("All-day event", at: date(5, 0), allDay: true)
        let alreadyDone = calendarEvent("Already done", at: date(5, 10))
        let running = calendarEvent("Running", at: date(5, 12))
        let otherDay = calendarEvent("Tomorrow", at: date(6, 9))
        let events = [visit, allDay, alreadyDone, running, otherDay]
        let now = date(5, 12, minute: 15)
        try CalendarEventCompletionStore.setCompleted(true, eventID: alreadyDone.id, in: context)
        let tasks = try PlanningShortcutService.closeDayTasks(on: date(), now: now, events: events, in: context)
        #expect(Set(tasks.map(\.title)) == ["Local", "Visit", "All-day event"])
        #expect(tasks.first { $0.title == "Visit" }?.calendarName == "Personal")
        try PlanningShortcutService.completeCloseDayTasks(ids: tasks.map(\.id), on: date(), now: now, events: events, in: context)
        #expect(local.isCompleted)
        let done = Set(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).map(\.eventID))
        #expect(done == [visit.id, allDay.id, alreadyDone.id])
        #expect(try PlanningShortcutService.closeDayTasks(on: date(), now: now, events: events, in: context).isEmpty)
        #expect(try PlanningShortcutService.closeDayTasks(on: date(6), now: now, events: events, in: context).map(\.title) == ["Tomorrow"])
    }

    @Test func closeDayCalendarSelectionRejectsWrongDayWithoutPartialCompletion() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let local = try task("Local", at: date(5, 8), in: context)
        let foreign = calendarEvent("Tomorrow", at: date(6, 9))
        let localID = try #require(try PlanningShortcutService.tasks(on: date(), in: context).first?.id)
        #expect(throws: ScheduledTaskError.self) {
            try PlanningShortcutService.completeCloseDayTasks(ids: [localID, HomeBaseTaskEntity(foreign).id],
                on: date(), now: date(5, 23), events: [foreign], in: context)
        }
        #expect(!local.isCompleted)
        #expect(try context.fetchCount(FetchDescriptor<CalendarEventCompletion>()) == 0)
    }

    @Test func closeDayDeletionKeepsLockedAndReadOnlyCalendarEvents() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        _ = try task("Local", at: date(5, 8), in: context)
        let editable = calendarEvent("Editable", at: date(5, 9))
        let readOnly = calendarEvent("Read only", at: date(5, 10), writable: false)
        let events = [editable, readOnly]
        let tasks = try PlanningShortcutService.closeDayTasks(on: date(), now: date(5, 23), events: events, in: context)
        var policy = CalendarEditingPolicy()
        #expect(PlanningShortcutService.deletableCloseDayTasks(tasks, events: events, policy: policy).map(\.title) == ["Local"])
        policy.isLocked = false
        policy.unlockedCalendars.insert("personal")
        #expect(Set(PlanningShortcutService.deletableCloseDayTasks(tasks, events: events, policy: policy).map(\.title)) == ["Local", "Editable"])
        #expect(PlanningShortcutService.deletableCloseDayTasks([HomeBaseTaskEntity(editable)], events: [], policy: policy).isEmpty)
    }

    @Test func closeDayChecklistCompletesOnlySelectionAndLeavesRemainderForConfirmation() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let first = try task("First", at: date(5, 8), in: context)
        let second = try task("Second", at: date(5, 9), in: context)
        let left = try task("Leave unfinished", at: date(5, 10), in: context)
        _ = try task("Other day", at: date(6, 8), in: context)
        let now = date(5, 23)
        let reviewed = try PlanningShortcutService.closeDayTasks(on: date(), now: now, in: context)
        let selected = reviewed.filter { $0.title != left.title }.map(\.id)
        try PlanningShortcutService.completeCloseDayTasks(ids: [], on: date(), now: now, in: context)
        #expect(!first.isCompleted && !second.isCompleted && !left.isCompleted)
        try PlanningShortcutService.completeCloseDayTasks(ids: selected, on: date(), now: now, in: context)
        #expect(first.isCompleted && second.isCompleted && !left.isCompleted)
        let remaining = try PlanningShortcutService.closeDayTasks(on: date(), now: now, in: context)
        #expect(remaining.map(\.title) == [left.title])
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 4)
        try PlanningShortcutService.deleteUnfinished(ids: remaining.map(\.id), on: date(), now: now, in: context)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 3)
        #expect(try PlanningShortcutService.tasks(on: date(6), in: context).map(\.title) == ["Other day"])
    }

    @Test func closeDayChecklistRejectsInvalidSelectionsBeforeChangingAnything() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let valid = try task("Valid", at: date(5, 8), in: context)
        _ = try task("Other day", at: date(6, 8), in: context)
        let validID = try #require(try PlanningShortcutService.tasks(on: date(), in: context).first?.id)
        let otherID = try #require(try PlanningShortcutService.tasks(on: date(6), in: context).first?.id)
        for ids in [[validID, otherID], [validID, validID], ["missing"]] {
            #expect(throws: ScheduledTaskError.self) {
                try PlanningShortcutService.completeCloseDayTasks(ids: ids, on: date(), now: date(5, 23), in: context)
            }
            #expect(!valid.isCompleted)
        }
    }

    @Test func closeDayProtectsCompletedRunningAndAllDayTasksAndKeepsTheSeries() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        _ = try task("Unfinished", at: date(5, 8), in: context)
        _ = try task("Repeating", at: date(5, 10), repeatMask: 127, in: context)
        let done = try task("Done", at: date(5, 11), in: context)
        try ScheduledTaskStore.setCompleted(true, for: done, in: context)
        _ = try task("Running", at: date(5, 12), duration: 60, in: context)
        _ = try AllDayTaskStore.save(title: "All Day", iconName: "checklist", date: date(), in: context)
        let now = date(5, 12, minute: 15)
        let review = try PlanningShortcutService.closeDayTasks(on: date(), now: now, in: context)
        #expect(Set(review.map(\.title)) == ["Unfinished", "Repeating"])
        let doneEntity = try #require(try PlanningShortcutService.tasks(on: date(), in: context).first { $0.title == "Done" })
        #expect(throws: ScheduledTaskError.self) {
            try PlanningShortcutService.deleteUnfinished(ids: review.map(\.id) + [doneEntity.id], on: date(), now: now, in: context)
        }
        #expect(try PlanningShortcutService.closeDayTasks(on: date(), now: now, in: context).count == 2)
        try PlanningShortcutService.deleteUnfinished(ids: review.map(\.id), on: date(), now: now, in: context)
        #expect(try PlanningShortcutService.closeDayTasks(on: date(), now: now, in: context).isEmpty)
        #expect(Set(try PlanningShortcutService.tasks(on: date(), in: context).map(\.title)) == ["Done", "Running", "All Day"])
        #expect(try PlanningShortcutService.tasks(on: date(6), in: context).map(\.title) == ["Repeating"])
    }

    @Test func allDayTasksHaveDatesButDoNotOccupyHourlyTime() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let saved = try AllDayTaskStore.save(title: "  Day trip  ", iconName: "checklist", date: date(5, 15), in: context)
        #expect(saved.title == "Day trip")
        #expect(saved.date == calendar.startOfDay(for: date()))
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
        let windows = try PlanningShortcutService.freeWindows(on: date(), startHour: 8, endHour: 17, minimumMinutes: 1, events: [], in: context)
        #expect(windows.count == 1)
        #expect(windows.first?.minutes == 540)
        let entity = try #require(try PlanningShortcutService.tasks(on: date(), in: context).first)
        #expect(entity.allDay)
        #expect(entity.duration == 0)
        #expect(try PlanningShortcutService.tasks(on: date(6), in: context).isEmpty)
        #expect(throws: ScheduledTaskError.self) {
            try PlanningShortcutService.complete(ids: [entity.id], completed: true, in: context)
        }
        let originalID = saved.id
        _ = try AllDayTaskStore.save(title: "Trip", iconName: "checklist", date: date(6), updating: saved, in: context)
        #expect(saved.id == originalID)
        #expect(try PlanningShortcutService.tasks(on: date(), in: context).isEmpty)
        try AllDayTaskStore.delete(saved, in: context)
        #expect(try context.fetchCount(FetchDescriptor<AllDayTask>()) == 0)
        #expect(throws: ScheduledTaskError.emptyTitle) {
            try AllDayTaskStore.save(title: " ", iconName: "checklist", date: date(), in: context)
        }
    }

    @Test func movingTasksPreservesIdentityAndDurationsAndCanBeRepeated() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let first = try task("First", at: date(), duration: 45, in: context)
        let second = try task("Second", at: date(5, 10), in: context)
        let selected = try PlanningShortcutService.tasks(on: date(), in: context)
        try PlanningShortcutService.move(ids: selected.map(\.id), to: date(6, 12), events: [], in: context)
        #expect(first.startDate == date(6, 12))
        #expect(second.startDate == date(6, 13))
        #expect(first.durationMinutes == 45)
        #expect(try PlanningShortcutService.entity(id: selected[0].id, in: context)?.date == date(6, 12))
        try PlanningShortcutService.move(ids: selected.map(\.id), to: date(6, 12), events: [], in: context)
        #expect(second.startDate == date(6, 13))
        try PlanningShortcutService.complete(ids: selected.map(\.id), completed: true, in: context)
        let stamp = first.completedAt
        try PlanningShortcutService.complete(ids: selected.map(\.id), completed: true, in: context)
        #expect(first.completedAt == stamp)
        #expect(second.isCompleted)
    }

    @Test func aConflictStopsTheEntireMoveIncludingOvernightConflicts() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let first = try task("First", at: date(), duration: 90, in: context)
        let second = try task("Second", at: date(5, 11), in: context)
        let blocker = try task("Blocker", at: date(6, 0), in: context)
        let selected = try PlanningShortcutService.tasks(on: date(), in: context)
        #expect(throws: (any Error).self) {
            try PlanningShortcutService.move(ids: selected.map(\.id), to: date(5, 23), events: [], in: context)
        }
        #expect(first.startDate == date())
        #expect(second.startDate == date(5, 11))
        #expect(blocker.startDate == date(6, 0))
        #expect(throws: ScheduledTaskError.self) {
            try PlanningShortcutService.move(ids: [selected[0].id, "deleted"], to: date(5, 14), events: [], in: context)
        }
        #expect(first.startDate == date())
    }

    @Test func movingARecurringOccurrenceDoesNotMoveTheSeries() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        _ = try task("Repeat", at: date(), repeatMask: 127, in: context)
        let selected = try #require(try PlanningShortcutService.tasks(on: date(), in: context).first)
        try PlanningShortcutService.move(ids: [selected.id], to: date(6, 15), events: [], in: context)
        #expect(try PlanningShortcutService.tasks(on: date(), in: context).isEmpty)
        #expect(try PlanningShortcutService.entity(id: selected.id, in: context)?.date == date(6, 15))
        #expect(try PlanningShortcutService.tasks(on: date(6), in: context).count == 2)
        #expect(try PlanningShortcutService.tasks(on: date(7), in: context).first?.date == date(7))
        try PlanningShortcutService.complete(ids: [selected.id], completed: true, in: context)
        #expect(try PlanningShortcutService.entity(id: selected.id, in: context)?.completed == true)
        #expect(try PlanningShortcutService.tasks(on: date(7), in: context).first?.completed == false)
    }

    @Test func windowsMergeOverlapsAndIgnoreCompletedTasksAndAllDayEvents() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        _ = try task("Task", at: date(), duration: 60, in: context)
        let completed = try task("Done", at: date(5, 12), duration: 60, in: context)
        completed.completedAt = date(5, 8)
        try context.save()
        let event = NightLoopCalendarEvent(id: "meeting", title: "Meeting", startDate: date(5, 9, minute: 30), endDate: date(5, 11),
            isAllDay: false, calendarTitle: "Work", calendarColor: CalendarColorComponents(red: 1, green: 0, blue: 0, alpha: 1))
        let allDay = NightLoopCalendarEvent(id: "all-day", title: "Day", startDate: date(5, 0), endDate: date(6, 0),
            isAllDay: true, calendarTitle: "Work", calendarColor: event.calendarColor)
        let windows = try PlanningShortcutService.freeWindows(on: date(), startHour: 8, endHour: 14, minimumMinutes: 15,
            events: [event, allDay], after: date(5, 8, minute: 30), in: context)
        #expect(windows.map(\.minutes) == [30, 180])
        #expect(windows.last?.start == date(5, 11))
    }

    @Test func migrationPreservesV13TasksAndCareHistory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("migration.store")
        var taskID: UUID!
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let task = try task("Keep", at: date(), repeatMask: 127, in: old.mainContext)
            taskID = task.id
            _ = try MaintenanceStore.create(title: "Doctor", kind: .doctorVisits, frequency: .yearly, lastDate: date(1), now: date(5), in: old.mainContext)
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV14.self)
        let updated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        #expect(try updated.mainContext.fetch(FetchDescriptor<ScheduledTask>()).first?.id == taskID)
        #expect(try updated.mainContext.fetchCount(FetchDescriptor<ScheduledTaskSchedule>()) == 1)
        #expect(try updated.mainContext.fetch(FetchDescriptor<MaintenanceItem>()).first?.records.count == 1)
        _ = try AllDayTaskStore.save(title: "New", iconName: "checklist", date: date(), in: updated.mainContext)
        #expect(try updated.mainContext.fetchCount(FetchDescriptor<AllDayTask>()) == 1)
    }

    @Test func daySummaryClipsOvernightPlansToTheirRespectiveDays() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        _ = try task("Overnight", at: date(5, 23), duration: 90, in: container.mainContext)
        #expect(try PlanningShortcutService.summary(on: date(), in: container.mainContext).contains("60 planned minutes"))
        #expect(try PlanningShortcutService.summary(on: date(6), in: container.mainContext).contains("30 planned minutes"))
    }
}
