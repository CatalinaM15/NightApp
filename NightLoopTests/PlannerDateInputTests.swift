import Foundation
import Testing
@testable import NightLoop

struct PlannerDateInputTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        calendar.firstWeekday = 2
        return calendar
    }

    @Test func dateAndTimeRoundTripWithoutSwitchingMonthAndDay() throws {
        let date = try ScheduledTaskTimeInput.parse(date: "2026-12-04", time: "20:30", calendar: calendar)
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        #expect(parts.year == 2026)
        #expect(parts.month == 12)
        #expect(parts.day == 4)
        #expect(parts.hour == 20)
        #expect(parts.minute == 30)
        #expect(ScheduledTaskTimeInput.dateText(date, calendar: calendar) == "2026-12-04")
        #expect(ScheduledTaskTimeInput.timeText(date, calendar: calendar) == "20:30")
    }

    @Test(arguments: [("2026-02-30", "20:30"), ("2026-12-04", "24:10"), ("04/12/2026", "20:30"), ("2026-12-04", "abc")])
    func invalidFieldsAreRejected(input: (String, String)) {
        #expect(throws: ScheduledTaskError.invalidDate) {
            try ScheduledTaskTimeInput.parse(date: input.0, time: input.1, calendar: calendar)
        }
    }

    @Test func missingDaylightSavingTimeIsRejected() throws {
        var calendar = calendar
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        #expect(throws: ScheduledTaskError.invalidDate) {
            try ScheduledTaskTimeInput.parse(date: "2026-03-08", time: "02:30", calendar: calendar)
        }
    }

    @Test func weekStripContainsSelectedDayAndCrossesYearBoundary() throws {
        let selected = try ScheduledTaskTimeInput.parse(date: "2027-01-01", time: "12:00", calendar: calendar)
        let days = DayTimelineLayout.weekDays(containing: selected, calendar: calendar)
        #expect(days.count == 7)
        #expect(days.contains { calendar.isDate($0, inSameDayAs: selected) })
        #expect(days.first.map { ScheduledTaskTimeInput.dateText($0, calendar: calendar) } == "2026-12-28")
        #expect(days.last.map { ScheduledTaskTimeInput.dateText($0, calendar: calendar) } == "2027-01-03")
    }

    @Test func digitalTimeSelectionAndSteppingPreserveTheCivilDate() throws {
        let date = try ScheduledTaskTimeInput.parse(date: "2026-12-04", time: "23:59", calendar: calendar)
        let stepped = try ScheduledTaskTimeInput.stepping(1, on: date, calendar: calendar)
        #expect(ScheduledTaskTimeInput.timeText(stepped, calendar: calendar) == "00:00")
        #expect(ScheduledTaskTimeInput.dateText(stepped, calendar: calendar) == "2026-12-04")
        let back = try ScheduledTaskTimeInput.stepping(-1, on: stepped, calendar: calendar)
        #expect(back == date)
        let exact = try ScheduledTaskTimeInput.setting(hour: 8, minute: 17, on: date, calendar: calendar)
        #expect(ScheduledTaskTimeInput.timeText(exact, calendar: calendar) == "08:17")
        #expect(ScheduledTaskTimeInput.dateText(exact, calendar: calendar) == "2026-12-04")
        #expect(throws: ScheduledTaskError.invalidDate) { try ScheduledTaskTimeInput.setting(hour: 24, minute: 0, on: date, calendar: calendar) }
    }

    @Test func digitalTimeDoesNotSilentlyNormalizeMissingTimesOrChangeRepeatedTimes() throws {
        var calendar = calendar
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let spring = try ScheduledTaskTimeInput.parse(date: "2026-03-08", time: "01:30", calendar: calendar)
        #expect(throws: ScheduledTaskError.invalidDate) { try ScheduledTaskTimeInput.setting(hour: 2, minute: 30, on: spring, calendar: calendar) }
        let second = try #require(ISO8601DateFormatter().date(from: "2026-11-01T06:30:00Z"))
        #expect(try ScheduledTaskTimeInput.setting(hour: 1, minute: 30, on: second, calendar: calendar) == second)
    }
}
