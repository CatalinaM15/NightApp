import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Daily minimum day")
struct DailyBaseTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        return calendar
    }
    private var date: Date { calendar.date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))! }

    private func daily(in context: ModelContext) throws -> Routine {
        try TodayCardsStore.bootstrap(in: context)
        return try #require(try context.fetch(FetchDescriptor<Routine>()).first { $0.cardSlot == 4 })
    }

    private func step(_ slot: DailyBaseSlot, _ routine: Routine, _ context: ModelContext) throws -> NightRoutineStep {
        let link = try #require(try context.fetch(FetchDescriptor<DailyBaseStep>()).first { $0.slot == slot.rawValue })
        return try #require(routine.steps.first { $0.id == link.stepID })
    }

    @Test func theTestHostNeverOpensTheRealDatabase() throws {
        #expect(ModelContainerFactory.isTesting)
        let container = try ModelContainerFactory.makeContainer()
        let onlyInMemory = container.configurations.allSatisfy { $0.isStoredInMemoryOnly }
        #expect(onlyInMemory)
    }

    @Test func fillsEveryPlaceOnceAndAdoptsAnExistingStep() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let routine = try daily(in: context)
        let mine = try #require(routine.steps.first { $0.title == "Skincare" })
        try DailyBaseStore.ensure(routine, on: date, in: context)
        let count = routine.steps.count
        try DailyBaseStore.ensure(routine, on: date, in: context)
        #expect(routine.steps.count == count)
        #expect(try context.fetch(FetchDescriptor<DailyBaseStep>()).count == DailyBaseSlot.allCases.count)
        #expect(try step(.skincareNight, routine, context).id == mine.id) // a step with no period is a night step
        #expect(try step(.skincareMorning, routine, context).id != mine.id)
    }

    @Test func usesHerOwnStepNamesInsteadOfAddingNewOnes() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let routine = try daily(in: context)
        routine.steps.forEach(context.delete)
        try context.save()
        let mine: [(String, DailyCarePeriod)] = [("Medication", .morning), ("Medication", .night), ("Morning skin care", .morning),
            ("Night routine", .night), ("Hydrate", .morning), ("Prep for next day", .night)]
        for (order, item) in mine.enumerated() {
            let step = NightRoutineStep(title: item.0, order: order, routine: routine)
            context.insert(step)
            context.insert(DailyCareStepGroup(stepID: step.id, period: item.1))
        }
        try context.save()
        try DailyBaseStore.ensure(routine, on: date, in: context)
        #expect(try context.fetch(FetchDescriptor<NightRoutineStep>()).filter { $0.routine?.id == routine.id }.count == mine.count)
    }

    @Test func aCompletedReminderChecksExerciseOnce() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try ExerciseReminderSync.apply([date, date], calendar: calendar, in: context)
        let history = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
        #expect(history.count == 1)
        #expect(history.first?.completedAt == date)
    }

    @Test func eighthGlassChecksWaterAndRemovingOneUnchecksIt() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let routine = try daily(in: context)
        try DailyBaseStore.ensure(routine, on: date, in: context)
        let water = try step(.water, routine, context)
        func set(_ count: Int) throws {
            try DailyBaseStore.setWater(count, step: water, in: routine, on: date, calendar: calendar, context: context)
        }
        try set(7)
        #expect(!RoutineGroupCompletionStore.isComplete(water, on: date, calendar: calendar))
        try set(8)
        #expect(RoutineGroupCompletionStore.isComplete(water, on: date, calendar: calendar))
        try set(7)
        #expect(!RoutineGroupCompletionStore.isComplete(water, on: date, calendar: calendar))
        #expect(try context.fetch(FetchDescriptor<WaterDay>()).map(\.glasses) == [7])
    }

    @Test func exportCountsADifferentlyNamedHalfAlone() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let routine = try daily(in: context)
        try DailyBaseStore.ensure(routine, on: date, in: context)
        let morning = try step(.skincareMorning, routine, context)
        morning.title = "Morning skin care"
        try step(.skincareNight, routine, context).title = "Night routine"
        context.insert(HabitPlanLink(stepID: morning.id, habitID: "skin"))
        let defaults = UserDefaults(suiteName: "DailyBaseTestsSkin")!
        defaults.set("2026-11-09", forKey: HabitExchange.rangeFromKey)
        defaults.set("2026-11-15", forKey: HabitExchange.rangeToKey)
        _ = try RoutineGroupCompletionStore.complete(morning, in: routine, at: date, calendar: calendar, in: context)
        #expect(try HabitExchange.exportLog(calendar: calendar, defaults: defaults, in: context).days.map(\.date) == ["2026-11-10"])
    }

    @Test func exportCountsMedicineOnlyWithBothHalves() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let routine = try daily(in: context)
        try DailyBaseStore.ensure(routine, on: date, in: context)
        let morning = try step(.medicineMorning, routine, context)
        let night = try step(.medicineNight, routine, context)
        context.insert(HabitPlanLink(stepID: morning.id, habitID: "meds"))
        let defaults = UserDefaults(suiteName: "DailyBaseTests")!
        defaults.set("2026-11-09", forKey: HabitExchange.rangeFromKey)
        defaults.set("2026-11-15", forKey: HabitExchange.rangeToKey)
        _ = try RoutineGroupCompletionStore.complete(morning, in: routine, at: date, calendar: calendar, in: context)
        #expect(try HabitExchange.exportLog(calendar: calendar, defaults: defaults, in: context).days.isEmpty)
        _ = try RoutineGroupCompletionStore.complete(night, in: routine, at: date, calendar: calendar, in: context)
        #expect(try HabitExchange.exportLog(calendar: calendar, defaults: defaults, in: context).days.map(\.date) == ["2026-11-10"])
    }
}

