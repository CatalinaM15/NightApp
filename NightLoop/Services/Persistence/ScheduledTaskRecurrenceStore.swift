import Foundation
import SwiftData

@MainActor
enum ScheduledTaskRecurrenceStore {
    static func reschedule(_ occurrence: ScheduledTaskOccurrence, to start: Date, scope: ScheduledTaskEditScope,
                           calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws -> () throws -> Void {
        var draft = occurrence.draft
        draft.startDate = start
        _ = try draft.validated()
        if !occurrence.isRecurring {
            let oldStart = occurrence.task.startDate
            try context.transaction { occurrence.task.startDate = start; try context.save() }
            return {
                guard occurrence.task.modelContext != nil, occurrence.task.startDate == start else { throw ScheduledTaskError.scheduleChanged }
                try context.transaction { occurrence.task.startDate = oldStart; try context.save() }
            }
        }
        if scope == .occurrence {
            let key = occurrence.id
            let existing = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>(predicate: #Predicate { $0.key == key })).first
            let before = existing.flatMap(overrideDraft)
            try update(occurrence, draft: draft, scope: scope, calendar: calendar, in: context)
            let saved = try record(for: occurrence, in: context)
            let after = overrideDraft(saved)
            return {
                guard occurrence.task.modelContext != nil, saved.modelContext != nil, overrideDraft(saved) == after else { throw ScheduledTaskError.scheduleChanged }
                try context.transaction {
                    saved.overrideStart = before?.startDate
                    saved.overrideTitle = before?.title ?? ""
                    saved.overrideIcon = before?.iconName ?? "checklist"
                    saved.overrideDuration = before?.durationMinutes ?? 30
                    try context.save()
                }
            }
        }
        // shortcut: future drag moves stay on the origin day; use the editor for series date changes.
        guard calendar.isDate(start, inSameDayAs: occurrence.originDate) else { throw ScheduledTaskError.invalidSeriesDrag }
        let before = try scheduleSnapshots(for: occurrence.task.id, in: context)
        let key = occurrence.id
        let existing = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>(predicate: #Predicate { $0.key == key })).first
        let oldOverride = existing.flatMap(overrideDraft)
        try context.transaction {
            try update(occurrence, draft: draft, scope: scope, calendar: calendar, in: context)
            existing?.overrideStart = nil
            try context.save()
        }
        let after = try scheduleSnapshots(for: occurrence.task.id, in: context)
        return {
            guard occurrence.task.modelContext != nil, existing?.overrideStart == nil,
                  try scheduleSnapshots(for: occurrence.task.id, in: context) == after else { throw ScheduledTaskError.scheduleChanged }
            let id = occurrence.task.id
            let current = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>(predicate: #Predicate { $0.taskID == id }))
            try context.transaction {
                current.forEach(context.delete)
                before.forEach { context.insert($0.restored()) }
                if let existing {
                    existing.overrideStart = oldOverride?.startDate
                    existing.overrideTitle = oldOverride?.title ?? ""
                    existing.overrideIcon = oldOverride?.iconName ?? "checklist"
                    existing.overrideDuration = oldOverride?.durationMinutes ?? 30
                }
                try context.save()
            }
        }
    }

    private static func overrideDraft(_ record: ScheduledTaskOccurrenceRecord) -> ScheduledTaskDraft? {
        guard let start = record.overrideStart else { return nil }
        var draft = ScheduledTaskDraft(startingAt: start, durationMinutes: record.overrideDuration)
        draft.title = record.overrideTitle
        draft.iconName = record.overrideIcon
        return draft
    }

    private static func scheduleSnapshots(for id: UUID, in context: ModelContext) throws -> [ScheduledTaskScheduleSnapshot] {
        try context.fetch(FetchDescriptor<ScheduledTaskSchedule>(predicate: #Predicate { $0.taskID == id }))
            .map(ScheduledTaskScheduleSnapshot.init).sorted { $0.id.uuidString < $1.id.uuidString }
    }

    static func taskDescriptor(on date: Date, schedules: [ScheduledTaskSchedule], calendar: Calendar = .autoupdatingCurrent) -> FetchDescriptor<ScheduledTask> {
        let start = calendar.startOfDay(for: date)
        let earliest = start.addingTimeInterval(-24 * 3600)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let ids = Array(Set(schedules.map(\.taskID)))
        return FetchDescriptor(predicate: #Predicate {
            ($0.startDate >= earliest && $0.startDate < end) || ids.contains($0.id)
        }, sortBy: [SortDescriptor(\.startDate)])
    }

    static func recordDescriptor(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> FetchDescriptor<ScheduledTaskOccurrenceRecord> {
        let start = calendar.startOfDay(for: date)
        let earliest = start.addingTimeInterval(-24 * 3600)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start
        let low = CivilDay(date: earliest, calendar: calendar).key
        let high = CivilDay(date: start, calendar: calendar).key
        let absent = Date.distantPast
        return FetchDescriptor(predicate: #Predicate {
            ($0.dayKey >= low && $0.dayKey <= high) || (($0.overrideStart ?? absent) >= earliest && ($0.overrideStart ?? absent) < end)
        })
    }

    private static func record(for occurrence: ScheduledTaskOccurrence, in context: ModelContext) throws -> ScheduledTaskOccurrenceRecord {
        let key = occurrence.id
        let descriptor = FetchDescriptor<ScheduledTaskOccurrenceRecord>(predicate: #Predicate { $0.key == key })
        if let existing = try context.fetch(descriptor).first { return existing }
        let created = ScheduledTaskOccurrenceRecord(taskID: occurrence.task.id, dayKey: occurrence.dayKey)
        created.completedAt = occurrence.completedAt
        context.insert(created)
        return created
    }

    static func setCompleted(_ completed: Bool, for occurrence: ScheduledTaskOccurrence, at date: Date = .now, in context: ModelContext) throws {
        try context.transaction {
            try stageCompletion(completed, for: occurrence, at: date, in: context)
            try context.save()
        }
    }

    // Stage bulk actions without intermediate saves; the caller commits one transaction.
    static func stageCompletion(_ completed: Bool, for occurrence: ScheduledTaskOccurrence, at date: Date = .now, in context: ModelContext) throws {
        if !occurrence.isRecurring {
            if occurrence.task.isCompleted != completed { occurrence.task.completedAt = completed ? date : nil }
        } else {
            let record = try record(for: occurrence, in: context)
            if (record.completedAt != nil) != completed { record.completedAt = completed ? date : nil }
        }
    }

    static func stageReschedule(_ occurrence: ScheduledTaskOccurrence, to start: Date, in context: ModelContext) throws {
        var draft = occurrence.draft
        draft.startDate = start
        draft = try draft.validated()
        if !occurrence.isRecurring { occurrence.task.startDate = start }
        else { try stageOccurrenceDraft(occurrence, draft: draft, in: context) }
    }

    private static func stageOccurrenceDraft(_ occurrence: ScheduledTaskOccurrence, draft: ScheduledTaskDraft, in context: ModelContext) throws {
        let record = try record(for: occurrence, in: context)
        record.overrideStart = draft.startDate
        record.overrideTitle = draft.title
        record.overrideIcon = draft.iconName
        record.overrideDuration = draft.durationMinutes
    }

    static func update(_ occurrence: ScheduledTaskOccurrence, draft: ScheduledTaskDraft, scope: ScheduledTaskEditScope,
                       calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws {
        let draft = try draft.validated()
        if !occurrence.isRecurring {
            try ScheduledTaskStore.save(draft, updating: occurrence.task, calendar: calendar, in: context)
            return
        }
        try context.transaction {
            switch scope {
            case .occurrence:
                try stageOccurrenceDraft(occurrence, draft: draft, in: context)
            case .future:
                guard calendar.startOfDay(for: draft.startDate) >= occurrence.originDate else { throw ScheduledTaskError.invalidDate }
                try truncate(occurrence, keepClosedVersion: false, in: context)
                context.insert(ScheduledTaskSchedule(taskID: occurrence.task.id, draft: draft, effectiveDay: occurrence.originDate, calendar: calendar))
            }
            try context.save()
        }
    }

    static func delete(_ occurrence: ScheduledTaskOccurrence, scope: ScheduledTaskEditScope, in context: ModelContext) throws {
        if !occurrence.isRecurring { try ScheduledTaskStore.delete(occurrence.task, in: context); return }
        try context.transaction {
            switch scope {
            case .occurrence: try stageOccurrenceDeletion(occurrence, in: context)
            case .future: try truncate(occurrence, in: context)
            }
            try context.save()
        }
    }

    static func stageOccurrenceDeletion(_ occurrence: ScheduledTaskOccurrence, in context: ModelContext) throws {
        if occurrence.isRecurring { try record(for: occurrence, in: context).isSkipped = true }
        else { context.delete(occurrence.task) }
    }

    private static func truncate(_ occurrence: ScheduledTaskOccurrence, keepClosedVersion: Bool = true, in context: ModelContext) throws {
        let id = occurrence.task.id
        let versions = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>(predicate: #Predicate { $0.taskID == id }))
        for version in versions {
            if version.effectiveDay >= occurrence.originDate { context.delete(version) }
            else if version.endsBefore == nil || version.endsBefore! > occurrence.originDate { version.endsBefore = occurrence.originDate }
        }
        // Keep a closed version so a fully removed series cannot fall back to a one-off task.
        if keepClosedVersion && versions.allSatisfy({ $0.effectiveDay >= occurrence.originDate }) {
            var draft = occurrence.draft
            draft.startDate = occurrence.originDate
            let closed = ScheduledTaskSchedule(taskID: id, draft: draft, effectiveDay: occurrence.originDate)
            closed.endsBefore = occurrence.originDate
            context.insert(closed)
        }
    }
}
