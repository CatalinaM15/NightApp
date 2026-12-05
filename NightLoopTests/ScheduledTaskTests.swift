import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Scheduled tasks")
struct ScheduledTaskTests {
    private func container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func draft() -> ScheduledTaskDraft {
        var draft = ScheduledTaskDraft(startingAt: Date(timeIntervalSinceReferenceDate: 800_000_000))
        draft.title = "  Read a chapter\n"
        draft.iconName = ScheduledTaskIcon.reading.rawValue
        return draft
    }

    @Test func creationTrimsTitleAndCompletionDoesNotChangeTimeProgress() throws {
        let container = try container()
        let context = container.mainContext
        let task = try ScheduledTaskStore.save(draft(), in: context)
        #expect(task.title == "Read a chapter")
        #expect(!task.isCompleted)
        let day = task.startDate
        let before = DayTimelineLayout.segments(for: DayTimelineItem.tasks([task]), on: day)
        let segment = try #require(before.first { $0.item != nil })
        let middle = task.startDate.addingTimeInterval(15 * 60)
        #expect(segment.progress(at: middle) == 0.5)
        try ScheduledTaskStore.setCompleted(true, for: task, at: middle, in: context)
        try ScheduledTaskStore.setCompleted(true, for: task, at: middle.addingTimeInterval(60), in: context)
        #expect(task.completedAt == middle)
        #expect(segment.progress(at: middle) == 0.5)
        #expect(DayTimelineItem.tasks([task]).first?.scheduledTaskID == task.id)
        try ScheduledTaskStore.setCompleted(false, for: task, in: context)
        #expect(task.completedAt == nil)
    }

    @Test func editingPreservesIdentityAndCompletionWhileUpdatingScheduleAndIcon() throws {
        let container = try container()
        let context = container.mainContext
        let task = try ScheduledTaskStore.save(draft(), in: context)
        let id = task.id
        let completedAt = task.startDate
        try ScheduledTaskStore.setCompleted(true, for: task, at: completedAt, in: context)
        var changed = ScheduledTaskDraft(task: task)
        changed.title = "Walk"
        changed.iconName = ScheduledTaskIcon.walking.rawValue
        changed.startDate = task.startDate.addingTimeInterval(3600)
        changed.durationMinutes = 45
        let updated = try ScheduledTaskStore.save(changed, updating: task, in: context)
        #expect(updated.id == id)
        #expect(updated.completedAt == completedAt)
        #expect(updated.endDate == changed.startDate.addingTimeInterval(45 * 60))
        #expect(updated.iconName == ScheduledTaskIcon.walking.rawValue)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 1)
    }

    @Test func invalidDraftsDoNotInsertOrModifyTasks() throws {
        let container = try container()
        let context = container.mainContext
        let task = try ScheduledTaskStore.save(draft(), in: context)
        var invalid = ScheduledTaskDraft(task: task)
        invalid.title = " \n "
        #expect(throws: ScheduledTaskError.emptyTitle) { try ScheduledTaskStore.save(invalid, updating: task, in: context) }
        #expect(task.title == "Read a chapter")
        invalid = draft()
        invalid.durationMinutes = 0
        #expect(throws: ScheduledTaskError.invalidDuration) { try ScheduledTaskStore.save(invalid, in: context) }
        invalid.durationMinutes = 1441
        #expect(throws: ScheduledTaskError.invalidDuration) { try invalid.validated() }
        invalid = draft()
        invalid.startDate = Date(timeIntervalSinceReferenceDate: .infinity)
        #expect(throws: ScheduledTaskError.invalidDate) { try invalid.validated() }
        invalid = draft()
        invalid.iconName = "not-an-icon"
        #expect(throws: ScheduledTaskError.invalidIcon) { try invalid.validated() }
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 1)
    }

    @Test func draftEditsAreDetachedUntilSavedAndDeletionPersists() throws {
        let container = try container()
        let context = container.mainContext
        let task = try ScheduledTaskStore.save(draft(), in: context)
        var unsaved = ScheduledTaskDraft(task: task)
        unsaved.title = "Never saved"
        unsaved.durationMinutes = 90
        #expect(task.title == "Read a chapter")
        #expect(task.durationMinutes == 30)
        try ScheduledTaskStore.delete(task, in: context)
        #expect(try context.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
    }

    @Test func versionElevenMigrationPreservesExistingDataAndTasksSurviveReopening() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Tasks.store")
        let routineID = UUID()
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV11.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none))
            let routine = Routine(id: routineID, title: "Existing routine")
            container.mainContext.insert(routine)
            container.mainContext.insert(RoutineCompletion(dayKey: "2026-12-04", completedAt: .now, timeZoneIdentifier: "America/Bogota", routine: routine))
            container.mainContext.insert(DailyNote(date: .now, text: "Keep my journal"))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        let taskID: UUID
        do {
            let container = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
                configurations: ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none))
            let context = container.mainContext
            let routine = try #require(context.fetch(FetchDescriptor<Routine>()).first)
            #expect(routine.id == routineID)
            #expect(routine.completions.count == 1)
            #expect(try context.fetch(FetchDescriptor<DailyNote>()).first?.text == "Keep my journal")
            let task = try ScheduledTaskStore.save(draft(), in: context)
            try ScheduledTaskStore.setCompleted(true, for: task, in: context)
            taskID = task.id
        }
        let reopened = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none))
        let saved = try #require(reopened.mainContext.fetch(FetchDescriptor<ScheduledTask>()).first)
        #expect(saved.id == taskID)
        #expect(saved.title == "Read a chapter")
        #expect(saved.isCompleted)
        #expect(saved.iconName == ScheduledTaskIcon.reading.rawValue)
        #expect(saved.durationMinutes == 30)
        try ScheduledTaskStore.delete(saved, in: reopened.mainContext)
        let final = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none))
        #expect(try final.mainContext.fetchCount(FetchDescriptor<ScheduledTask>()) == 0)
    }
}
