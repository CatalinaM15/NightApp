import Foundation
import SwiftData

@MainActor
enum ScheduledTaskStore {
    @discardableResult
    static func save(_ draft: ScheduledTaskDraft, updating task: ScheduledTask? = nil, calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws -> ScheduledTask {
        let draft = try draft.validated()
        let saved = task ?? ScheduledTask(title: draft.title, iconName: draft.iconName, startDate: draft.startDate, durationMinutes: draft.durationMinutes)
        try context.transaction {
            if task == nil { context.insert(saved) }
            _ = try stage(draft, updating: saved, calendar: calendar, in: context)
            try context.save()
        }
        return saved
    }

    static func stage(_ draft: ScheduledTaskDraft, updating task: ScheduledTask? = nil, calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws -> ScheduledTask {
        let draft = try draft.validated()
        let saved = task ?? ScheduledTask(title: draft.title, iconName: draft.iconName,
            startDate: draft.startDate, durationMinutes: draft.durationMinutes)
        if task == nil { context.insert(saved) }
        saved.title = draft.title
        saved.iconName = draft.iconName
        saved.startDate = draft.startDate
        saved.durationMinutes = draft.durationMinutes
        if draft.repeatWeekdaysMask != 0 {
            context.insert(ScheduledTaskSchedule(taskID: saved.id, draft: draft,
                effectiveDay: calendar.startOfDay(for: draft.startDate), calendar: calendar))
        }
        return saved
    }

    static func setCompleted(_ completed: Bool, for task: ScheduledTask, at date: Date = .now, in context: ModelContext) throws {
        guard task.isCompleted != completed else { return }
        try context.transaction {
            task.completedAt = completed ? date : nil
            try context.save()
        }
    }

    static func delete(_ task: ScheduledTask, in context: ModelContext) throws {
        try context.transaction {
            context.delete(task)
            try context.save()
        }
    }
}
