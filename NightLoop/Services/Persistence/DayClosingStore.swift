import Foundation
import SwiftData

@MainActor
enum DayClosingStore {
    static func closed(_ date: Date, calendar: Calendar = .autoupdatingCurrent, in days: [ClosedDay]) -> ClosedDay? {
        let key = CivilDay(date: date, calendar: calendar).key
        return days.first { $0.dayKey == key }
    }

    static func close(_ date: Date, at now: Date = .now, calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws {
        let key = CivilDay(date: date, calendar: calendar).key
        guard try context.fetch(FetchDescriptor<ClosedDay>(predicate: #Predicate { $0.dayKey == key })).isEmpty else { return }
        context.insert(ClosedDay(dayKey: key, closedAt: now))
        try context.save()
    }

    static func reopen(_ date: Date, calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws {
        let key = CivilDay(date: date, calendar: calendar).key
        try context.fetch(FetchDescriptor<ClosedDay>(predicate: #Predicate { $0.dayKey == key })).forEach(context.delete)
        try context.save()
    }

    /// Days of the imported LifePlanner week, up to today, that were never closed.
    static func openDays(from: String, to: String, today: Date, calendar: Calendar = .autoupdatingCurrent, closed: Set<String>) -> [String] {
        let todayKey = CivilDay(date: today, calendar: calendar).key
        var keys: [String] = []
        var day = HabitExchange.date(from, calendar: calendar)
        while let current = day {
            let key = CivilDay(date: current, calendar: calendar).key
            guard key <= to && key <= todayKey else { break }
            if !closed.contains(key) { keys.append(key) }
            day = calendar.date(byAdding: .day, value: 1, to: current)
        }
        return keys
    }

    /// Yesterday, when it belongs to the imported week and was left open.
    static func openYesterday(now: Date = .now, calendar: Calendar = .autoupdatingCurrent, defaults: UserDefaults = .standard, closed: Set<String>) -> Date? {
        guard let from = defaults.string(forKey: HabitExchange.rangeFromKey), let to = defaults.string(forKey: HabitExchange.rangeToKey),
              let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return nil }
        let key = CivilDay(date: yesterday, calendar: calendar).key
        return key >= from && key <= to && !closed.contains(key) ? yesterday : nil
    }
}
