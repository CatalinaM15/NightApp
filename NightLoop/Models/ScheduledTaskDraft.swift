import Foundation

struct ScheduledTaskDraft: Equatable {
    var title = ""
    var iconName = ScheduledTaskIcon.task.rawValue
    var startDate: Date
    var durationMinutes = 30
    var repeatWeekdaysMask = 0

    init(startingAt date: Date, durationMinutes: Int = 30) {
        startDate = date
        self.durationMinutes = durationMinutes
    }

    init(on date: Date, now: Date = .now, calendar: Calendar = .autoupdatingCurrent) {
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        startDate = calendar.date(bySettingHour: clock.hour ?? 9, minute: clock.minute ?? 0, second: 0, of: date) ?? date
    }

    init(task: ScheduledTask) {
        title = task.title
        iconName = task.iconName
        startDate = task.startDate
        durationMinutes = task.durationMinutes
    }

    func validated() throws -> Self {
        var result = self
        result.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.title.isEmpty else { throw ScheduledTaskError.emptyTitle }
        guard (1...1440).contains(durationMinutes) else { throw ScheduledTaskError.invalidDuration }
        guard startDate.timeIntervalSinceReferenceDate.isFinite,
              startDate >= .distantPast,
              startDate.addingTimeInterval(Double(durationMinutes) * 60) <= .distantFuture else {
            throw ScheduledTaskError.invalidDate
        }
        guard ScheduledTaskIcon(rawValue: iconName) != nil else { throw ScheduledTaskError.invalidIcon }
        guard repeatWeekdaysMask >= 0, repeatWeekdaysMask & ~RoutineSchedule.allDaysMask == 0 else { throw ScheduledTaskError.invalidRepeat }
        return result
    }
}
