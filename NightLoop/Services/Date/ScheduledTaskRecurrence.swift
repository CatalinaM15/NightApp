import Foundation

enum ScheduledTaskRecurrence {
    static func occurrences(tasks: [ScheduledTask], schedules: [ScheduledTaskSchedule], records: [ScheduledTaskOccurrenceRecord],
                            on date: Date, calendar: Calendar = .autoupdatingCurrent) -> [ScheduledTaskOccurrence] {
        guard let range = calendar.dayRange(containing: date),
              let previous = calendar.date(byAdding: .day, value: -1, to: range.lowerBound) else { return [] }
        var result: [ScheduledTaskOccurrence] = []
        for task in tasks {
            let versions = schedules.filter { $0.taskID == task.id }
            if versions.isEmpty {
                if task.startDate < range.upperBound && task.endDate > range.lowerBound {
                    result.append(ScheduledTaskOccurrence(task: task, originDate: calendar.startOfDay(for: task.startDate),
                        dayKey: CivilDay(date: task.startDate, calendar: calendar).key, draft: ScheduledTaskDraft(task: task), completedAt: task.completedAt, isRecurring: false))
                }
                continue
            }
            let exceptions = records.filter { $0.taskID == task.id }
            let earliest = calendar.startOfDay(for: range.lowerBound.addingTimeInterval(-24 * 3600))
            var days = Set([earliest, previous, range.lowerBound])
            for record in exceptions where record.overrideStart != nil {
                if let origin = try? ScheduledTaskTimeInput.parse(date: record.dayKey, time: "12:00", calendar: calendar) {
                    days.insert(calendar.startOfDay(for: origin))
                }
            }
            for day in days {
                let key = CivilDay(date: day, calendar: calendar).key
                let record = exceptions.first { $0.dayKey == key }
                guard record?.isSkipped != true,
                      let version = versions.filter({ $0.effectiveDay <= day && ($0.endsBefore.map { day < $0 } ?? true) })
                        .max(by: { $0.effectiveDay < $1.effectiveDay }) else { continue }
                let firstDay = calendar.startOfDay(for: version.startDate)
                let matches = version.weekdaysMask == 0 ? calendar.isDate(day, inSameDayAs: firstDay)
                    : day >= firstDay && RoutineSchedule.includes(date: day, mask: version.weekdaysMask, calendar: calendar)
                guard matches || record?.overrideStart != nil else { continue }
                guard let start = calendar.date(bySettingHour: version.hour, minute: version.minute, second: 0, of: day),
                      calendar.isDate(start, inSameDayAs: day) else { continue }
                var draft = ScheduledTaskDraft(startingAt: start, durationMinutes: version.durationMinutes)
                draft.title = version.title
                draft.iconName = version.iconName
                draft.repeatWeekdaysMask = version.weekdaysMask
                if let overrideStart = record?.overrideStart, let record {
                    draft.startDate = overrideStart
                    draft.title = record.overrideTitle
                    draft.iconName = record.overrideIcon
                    draft.durationMinutes = record.overrideDuration
                }
                guard draft.startDate < range.upperBound,
                      draft.startDate.addingTimeInterval(Double(draft.durationMinutes) * 60) > range.lowerBound else { continue }
                let completed = record.map { $0.completedAt } ?? (calendar.isDate(day, inSameDayAs: task.startDate) ? task.completedAt : nil)
                result.append(ScheduledTaskOccurrence(task: task, originDate: day, dayKey: key,
                    draft: draft, completedAt: completed, isRecurring: true))
            }
        }
        return result.sorted { $0.draft.startDate < $1.draft.startDate }
    }
}
