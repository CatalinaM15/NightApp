import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Recurring timeline tasks")
struct ScheduledTaskRecurrenceTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        return calendar
    }
    private func date(_ value: String, _ time: String = "09:00", calendar: Calendar? = nil) throws -> Date {
        try ScheduledTaskTimeInput.parse(date: value, time: time, calendar: calendar ?? self.calendar)
    }
    private func container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
    private func create(_ context: ModelContext, mask: Int = 127) throws -> ScheduledTask {
        var draft = ScheduledTaskDraft(startingAt: try date("2026-12-04"))
        draft.title = "Read"
        draft.repeatWeekdaysMask = mask
        return try ScheduledTaskStore.save(draft, calendar: calendar, in: context)
    }
    private func occurrences(_ context: ModelContext, on date: Date, calendar: Calendar? = nil) throws -> [ScheduledTaskOccurrence] {
        ScheduledTaskRecurrence.occurrences(tasks: try context.fetch(FetchDescriptor<ScheduledTask>()),
            schedules: try context.fetch(FetchDescriptor<ScheduledTaskSchedule>()),
            records: try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()), on: date, calendar: calendar ?? self.calendar)
    }

    @Test func weekdaysAndSelectedDaysDoNotGenerateBeforeSeriesStart() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context, mask: 31)
        #expect(try occurrences(context, on: date("2026-12-03")).isEmpty)
        #expect(try occurrences(context, on: date("2026-12-04")).count == 1)
        #expect(try occurrences(context, on: date("2026-12-05")).isEmpty)
        #expect(try occurrences(context, on: date("2026-12-07")).count == 1)
        _ = try create(context, mask: RoutineWeekday.saturday.bit)
        #expect(try occurrences(context, on: date("2026-12-05")).count == 1)
    }

    @Test func completionIsIndependentPerDayAndIdempotentAndCanBeUndone() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let first = try #require(try occurrences(context, on: date("2026-12-04")).first)
        let stamp = try date("2026-12-04", "10:00")
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: first, at: stamp, in: context)
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: first, at: stamp.addingTimeInterval(60), in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).first?.completedAt == stamp)
        #expect(try occurrences(context, on: date("2026-12-05")).first?.isCompleted == false)
        try ScheduledTaskRecurrenceStore.setCompleted(false, for: first, in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).first?.isCompleted == false)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTaskOccurrenceRecord>()) == 1)
    }

    @Test func oneDayEditCanMoveAcrossDatesWithoutDuplicatingOrChangingTomorrow() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let first = try #require(try occurrences(context, on: date("2026-12-04")).first)
        var draft = first.draft
        draft.startDate = try date("2026-12-05", "12:00")
        draft.title = "Moved reading"
        try ScheduledTaskRecurrenceStore.update(first, draft: draft, scope: .occurrence, calendar: calendar, in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).isEmpty)
        let tomorrow = try occurrences(context, on: date("2026-12-05"))
        #expect(tomorrow.count == 2)
        #expect(Set(tomorrow.map(\.id)).count == 2)
        #expect(tomorrow.map(\.draft.title).contains("Moved reading"))
        #expect(tomorrow.map(\.draft.title).contains("Read"))
        let moved = try #require(tomorrow.first { $0.id == first.id })
        try ScheduledTaskRecurrenceStore.delete(moved, scope: .occurrence, in: context)
        #expect(try occurrences(context, on: date("2026-12-05")).count == 1)
    }

    @Test func futureEditsPreserveHistoryAndCompletionAndFutureDeletionStopsTheSeries() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let today = try #require(try occurrences(context, on: date("2026-12-05")).first)
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: today, in: context)
        var changed = today.draft
        changed.title = "New reading"
        changed.startDate = try date("2026-12-05", "11:00")
        try ScheduledTaskRecurrenceStore.update(today, draft: changed, scope: .future, calendar: calendar, in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).first?.draft.title == "Read")
        #expect(try occurrences(context, on: date("2026-12-05")).first?.isCompleted == true)
        #expect(try occurrences(context, on: date("2026-12-06")).first?.draft.title == "New reading")
        let sunday = try #require(try occurrences(context, on: date("2026-12-06")).first)
        try ScheduledTaskRecurrenceStore.delete(sunday, scope: .future, in: context)
        #expect(try occurrences(context, on: date("2026-12-05")).count == 1)
        #expect(try occurrences(context, on: date("2026-12-06")).isEmpty)
        #expect(try occurrences(context, on: date("2026-12-07")).isEmpty)
    }

    @Test func deletingFromTheFirstOccurrenceDoesNotResurrectTheOriginalTask() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let first = try #require(try occurrences(context, on: date("2026-12-04")).first)
        try ScheduledTaskRecurrenceStore.delete(first, scope: .future, in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).isEmpty)
        #expect(try occurrences(context, on: date("2026-12-05")).isEmpty)
    }

    @Test func recurrenceKeepsLocalTimeAcrossDSTAndIncludesLongOvernightOccurrences() throws {
        let container = try container(), context = container.mainContext
        var calendar = calendar
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        var draft = ScheduledTaskDraft(startingAt: try date("2026-03-06", "09:00", calendar: calendar))
        draft.title = "Morning"
        draft.repeatWeekdaysMask = 127
        _ = try ScheduledTaskStore.save(draft, calendar: calendar, in: context)
        let afterDST = try #require(try occurrences(context, on: date("2026-03-09", calendar: calendar), calendar: calendar).first)
        #expect(calendar.component(.hour, from: afterDST.draft.startDate) == 9)
        draft.title = "Overnight"
        draft.startDate = try date("2026-03-07", "23:30", calendar: calendar)
        draft.durationMinutes = 1440
        draft.repeatWeekdaysMask = RoutineWeekday.saturday.bit
        _ = try ScheduledTaskStore.save(draft, calendar: calendar, in: context)
        let monday = try occurrences(context, on: date("2026-03-09", "00:10", calendar: calendar), calendar: calendar)
        #expect(monday.contains { $0.draft.title == "Overnight" })
    }

    @Test func versionTwelveMigrationAndReopeningPreserveOneOffTasksAndRecurringHistory() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Recurrence.store")
        let id = UUID(), stamp = try date("2026-12-04", "10:00")
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV12.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration("Tasks", schema: schema, url: url, cloudKitDatabase: .none))
            let task = ScheduledTask(id: id, title: "Old task", iconName: "book", startDate: try date("2026-12-04"), durationMinutes: 30)
            task.completedAt = stamp
            old.mainContext.insert(task)
            try old.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        do {
            let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
                configurations: ModelConfiguration("Tasks", schema: schema, url: url, cloudKitDatabase: .none))
            let task = try #require(try migrated.mainContext.fetch(FetchDescriptor<ScheduledTask>()).first)
            #expect(task.id == id)
            #expect(task.completedAt == stamp)
            #expect(try occurrences(migrated.mainContext, on: date("2026-12-04")).first?.isRecurring == false)
            var draft = ScheduledTaskDraft(task: task)
            draft.repeatWeekdaysMask = 127
            try ScheduledTaskStore.save(draft, updating: task, calendar: calendar, in: migrated.mainContext)
            let tomorrow = try #require(try occurrences(migrated.mainContext, on: date("2026-12-05")).first)
            try ScheduledTaskRecurrenceStore.setCompleted(true, for: tomorrow, at: stamp, in: migrated.mainContext)
        }
        let reopened = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Tasks", schema: schema, url: url, cloudKitDatabase: .none))
        #expect(try occurrences(reopened.mainContext, on: date("2026-12-04")).first?.completedAt == stamp)
        #expect(try occurrences(reopened.mainContext, on: date("2026-12-05")).first?.completedAt == stamp)
        #expect(try occurrences(reopened.mainContext, on: date("2026-12-06")).first?.isCompleted == false)
    }

    @Test func realTimelineQueriesIncludeMovedOccurrencesAndExcludeUnrelatedHistory() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let first = try #require(try occurrences(context, on: date("2026-12-04")).first)
        var moved = first.draft
        moved.startDate = try date("2026-11-30", "14:00")
        try ScheduledTaskRecurrenceStore.update(first, draft: moved, scope: .occurrence, calendar: calendar, in: context)
        var unrelated = ScheduledTaskDraft(startingAt: try date("2020-01-01"))
        unrelated.title = "Old one-off"
        try ScheduledTaskStore.save(unrelated, calendar: calendar, in: context)
        let day = try date("2026-11-30")
        let versions = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>())
        let tasks = try context.fetch(ScheduledTaskRecurrenceStore.taskDescriptor(on: day, schedules: versions, calendar: calendar))
        let records = try context.fetch(ScheduledTaskRecurrenceStore.recordDescriptor(on: day, calendar: calendar))
        #expect(tasks.count == 1)
        #expect(records.count == 1)
        let displayed = ScheduledTaskRecurrence.occurrences(tasks: tasks, schedules: versions, records: records, on: day, calendar: calendar)
        #expect(displayed.first?.draft.startDate == moved.startDate)
    }

    @Test func changingRepeatToNeverOnlyKeepsTheSelectedOccurrenceAndEarlierHistory() throws {
        let container = try container(), context = container.mainContext
        _ = try create(context)
        let selected = try #require(try occurrences(context, on: date("2026-12-05")).first)
        var draft = selected.draft
        draft.repeatWeekdaysMask = 0
        try ScheduledTaskRecurrenceStore.update(selected, draft: draft, scope: .future, calendar: calendar, in: context)
        #expect(try occurrences(context, on: date("2026-12-04")).count == 1)
        #expect(try occurrences(context, on: date("2026-12-05")).count == 1)
        #expect(try occurrences(context, on: date("2026-12-06")).isEmpty)
    }
}
