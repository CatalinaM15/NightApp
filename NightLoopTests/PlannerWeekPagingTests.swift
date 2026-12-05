import Foundation
import Testing
@testable import NightLoop

struct PlannerWeekPagingTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        calendar.firstWeekday = 1
        return calendar
    }

    @Test func swipingBeyondDecemberFifthExtendsThePagerAndKeepsTheWeekday() throws {
        var selected = try ScheduledTaskTimeInput.parse(date: "2026-12-04", time: "12:00", calendar: calendar)
        var paging = PlannerWeekPaging(date: selected, calendar: calendar)
        for _ in 0..<12 {
            paging.visibleWeek = try #require(calendar.date(byAdding: .day, value: 7, to: try #require(paging.visibleWeek)))
            let moved = paging.selectedDate(relativeTo: selected, calendar: calendar)
            selected = try #require(moved)
            #expect(calendar.component(.weekday, from: selected) == 6)
            #expect(paging.visibleWeek != paging.weeks.last)
        }
        #expect(paging.weeks.count == 15)
        #expect(ScheduledTaskTimeInput.dateText(selected, calendar: calendar) == "2027-02-26")
    }

    @Test func backwardsPagingAndTodayRevealTheCorrectWeek() throws {
        let today = try ScheduledTaskTimeInput.parse(date: "2026-12-04", time: "12:00", calendar: calendar)
        var selected = today
        var paging = PlannerWeekPaging(date: selected, calendar: calendar)
        for _ in 0..<5 {
            paging.visibleWeek = try #require(calendar.date(byAdding: .day, value: -7, to: try #require(paging.visibleWeek)))
            let moved = paging.selectedDate(relativeTo: selected, calendar: calendar)
            selected = try #require(moved)
        }
        #expect(ScheduledTaskTimeInput.dateText(selected, calendar: calendar) == "2026-10-30")
        paging.reveal(today, calendar: calendar)
        #expect(paging.visibleWeek == calendar.dateInterval(of: .weekOfYear, for: today)?.start)
        let restored = paging.selectedDate(relativeTo: today, calendar: calendar)
        #expect(restored.map { calendar.isDate($0, inSameDayAs: today) } == true)
    }

    @Test func arrowNavigationAndDistantSelectionsRecenterThePager() throws {
        let selected = try ScheduledTaskTimeInput.parse(date: "2026-12-04", time: "12:00", calendar: calendar)
        var paging = PlannerWeekPaging(date: selected, calendar: calendar)
        let next = try #require(calendar.date(byAdding: .day, value: 7, to: selected))
        paging.reveal(next, calendar: calendar)
        #expect(paging.visibleWeek == calendar.dateInterval(of: .weekOfYear, for: next)?.start)
        let distant = try ScheduledTaskTimeInput.parse(date: "2030-01-01", time: "12:00", calendar: calendar)
        paging.reveal(distant, calendar: calendar)
        #expect(paging.weeks.count == 3)
        #expect(paging.visibleWeek == paging.weeks[1])
    }

    @Test func swipingAcrossDaylightSavingKeepsTheSelectedCivilDay() throws {
        var calendar = calendar
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let selected = try ScheduledTaskTimeInput.parse(date: "2026-03-06", time: "12:00", calendar: calendar)
        var paging = PlannerWeekPaging(date: selected, calendar: calendar)
        paging.visibleWeek = paging.weeks.last
        let moved = paging.selectedDate(relativeTo: selected, calendar: calendar)
        let next = try #require(moved)
        #expect(ScheduledTaskTimeInput.dateText(next, calendar: calendar) == "2026-03-13")
    }
}
