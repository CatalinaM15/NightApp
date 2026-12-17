import Foundation

struct DayTimelineSegment: Identifiable, Equatable {
    let id: String
    let item: DayTimelineItem?
    let startDate: Date
    let endDate: Date
    let overlapsPrevious: Bool

    var duration: TimeInterval { endDate.timeIntervalSince(startDate) }
    var height: Double {
        item == nil ? min(104, max(64, duration / 60 * 0.6)) : max(46, duration / 60 * (112.0 / 60))
    }

    func isVisible(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        item != nil || (endDate > date && startDate > calendar.startOfDay(for: startDate))
    }

    func contains(_ date: Date) -> Bool { startDate <= date && date < endDate }

    func freeDuration(at date: Date) -> TimeInterval {
        max(0, endDate.timeIntervalSince(max(startDate, date)))
    }

    func progress(at date: Date) -> Double {
        guard duration > 0 else { return 0 }
        return min(1, max(0, date.timeIntervalSince(startDate) / duration))
    }

    func showsFreeTime(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard item == nil, startDate > calendar.startOfDay(for: startDate),
              let evening = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: startDate) else { return false }
        return max(startDate, now) < evening
    }

    func offersAddTask(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard item == nil, freeDuration(at: now) >= 3600,
              let morning = calendar.date(bySettingHour: 6, minute: 0, second: 0, of: startDate),
              let evening = calendar.date(bySettingHour: 22, minute: 0, second: 0, of: startDate) else { return false }
        return startDate >= morning && endDate <= evening
    }

    func taskDraft(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> ScheduledTaskDraft? {
        guard item == nil, now < endDate else { return nil }
        var start = startDate
        if contains(now) {
            guard let minute = calendar.dateInterval(of: .minute, for: now)?.start else { return nil }
            var advance = (5 - calendar.component(.minute, from: now) % 5) % 5
            if advance == 0 && now > minute { advance = 5 }
            guard let rounded = calendar.date(byAdding: .minute, value: advance, to: minute) else { return nil }
            start = rounded
        }
        let minutes = min(30, Int(floor(endDate.timeIntervalSince(start) / 60)))
        guard start >= startDate, minutes >= 1 else { return nil }
        return ScheduledTaskDraft(startingAt: start, durationMinutes: minutes)
    }

    static func durationLabel(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(ceil(seconds / 60)))
        return Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}
