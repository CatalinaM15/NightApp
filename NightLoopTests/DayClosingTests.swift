import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Closing a day")
struct DayClosingTests {
    private var calendar: Calendar { Calendar.autoupdatingCurrent }
    private func date(_ day: Int, hour: Int = 21) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test func closeIsIdempotentAndReopenForgetsIt() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true), context = container.mainContext
        try DayClosingStore.close(date(17), at: date(17, hour: 22), in: context)
        try DayClosingStore.close(date(17, hour: 23), in: context)
        let days = try context.fetch(FetchDescriptor<ClosedDay>())
        #expect(days.map(\.dayKey) == ["2026-12-17"] && days[0].closedAt == date(17, hour: 22))
        try DayClosingStore.reopen(date(17), in: context)
        #expect(try context.fetch(FetchDescriptor<ClosedDay>()).isEmpty)
    }

    @Test func openDaysStopAtTodayAndSkipClosedOnes() {
        let open = DayClosingStore.openDays(from: "2026-12-14", to: "2026-12-20", today: date(17), closed: ["2026-12-15"])
        #expect(open == ["2026-12-14", "2026-12-16", "2026-12-17"])
    }

    @Test func yesterdayIsFlaggedOnlyInsideTheImportedWeekWhenOpen() throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        #expect(DayClosingStore.openYesterday(now: date(18), defaults: defaults, closed: []) == nil) // no plan imported
        defaults.set("2026-12-14", forKey: HabitExchange.rangeFromKey); defaults.set("2026-12-20", forKey: HabitExchange.rangeToKey)
        #expect(DayClosingStore.openYesterday(now: date(18), defaults: defaults, closed: []).map { CivilDay(date: $0).key } == "2026-12-17")
        #expect(DayClosingStore.openYesterday(now: date(18), defaults: defaults, closed: ["2026-12-17"]) == nil)
        #expect(DayClosingStore.openYesterday(now: date(14), defaults: defaults, closed: []) == nil) // Sunday 13 is outside
    }

    @Test func exportCarriesClosedDaysOfTheWeekOnly() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true), context = container.mainContext
        try TodayCardsStore.bootstrap(in: context)
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        try HabitExchange.importPlan(try HabitExchange.decodePlan(Data(HabitExchangeTests.planFixture.utf8)), on: date(14), defaults: defaults, in: context)
        for day in [13, 15, 16] { try DayClosingStore.close(date(day), in: context) }
        let log = try HabitExchange.exportLog(defaults: defaults, in: context)
        #expect(log.closedDays == ["2026-12-15", "2026-12-16"])
    }

    @Test func remindersSkipClosedAndPastEvenings() {
        let time = NightlyReminderTime(hour: 20, minute: 0)
        let evenings = time.upcoming(from: date(17, hour: 21), closed: ["2026-12-18"], days: 4)
        #expect(evenings.map(\.key) == ["2026-12-19", "2026-12-20"]) // 17 has passed, 18 is closed
        #expect(evenings.allSatisfy { calendar.component(.hour, from: $0.fireDate) == 20 })
    }
}
