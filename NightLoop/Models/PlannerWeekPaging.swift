import Foundation

struct PlannerWeekPaging {
    private(set) var weeks: [Date]
    var visibleWeek: Date?

    init(date: Date, calendar: Calendar = .autoupdatingCurrent) {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        weeks = [-7, 0, 7].compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        visibleWeek = start
    }

    mutating func reveal(_ date: Date, calendar: Calendar = .autoupdatingCurrent) {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        if !weeks.contains(start) { self = Self(date: date, calendar: calendar) }
        visibleWeek = start
    }

    mutating func selectedDate(relativeTo date: Date, calendar: Calendar = .autoupdatingCurrent) -> Date? {
        guard let visibleWeek, weeks.contains(visibleWeek),
              let oldWeek = calendar.dateInterval(of: .weekOfYear, for: date)?.start else { return nil }
        if visibleWeek == weeks.first, let previous = calendar.date(byAdding: .day, value: -7, to: visibleWeek) {
            weeks.insert(previous, at: 0)
        }
        if visibleWeek == weeks.last, let next = calendar.date(byAdding: .day, value: 7, to: visibleWeek) {
            weeks.append(next)
        }
        let offset = calendar.dateComponents([.day], from: oldWeek, to: calendar.startOfDay(for: date)).day ?? 0
        return calendar.date(byAdding: .day, value: offset, to: visibleWeek)
    }
}
