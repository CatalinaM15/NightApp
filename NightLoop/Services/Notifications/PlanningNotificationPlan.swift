import Foundation

@MainActor
enum PlanningNotificationPlan {
    static func timeline(tasks: [ScheduledTask], schedules: [ScheduledTaskSchedule], records: [ScheduledTaskOccurrenceRecord],
                         now: Date, calendar: Calendar = .autoupdatingCurrent) -> (alerts: [PlanningNotification], overdue: [ScheduledTaskOccurrence]) {
        let end = calendar.date(byAdding: .day, value: 28, to: now)!
        var occurrences: [String: ScheduledTaskOccurrence] = [:]
        let recurringIDs = Set(schedules.map(\.taskID))
        for task in tasks where !recurringIDs.contains(task.id) {
            let occurrence = ScheduledTaskOccurrence(task: task, originDate: calendar.startOfDay(for: task.startDate),
                dayKey: CivilDay(date: task.startDate, calendar: calendar).key, draft: ScheduledTaskDraft(task: task),
                completedAt: task.completedAt, isRecurring: false)
            occurrences[occurrence.id] = occurrence
        }
        let recurring = tasks.filter { recurringIDs.contains($0.id) }
        let first = (schedules.map(\.startDate) + records.compactMap(\.overrideStart)).min() ?? now
        var day = calendar.startOfDay(for: first)
        while !recurring.isEmpty && day <= end {
            for occurrence in ScheduledTaskRecurrence.occurrences(tasks: recurring, schedules: schedules, records: records, on: day, calendar: calendar) {
                occurrences[occurrence.id] = occurrence
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        let unfinished = occurrences.values.filter { !$0.isCompleted }.sorted { $0.draft.startDate < $1.draft.startDate }
        // Only today's: earlier days are cleared with Complete Earlier, not by a notification.
        let overdue = unfinished.filter { DayMarker(title: $0.draft.title) == nil && calendar.isDate($0.draft.startDate, inSameDayAs: now)
            && $0.draft.startDate.addingTimeInterval(Double($0.draft.durationMinutes) * 60) <= now }
        let alerts = unfinished.filter { $0.draft.startDate > now && $0.draft.startDate <= end }.prefix(48).map {
            PlanningNotification(id: "timeline.\($0.id)", title: "Time for \($0.draft.title)", body: "Your scheduled activity is starting.",
                date: $0.draft.startDate, destination: "timeline", timelineDate: $0.draft.startDate)
        }
        return (alerts, overdue)
    }

    static func maintenance(items: [MaintenanceItem], now: Date, calendar: Calendar = .autoupdatingCurrent) -> [PlanningNotification] {
        var result: [PlanningNotification] = []
        var after = now
        for _ in 0..<4 {
            guard let saturday = calendar.nextDate(after: after, matching: DateComponents(hour: 9, minute: 0, second: 0, weekday: 7), matchingPolicy: .nextTime) else { break }
            let due = items.filter {
                MaintenanceKind.visible($0.kind) != nil && $0.frequency != MaintenanceFrequency.weekly.rawValue && ($0.daysUntilDue(on: saturday, calendar: calendar).map { $0 <= 7 } ?? false)
            }.sorted { ($0.daysUntilDue(on: saturday, calendar: calendar) ?? 0) < ($1.daysUntilDue(on: saturday, calendar: calendar) ?? 0) }
            if let first = due.first {
                let names = due.prefix(5).map(\.title).joined(separator: ", ")
                let extra = due.count > 5 ? ", and \(due.count - 5) more" : ""
                result.append(PlanningNotification(id: "maintenance.\(CivilDay(date: saturday, calendar: calendar).key)",
                    title: "Your weekly care check", body: "This week, check on: \(names)\(extra).",
                    date: saturday, destination: first.kind, timelineDate: nil))
            }
            after = saturday
        }
        return result
    }

    static func shouldAlertOverdue(count: Int, lastAlert: Date?, now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        count > 3 && !(lastAlert.map { calendar.isDate($0, inSameDayAs: now) } ?? false)
    }
}