@MainActor
@Suite("Daily in Reminders")
struct DailyReminderSyncTests {
    private func plan(_ done: Int, of total: Int = 1, open: Int = 0, today: Int = 0) -> DailyReminderSync.Plan {
        DailyReminderSync.plan(done: done, total: total, open: open, completedToday: today)
    }

    @Test func theSideThatChangedWins() {
        #expect(DailyReminderSync.merge(app: 0, phone: 1, last: nil) == 1) // ticked on the phone before the first sync
        #expect(DailyReminderSync.merge(app: 1, phone: 0, last: nil) == 1)
        #expect(DailyReminderSync.merge(app: 0, phone: 1, last: 0) == 1) // phone ticked
        #expect(DailyReminderSync.merge(app: 1, phone: 0, last: 1) == 0) // phone unticked
        #expect(DailyReminderSync.merge(app: 0, phone: 1, last: 1) == 0) // app unticked
        #expect(DailyReminderSync.merge(app: 4, phone: 3, last: 3) == 4)
    }

    @Test func closingTheDayLeavesTomorrowReadyOnce() {
        #expect(DailyReminderSync.prepare(total: 1, open: 0, completedToday: 1, doneToday: 1) == 1)
        #expect(DailyReminderSync.prepare(total: 1, open: 1, completedToday: 1, doneToday: 1) == 0) // already there
        #expect(DailyReminderSync.prepare(total: 8, open: 5, completedToday: 3, doneToday: 3) == 3)
        #expect(DailyReminderSync.prepare(total: 1, open: 0, completedToday: 2, doneToday: 1) == 0) // tomorrow's, ticked tonight
    }

    @Test func theListIsAdjustedWithoutDuplicates() {
        #expect(plan(0) == .init(create: 1))
        #expect(plan(0, open: 1) == .init())
        #expect(plan(1, open: 1) == .init(complete: 1))
        #expect(plan(1, today: 1) == .init())
        #expect(plan(0, today: 1) == .init(reopen: 1))
        // Eight glasses of water, one reminder each.
        #expect(plan(0, of: 8, open: 1) == .init(create: 7))
        #expect(plan(3, of: 8, open: 8) == .init(complete: 3))
        #expect(plan(2, of: 8, open: 5, today: 3) == .init(reopen: 1))
    }
}
