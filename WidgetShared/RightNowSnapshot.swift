import Foundation

struct RightNowSnapshot: Codable, Equatable {
    let version: Int
    let updatedAt: Date
    let validUntil: Date
    let timeZoneIdentifier: String
    let calendarAvailable: Bool
    let activities: [RightNowActivity]
    var careItems: [WidgetCareItem]? = nil
    var cards: [WidgetCard]? = nil
    var cardsDate: Date? = nil
    var allDayTasks: [RightNowActivity]? = nil
    var daily: [WidgetDaily]? = nil
    var dailyDate: Date? = nil

    /// Daily as of `date`: a new day starts empty until the app publishes it.
    func daily(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> [WidgetDaily] {
        guard let daily, let day = dailyDate else { return [] }
        if calendar.isDate(day, inSameDayAs: date) { return daily }
        return daily.map { var item = $0; item.progress = 0; return item }
    }

    func state(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> RightNowState? {
        guard version == 1, date >= updatedAt, date < validUntil,
              timeZoneIdentifier == calendar.timeZone.identifier,
              let day = calendar.dateInterval(of: .day, for: date) else { return nil }
        let today = activities.filter { $0.endDate > date && $0.startDate < day.end && $0.endDate > $0.startDate }
            .sorted { $0.startDate == $1.startDate ? $0.id < $1.id : $0.startDate < $1.startDate }
        let current = today.filter { $0.startDate <= date }
        let next = today.first { $0.startDate > date }
        return RightNowState(current: current, next: next, freeUntil: current.isEmpty ? next?.startDate : nil,
            calendarAvailable: calendarAvailable)
    }

    func transitionDates(after date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return Array(Set(activities.flatMap { [$0.startDate, $0.endDate] } + [day.end, validUntil]))
            .filter { $0 > date && $0 <= min(day.end, validUntil) }.sorted()
    }

    func timelineActivities(at date: Date, limit: Int, calendar: Calendar = .autoupdatingCurrent) -> [RightNowActivity]? {
        guard state(at: date, calendar: calendar) != nil,
              let day = calendar.dateInterval(of: .day, for: date) else { return nil }
        let today = activities.filter { $0.startDate < day.end && $0.endDate > day.start && $0.endDate > $0.startDate }
            .sorted { $0.startDate == $1.startDate ? $0.id < $1.id : $0.startDate < $1.startDate }
        let currentIndex = today.firstIndex { $0.endDate > date } ?? today.count
        let start = min(max(0, currentIndex - 1), max(0, today.count - limit))
        return Array(today.dropFirst(start).prefix(max(0, limit)))
    }
}
