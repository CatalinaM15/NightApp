import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Drag rescheduling")
struct ScheduledTaskReschedulingTests {
    @Test func conflictPreviewExcludesTheDraggedOccurrenceAndTouchingBoundaries() throws {
        let container = try container(), context = container.mainContext
        let source = try create(context)
        let start = source.draft.startDate
        func item(_ id: String, _ from: Double, _ to: Double, occurrenceID: String? = nil) -> DayTimelineItem {
            DayTimelineItem(id: id, title: id, iconName: "calendar", startDate: start.addingTimeInterval(from * 60),
                endDate: start.addingTimeInterval(to * 60), subtitle: "", scheduledTaskID: source.task.id, occurrenceID: occurrenceID)
        }
        let items = DayTimelineItem.occurrences([source]) + [item("Meeting", 15, 30), item("Next", 45, 60),
            item("Previous", -15, 0), item("Another occurrence", 35, 40, occurrenceID: "another")]
        let conflicts = ScheduledTaskRescheduling.conflicts(for: source, startingAt: start, items: items)
        #expect(conflicts.map(\.title) == ["Meeting", "Another occurrence"])
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "America/Bogota")!
        return value
    }
    private func date(_ day: String = "2026-12-05", _ time: String = "09:00") throws -> Date {
        try ScheduledTaskTimeInput.parse(date: day, time: time, calendar: calendar)
    }
    private func container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }
    private func occurrences(_ context: ModelContext, _ day: String = "2026-12-05") throws -> [ScheduledTaskOccurrence] {
        ScheduledTaskRecurrence.occurrences(tasks: try context.fetch(FetchDescriptor<ScheduledTask>()),
            schedules: try context.fetch(FetchDescriptor<ScheduledTaskSchedule>()),
            records: try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()), on: try date(day), calendar: calendar)
    }
    private func create(_ context: ModelContext, repeating: Bool = false) throws -> ScheduledTaskOccurrence {
        var draft = ScheduledTaskDraft(startingAt: try date())
        draft.title = "Reading"
        draft.durationMinutes = 45
        draft.repeatWeekdaysMask = repeating ? 127 : 0
        try ScheduledTaskStore.save(draft, calendar: calendar, in: context)
        return try #require(try occurrences(context).first)
    }

    @Test func compressedGapDropUsesItsTimeIntervalAndSnapsToFiveMinutes() throws {
        let start = try date("2026-12-05", "12:00")
        let gap = DayTimelineSegment(id: "gap", item: nil, startDate: start, endDate: start.addingTimeInterval(4 * 3600), overlapsPrevious: false)
        #expect(try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: 0.5, on: start, calendar: calendar) == date("2026-12-05", "14:00"))
        #expect(try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: 0.3, on: start, calendar: calendar) == date("2026-12-05", "13:10"))
        #expect(throws: ScheduledTaskError.invalidDate) { try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: .nan, on: start, calendar: calendar) }
    }

    @Test func droppingAtTheDayEndStaysOnTheDisplayedDate() throws {
        let start = try date("2026-12-05", "23:00")
        let gap = DayTimelineSegment(id: "gap", item: nil, startDate: start, endDate: start.addingTimeInterval(3600), overlapsPrevious: false)
        #expect(try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: 1, on: start, calendar: calendar) == date("2026-12-05", "23:55"))
        #expect(try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: -1, on: start, calendar: calendar) == start)
    }

    @Test func oneOffMoveAndUndoPreserveDurationAndCompletion() throws {
        let container = try container(), context = container.mainContext
        let first = try create(context)
        let stamp = try date("2026-12-05", "10:00")
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: first, at: stamp, in: context)
        let undo = try ScheduledTaskRecurrenceStore.reschedule(first, to: date("2026-12-05", "15:30"), scope: .occurrence, calendar: calendar, in: context)
        #expect(first.task.startDate == (try date("2026-12-05", "15:30")))
        #expect(first.task.durationMinutes == 45)
        #expect(first.task.completedAt == stamp)
        try undo()
        #expect(first.task.startDate == first.draft.startDate)
        #expect(first.task.completedAt == stamp)
    }

    @Test func recurringMoveIsIndependentAndUndoKeepsCompletionMadeAfterMoving() throws {
        let container = try container(), context = container.mainContext
        let first = try create(context, repeating: true)
        let undo = try ScheduledTaskRecurrenceStore.reschedule(first, to: date("2026-12-05", "14:00"), scope: .occurrence, calendar: calendar, in: context)
        let moved = try #require(try occurrences(context).first)
        #expect(moved.draft.durationMinutes == 45)
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: moved, in: context)
        #expect(try occurrences(context, "2026-12-06").first?.draft.startDate == date("2026-12-06"))
        try undo()
        #expect(try occurrences(context).first?.draft.startDate == first.draft.startDate)
        #expect(try occurrences(context).first?.isCompleted == true)
    }

    @Test func futureMoveAndUndoRestoreSeriesAndAnExistingOneDayOverride() throws {
        let container = try container(), context = container.mainContext
        let first = try create(context, repeating: true)
        var custom = first.draft
        custom.startDate = try date("2026-12-05", "10:00")
        try ScheduledTaskRecurrenceStore.update(first, draft: custom, scope: .occurrence, calendar: calendar, in: context)
        let overridden = try #require(try occurrences(context).first)
        let undo = try ScheduledTaskRecurrenceStore.reschedule(overridden, to: date("2026-12-05", "16:00"), scope: .future, calendar: calendar, in: context)
        #expect(try occurrences(context).first?.draft.startDate == date("2026-12-05", "16:00"))
        #expect(try occurrences(context, "2026-12-06").first?.draft.startDate == date("2026-12-06", "16:00"))
        let moved = try #require(try occurrences(context).first)
        try ScheduledTaskRecurrenceStore.setCompleted(true, for: moved, in: context)
        try undo()
        #expect(try occurrences(context).first?.draft.startDate == custom.startDate)
        #expect(try occurrences(context).first?.isCompleted == true)
        #expect(try occurrences(context, "2026-12-06").first?.draft.startDate == date("2026-12-06"))
    }

    @Test func undoRefusesToOverwriteASubsequentScheduleEdit() throws {
        let container = try container(), context = container.mainContext
        let first = try create(context, repeating: true)
        let undo = try ScheduledTaskRecurrenceStore.reschedule(first, to: date("2026-12-05", "14:00"), scope: .future, calendar: calendar, in: context)
        let moved = try #require(try occurrences(context).first)
        var edited = moved.draft
        edited.title = "Changed after the move"
        try ScheduledTaskRecurrenceStore.update(moved, draft: edited, scope: .future, calendar: calendar, in: context)
        #expect(throws: ScheduledTaskError.scheduleChanged) { try undo() }
        #expect(try occurrences(context).first?.draft.title == edited.title)
    }

    @Test func invalidFutureDateMoveDoesNotChangeTheSeries() throws {
        let container = try container(), context = container.mainContext
        let first = try create(context, repeating: true)
        #expect(throws: ScheduledTaskError.invalidSeriesDrag) {
            try ScheduledTaskRecurrenceStore.reschedule(first, to: date("2026-12-06"), scope: .future, calendar: calendar, in: context)
        }
        #expect(try occurrences(context).first?.draft.startDate == first.draft.startDate)
    }

    @Test func snappingThroughDaylightSavingUsesValidLocalTimes() throws {
        var calendar = calendar
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        let start = try ScheduledTaskTimeInput.parse(date: "2026-03-08", time: "01:55", calendar: calendar)
        let gap = DayTimelineSegment(id: "dst", item: nil, startDate: start, endDate: start.addingTimeInterval(600), overlapsPrevious: false)
        let proposed = try ScheduledTaskRescheduling.proposedStart(in: gap, fraction: 0.5, on: start, calendar: calendar)
        #expect(ScheduledTaskTimeInput.timeText(proposed, calendar: calendar) == "03:00")
    }
}
