import Foundation
import SwiftData

@MainActor
enum AllDayTaskStore {
    @discardableResult
    static func save(title: String, iconName: String, date: Date, updating task: AllDayTask? = nil,
                     calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws -> AllDayTask {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw ScheduledTaskError.emptyTitle }
        guard ScheduledTaskIcon(rawValue: iconName) != nil else { throw ScheduledTaskError.invalidIcon }
        guard date.timeIntervalSinceReferenceDate.isFinite, date >= .distantPast, date <= .distantFuture else { throw ScheduledTaskError.invalidDate }
        let saved = task ?? AllDayTask(title: title, iconName: iconName, date: calendar.startOfDay(for: date))
        try context.transaction {
            if task == nil { context.insert(saved) }
            saved.title = title
            saved.iconName = iconName
            saved.date = calendar.startOfDay(for: date)
            try context.save()
        }
        return saved
    }

    static func delete(_ task: AllDayTask, in context: ModelContext) throws {
        try context.transaction { context.delete(task); try context.save() }
    }

    @discardableResult
    static func schedule(_ task: AllDayTask, draft: ScheduledTaskDraft, in context: ModelContext) throws -> ScheduledTask {
        let draft = try draft.validated()
        guard task.modelContext === context, !task.isDeleted else { throw ScheduledTaskError.scheduleChanged }
        let saved = ScheduledTask(title: draft.title, iconName: draft.iconName, startDate: draft.startDate, durationMinutes: draft.durationMinutes)
        try context.transaction {
            context.insert(saved)
            _ = try ScheduledTaskStore.stage(draft, updating: saved, in: context)
            context.delete(task)
            try context.save()
        }
        return saved
    }

    @discardableResult
    static func makeAllDay(_ occurrence: ScheduledTaskOccurrence, draft: ScheduledTaskDraft, in context: ModelContext) throws -> AllDayTask {
        let draft = try draft.validated()
        guard occurrence.task.modelContext === context, !occurrence.task.isDeleted else { throw ScheduledTaskError.scheduleChanged }
        if occurrence.isRecurring {
            let key = occurrence.id
            if try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>(predicate: #Predicate { $0.key == key })).first?.isSkipped == true {
                throw ScheduledTaskError.scheduleChanged
            }
        }
        let allDay = AllDayTask(title: draft.title, iconName: draft.iconName, date: Calendar.autoupdatingCurrent.startOfDay(for: draft.startDate))
        try context.transaction {
            context.insert(allDay)
            try ScheduledTaskRecurrenceStore.stageOccurrenceDeletion(occurrence, in: context)
            try context.save()
        }
        return allDay
    }
}
