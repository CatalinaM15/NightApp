import Foundation
import SwiftData

@MainActor
struct TimelinePastCompletion {
    let tasks: [ScheduledTaskOccurrence]
    let eventIDs: [String]
    var count: Int { tasks.count + eventIDs.count }
    static let daysBack = 30

    init(occurrences: [ScheduledTaskOccurrence], items: [DayTimelineItem], completedEventIDs: Set<String>, before now: Date) {
        let ended = items.filter { $0.endDate <= now }
        let endedOccurrenceIDs = Set(ended.compactMap(\.occurrenceID))
        tasks = occurrences.filter { !$0.isCompleted && DayMarker(title: $0.draft.title) == nil && endedOccurrenceIDs.contains($0.id) }
        eventIDs = ended.filter { $0.calendarID != nil && !completedEventIDs.contains($0.id) }.map(\.id)
    }

    /// Everything unfinished that ended in the last 30 days, up to the end of the viewed day.
    static func earlier(viewing date: Date, now: Date, tasks: [ScheduledTask], schedules: [ScheduledTaskSchedule],
                        records: [ScheduledTaskOccurrenceRecord], completedEventIDs: Set<String>,
                        events: (Date) -> [NightLoopCalendarEvent], calendar: Calendar = .autoupdatingCurrent) -> Self {
        let cutoff = min(now, calendar.dayRange(containing: date)?.upperBound ?? now)
        var day = calendar.date(byAdding: .day, value: -daysBack, to: calendar.startOfDay(for: now))!
        var occurrences: [String: ScheduledTaskOccurrence] = [:]
        var appointments: [String: NightLoopCalendarEvent] = [:]
        while day < cutoff {
            for occurrence in ScheduledTaskRecurrence.occurrences(tasks: tasks, schedules: schedules, records: records, on: day, calendar: calendar) {
                occurrences[occurrence.id] = occurrence
            }
            for event in events(day) { appointments[event.id] = event }
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        let all = Array(occurrences.values)
        return Self(occurrences: all, items: DayTimelineItem.occurrences(all) + DayTimelineItem.appointments(Array(appointments.values)),
                    completedEventIDs: completedEventIDs, before: cutoff)
    }

    func complete(at date: Date = .now, in context: ModelContext) throws -> () throws -> Void {
        try setCompleted(true, at: date, in: context)
        return { try self.setCompleted(false, at: date, in: context) }
    }

    private func setCompleted(_ completed: Bool, at date: Date, in context: ModelContext) throws {
        guard tasks.allSatisfy({ $0.task.modelContext === context && !$0.task.isDeleted }) else {
            throw ScheduledTaskError.scheduleChanged
        }
        try context.transaction {
            for task in tasks {
                try ScheduledTaskRecurrenceStore.stageCompletion(completed, for: task, at: date, in: context)
            }
            for eventID in eventIDs {
                try CalendarEventCompletionStore.stageCompleted(completed, eventID: eventID, at: date, in: context)
            }
            try context.save()
        }
    }
}
