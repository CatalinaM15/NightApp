import Foundation

enum ScheduledTaskTimeInput {
    static func setting(hour: Int, minute: Int, on date: Date, calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { throw ScheduledTaskError.invalidDate }
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        if clock.hour == hour && clock.minute == minute { return date }
        return try parse(date: dateText(date, calendar: calendar), time: String(format: "%02d:%02d", hour, minute), calendar: calendar)
    }

    static func stepping(_ minutes: Int, on date: Date, calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        let value = ((clock.hour ?? 0) * 60 + (clock.minute ?? 0) + minutes + 1440) % 1440
        return try setting(hour: value / 60, minute: value % 60, on: date, calendar: calendar)
    }

    static func dateText(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        formatter("yyyy-MM-dd", calendar: calendar).string(from: date)
    }

    static func timeText(_ date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        formatter("HH:mm", calendar: calendar).string(from: date)
    }

    static func parse(date: String, time: String, calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        let formatter = formatter("yyyy-MM-dd HH:mm", calendar: calendar)
        let input = "\(date.trimmingCharacters(in: .whitespaces)) \(time.trimmingCharacters(in: .whitespaces))"
        guard let result = formatter.date(from: input), formatter.string(from: result) == input else {
            throw ScheduledTaskError.invalidDate
        }
        return result
    }

    private static func formatter(_ format: String, calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        formatter.isLenient = false
        return formatter
    }
}
