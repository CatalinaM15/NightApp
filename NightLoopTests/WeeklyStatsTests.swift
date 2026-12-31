import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Weekly stats")
struct WeeklyStatsTests {
    @Test func bodyCareAgeUsesCompletionUntilTodaysScheduledActivityIsDone() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try bootstrapTwoStepDaily(in: context)
        let calendar = testCalendar
        let today = date(2026, 9, 9, calendar: calendar)
        let monday = date(2026, 9, 7, calendar: calendar)
        let options = try context.fetch(FetchDescriptor<CardOption>())
        let previous = SlotSelectionHistory(category: .bodyCare, optionName: "Hair Wash", date: monday, completedAt: monday, calendar: calendar)
        let scheduled = SlotSelectionHistory(category: .bodyCare, optionName: "Hair Wash", date: today, calendar: calendar)
        context.insert(previous)
        context.insert(scheduled)
        try context.save()
        func age() -> Int? {
            WeeklyStatsCalculator.calculate(on: today, options: options, history: [previous, scheduled], routines: [], calendar: calendar)
                .bodyCare.first { $0.optionName == "Hair Wash" }?.daysSinceLastCompleted
        }
        #expect(age() == 2)
        try TodayCardsStore.complete(scheduled, at: today, in: context)
        #expect(age() == 0)
        try TodayCardsStore.undoCompletion(scheduled, in: context)
        #expect(age() == 2)
        try TodayCardsStore.undoCompletion(previous, in: context)
        #expect(age() == nil)
        // The completion timestamp matters even when the activity was planned earlier.
        try TodayCardsStore.complete(previous, at: today, in: context)
        #expect(age() == 0)
    }

    @Test func categoryStatsUseTheCalendarsSundayThroughSaturdayWeek() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try bootstrapTwoStepDaily(in: context)
        let calendar = testCalendar
        let today = date(2026, 9, 9, calendar: calendar)
        let sunday = date(2026, 9, 6, calendar: calendar)
        let monday = date(2026, 9, 7, calendar: calendar)
        let tuesday = date(2026, 9, 8, calendar: calendar)

        let body = SlotSelectionHistory(category: .bodyCare, optionName: "Hair Wash", date: monday, completedAt: monday, calendar: calendar)
        let exerciseOne = SlotSelectionHistory(category: .exercise, optionName: "Run", date: sunday, completedAt: sunday, calendar: calendar)
        let exerciseTwo = SlotSelectionHistory(category: .exercise, optionName: "Gym", date: tuesday, completedAt: tuesday, calendar: calendar)
        let clay = SlotSelectionHistory(category: .hobby, optionName: "Clay", date: monday, completedAt: monday, calendar: calendar)
        let code = SlotSelectionHistory(category: .hobby, optionName: "Code", date: tuesday, completedAt: tuesday, calendar: calendar)
        [body, exerciseOne, exerciseTwo, clay, code].forEach(context.insert)

        let routines = try context.fetch(FetchDescriptor<Routine>())
        let daily = try #require(TodayCardsStore.routine(forSlot: 4, in: routines))
        daily.activePeriodStartedDayKey = CivilDay(date: sunday, calendar: calendar).key
        for day in [sunday, monday] {
            for step in daily.steps { context.insert(NightRoutineStepCompletion(date: day, step: step, calendar: calendar)) }
        }
        addParentCompletion(to: daily, date: sunday, calendar: calendar, context: context)
        addParentCompletion(to: daily, date: monday, calendar: calendar, context: context)
        try TodayCardsStore.createExperiment(number: 1, title: "Meditate", iconName: "sparkles", steps: [RoutineStepDraft(title: "Sit")], on: sunday, in: context)
        let updatedRoutines = try context.fetch(FetchDescriptor<Routine>())
        let experiment = try #require(TodayCardsStore.routine(forSlot: 5, in: updatedRoutines))
        for offset in 0...3 {
            addParentCompletion(to: experiment, date: calendar.date(byAdding: .day, value: offset, to: sunday)!, calendar: calendar, context: context)
        }
        try context.save()

        let stats = WeeklyStatsCalculator.calculate(
            on: today,
            options: try context.fetch(FetchDescriptor<CardOption>()),
            history: try context.fetch(FetchDescriptor<SlotSelectionHistory>()),
            routines: try context.fetch(FetchDescriptor<Routine>()),
            calendar: calendar
        )

        #expect(calendar.isDate(stats.weekStart, inSameDayAs: sunday))
        #expect(calendar.isDate(stats.weekEnd, inSameDayAs: date(2026, 9, 12, calendar: calendar)))
        #expect(stats.bodyCare.first { $0.optionName == "Hair Wash" }?.daysSinceLastCompleted == 2)
        #expect(stats.exerciseCompletedDays == 2)
        #expect(stats.hobbiesDone == ["Clay", "Code"])
        #expect(stats.dailyHabitsCompleted == 4)
        #expect(stats.dailyHabitsScheduled == 8)
        #expect(stats.dailyCompletionRate == 0.5)
        #expect(stats.dailyDays.count == 7)
        #expect(stats.dailyDays.reduce(0) { $0 + $1.completed } == stats.dailyHabitsCompleted)
        #expect(stats.dailyDays.reduce(0) { $0 + $1.scheduled } == stats.dailyHabitsScheduled)
        #expect(stats.dailyDays.filter(\.isFuture).count == 3)
        #expect(stats.dailyDays.filter(\.isFuture).allSatisfy { $0.completed == 0 && $0.scheduled == 0 })
        #expect(stats.experiments.first?.completedDays == 4)
        #expect(stats.experiments.first?.streakDays == 4)
    }

    @Test func mondayFirstWeekExcludesPreviousSunday() throws {
        var calendar = testCalendar
        calendar.firstWeekday = 2
        let sunday = date(2026, 9, 6, calendar: calendar)
        let monday = date(2026, 9, 7, calendar: calendar)
        let history = [
            SlotSelectionHistory(category: .exercise, optionName: "Run", date: sunday, completedAt: sunday, calendar: calendar),
            SlotSelectionHistory(category: .exercise, optionName: "Gym", date: monday, completedAt: monday, calendar: calendar)
        ]
        let stats = WeeklyStatsCalculator.calculate(on: monday, options: [], history: history, routines: [], calendar: calendar)
        #expect(calendar.isDate(stats.weekStart, inSameDayAs: monday))
        #expect(stats.exerciseCompletedDays == 1)
    }

    @Test func incompleteCurrentDayDoesNotBreakExperimentStreak() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try bootstrapTwoStepDaily(in: context)
        let calendar = testCalendar
        let today = date(2026, 9, 10, calendar: calendar)
        try TodayCardsStore.createExperiment(number: 1, title: "Practice", iconName: "sparkles", steps: [RoutineStepDraft(title: "Do")], on: today, in: context)
        let routines = try context.fetch(FetchDescriptor<Routine>())
        let experiment = try #require(TodayCardsStore.routine(forSlot: 5, in: routines))
        for offset in 1...3 {
            addParentCompletion(to: experiment, date: calendar.date(byAdding: .day, value: -offset, to: today)!, calendar: calendar, context: context)
        }
        try context.save()

        let stats = WeeklyStatsCalculator.calculate(on: today, options: [], history: [], routines: routines, calendar: calendar)
        #expect(stats.experiments.first?.streakDays == 3)
    }

    @Test func tenOfElevenHabitsCountsEvenWithoutACompletedDay() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let calendar = testCalendar
        let monday = date(2026, 9, 7, calendar: calendar)
        let tuesday = date(2026, 9, 8, calendar: calendar)
        let routine = try RoutineStore.create(title: "Daily", iconName: "heart", isGrouped: true,
                                              steps: (1...11).map { RoutineStepDraft(title: "Habit \($0)") },
                                              on: monday, calendar: calendar, in: context)
        routine.cardSlot = 4
        let steps = routine.steps.sorted { $0.order < $1.order }
        for step in steps.prefix(10) {
            _ = try RoutineGroupCompletionStore.complete(step, in: routine, at: monday, calendar: calendar, in: context)
        }
        context.insert(NightRoutineStepCompletion(date: tuesday, step: steps[10], calendar: calendar))
        try context.save()
        #expect(routine.completions.isEmpty)
        let stats = WeeklyStatsCalculator.calculate(on: monday, options: [], history: [], routines: [routine], calendar: calendar)
        #expect(stats.dailyHabitsCompleted == 10)
        #expect(stats.dailyHabitsScheduled == 11)
        #expect(abs(stats.dailyCompletionRate - 10.0 / 11.0) < 0.000001)
        #expect(Int((stats.dailyCompletionRate * 100).rounded()) == 91)
        let mondayBar = try #require(stats.dailyDays.first { calendar.isDate($0.date, inSameDayAs: monday) })
        #expect(mondayBar.completed == 10)
        #expect(mondayBar.scheduled == 11)
        #expect(abs(mondayBar.completionRate - 10.0 / 11.0) < 0.0001)
        #expect(stats.dailyDays.filter(\.isFuture).allSatisfy { $0.completionRate == 0 })
    }

    @Test func habitPercentageRespectsWeekdaysCreationDateAndDuplicateRecords() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let calendar = testCalendar
        let monday = date(2026, 9, 7, calendar: calendar)
        let tuesday = date(2026, 9, 8, calendar: calendar)
        let wednesday = date(2026, 9, 9, calendar: calendar)
        let routine = try RoutineStore.create(title: "Daily", iconName: "heart", isGrouped: true,
                                              steps: [RoutineStepDraft(title: "Daily habit"), RoutineStepDraft(title: "Monday habit"),
                                                      RoutineStepDraft(title: "Tuesday habit"), RoutineStepDraft(title: "Exercise")],
                                              on: monday, calendar: calendar, in: context)
        routine.cardSlot = 4
        let steps = routine.steps.sorted { $0.order < $1.order }
        context.insert(DailyStepSchedule(stepID: steps[1].id, draft: DailyStepScheduleDraft(weekdaysMask: RoutineWeekday.monday.bit)))
        context.insert(DailyStepSchedule(stepID: steps[2].id, draft: DailyStepScheduleDraft(weekdaysMask: RoutineWeekday.tuesday.bit)))
        for day in [monday, monday, tuesday, wednesday] {
            context.insert(NightRoutineStepCompletion(date: day, step: steps[0], calendar: calendar))
        }
        context.insert(NightRoutineStepCompletion(date: monday, step: steps[1], calendar: calendar))
        context.insert(NightRoutineStepCompletion(date: monday, step: steps[2], calendar: calendar))
        context.insert(NightRoutineStepCompletion(date: monday, step: steps[3], calendar: calendar))
        try context.save()
        let stats = WeeklyStatsCalculator.calculate(on: wednesday, options: [], history: [], routines: [routine],
                                                   schedules: try context.fetch(FetchDescriptor<DailyStepSchedule>()), calendar: calendar)
        #expect(stats.dailyHabitsCompleted == 4)
        #expect(stats.dailyHabitsScheduled == 5)
        #expect(stats.dailyCompletionRate == 0.8)
    }

    @Test func missingHabitsHaveZeroProgressWithoutDividingByZero() {
        let stats = WeeklyStatsCalculator.calculate(on: .now, options: [], history: [], routines: [])
        #expect(stats.dailyHabitsCompleted == 0)
        #expect(stats.dailyHabitsScheduled == 0)
        #expect(stats.dailyCompletionRate == 0)
    }

    private func addParentCompletion(to routine: Routine, date: Date, calendar: Calendar, context: ModelContext) {
        context.insert(RoutineCompletion(
            dayKey: CivilDay(date: date, calendar: calendar).key,
            completedAt: date,
            timeZoneIdentifier: calendar.timeZone.identifier,
            routine: routine
        ))
    }

    private var testCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }
}

/// A Daily with two steps, for tests that need more than the one a new install gets.
@MainActor
func bootstrapTwoStepDaily(in context: ModelContext) throws {
    try TodayCardsStore.bootstrap(in: context)
    let routines = try context.fetch(FetchDescriptor<Routine>())
    guard let daily = TodayCardsStore.routine(forSlot: 4, in: routines), daily.steps.count == 1 else { return }
    daily.steps[0].order = 1
    context.insert(NightRoutineStep(title: "Second step", order: 0, routine: daily))
    try context.save()
}
