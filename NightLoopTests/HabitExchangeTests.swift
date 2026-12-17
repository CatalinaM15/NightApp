import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("LifePlanner habit exchange")
struct HabitExchangeTests {
    // Same text as LifePlanner's HomeBaseHabitExchangeTests fixture, so both sides read one format.
    static let planFixture = """
    {"format":"lifeplanner.habitPlan","version":1,"from":"2026-12-14","to":"2026-12-20","habits":[\
    {"id":"habit-skin","title":"Skincare de mañana","kind":"maintain","weekdays":[1,2,3,4,5,6,7],"trialDays":null},\
    {"id":"habit-walk","title":"Caminar","kind":"maintain","weekdays":[1,3,5],"trialDays":null},\
    {"id":"habit-night","title":"Skincare de noche","kind":"trial","weekdays":[1,2,3,4,5,6,7],"trialDays":21}]}
    """

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .autoupdatingCurrent
        return calendar
    }
    private func date(_ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 21))!
    }
    private func setUp() throws -> (ModelContainer, ModelContext, Routine, UserDefaults) {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try TodayCardsStore.bootstrap(in: context)
        let daily = try #require(try context.fetch(FetchDescriptor<Routine>()).first { $0.cardSlot == 4 })
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        return (container, context, daily, defaults) // the context only holds the container weakly
    }

    @Test func firstImportAdoptsExistingStepAndKeepsItsHistory() throws {
        let (container, context, daily, defaults) = try setUp(); _ = container
        let existing = NightRoutineStep(title: "skincare de manana ", order: 50, routine: daily)
        context.insert(existing)
        context.insert(NightRoutineStepCompletion(date: date(10), step: existing))
        context.insert(DailyCareStepGroup(stepID: existing.id, period: .night))
        try context.save()

        let plan = try HabitExchange.decodePlan(Data(Self.planFixture.utf8))
        let summary = try HabitExchange.importPlan(plan, dailyPeriods: ["habit-skin": .morning, "habit-walk": .afternoon],
                                                   on: date(14), defaults: defaults, in: context)

        #expect(summary == HabitPlanImportSummary(linked: 1, created: 2, moved: 0))
        let links = try context.fetch(FetchDescriptor<HabitPlanLink>())
        #expect(links.first { $0.habitID == "habit-skin" }?.stepID == existing.id)
        #expect(existing.completions.count == 1)
        let trial = try #require(try context.fetch(FetchDescriptor<Routine>()).first { $0.title == HabitExchange.trialRoutineTitle })
        #expect((5...7).contains(trial.cardSlot ?? 0))
        #expect(trial.steps.map(\.title) == ["Skincare de noche"])
        let night = try #require(links.first { $0.habitID == "habit-night" })
        #expect(night.trialDays == 21)
        let walk = try #require(links.first { $0.habitID == "habit-walk" })
        let groups = try context.fetch(FetchDescriptor<DailyCareStepGroup>())
        #expect(groups.first { $0.stepID == existing.id }?.period == DailyCarePeriod.morning.rawValue)
        #expect(groups.first { $0.stepID == walk.stepID }?.period == DailyCarePeriod.afternoon.rawValue)
        #expect(!groups.contains { $0.stepID == night.stepID })
        let schedules = try context.fetch(FetchDescriptor<DailyStepSchedule>())
        #expect(schedules.first { $0.stepID == walk.stepID }?.weekdaysMask
            == RoutineWeekday.monday.bit | RoutineWeekday.wednesday.bit | RoutineWeekday.friday.bit)
    }

    @Test func reimportIsIdempotentAndIncorporatingMovesTheStepWithHistory() throws {
        let (container, context, daily, defaults) = try setUp(); _ = container
        var plan = try HabitExchange.decodePlan(Data(Self.planFixture.utf8))
        try HabitExchange.importPlan(plan, on: date(14), defaults: defaults, in: context)
        let stepCount = try context.fetchCount(FetchDescriptor<NightRoutineStep>())
        #expect(try HabitExchange.importPlan(plan, on: date(14), defaults: defaults, in: context) == HabitPlanImportSummary())
        #expect(try context.fetchCount(FetchDescriptor<NightRoutineStep>()) == stepCount)

        let link = try #require(try context.fetch(FetchDescriptor<HabitPlanLink>()).first { $0.habitID == "habit-night" })
        let step = try #require(try context.fetch(FetchDescriptor<NightRoutineStep>()).first { $0.id == link.stepID })
        context.insert(NightRoutineStepCompletion(date: date(15), step: step))
        try context.save()
        plan.habits[2].kind = .maintain
        let summary = try HabitExchange.importPlan(plan, dailyPeriods: ["habit-night": .morning],
                                                   on: date(21), defaults: defaults, in: context)

        #expect(summary.moved == 1)
        #expect(step.routine?.id == daily.id)
        #expect(step.completions.count == 1)
        #expect(link.trialDays == nil)
        let groups = try context.fetch(FetchDescriptor<DailyCareStepGroup>())
        #expect(groups.first { $0.stepID == step.id }?.period == DailyCarePeriod.morning.rawValue)
        #expect(try context.fetchCount(FetchDescriptor<NightRoutineStep>()) == stepCount)
    }

    @Test func exportListsCheckedDaysInsideThePlanRangeOnly() throws {
        let (container, context, _, defaults) = try setUp(); _ = container
        #expect(throws: HabitExchangeError.noPlanImported) { try HabitExchange.exportLog(defaults: defaults, in: context) }
        let plan = try HabitExchange.decodePlan(Data(Self.planFixture.utf8))
        try HabitExchange.importPlan(plan, on: date(14), defaults: defaults, in: context)
        let links = try context.fetch(FetchDescriptor<HabitPlanLink>())
        let steps = try context.fetch(FetchDescriptor<NightRoutineStep>())
        let walk = try #require(steps.first { $0.id == links.first { $0.habitID == "habit-walk" }?.stepID })
        for day in [13, 14, 16, 21] { context.insert(NightRoutineStepCompletion(date: date(day), step: walk)) }
        try context.save()

        let log = try HabitExchange.exportLog(calendar: calendar, defaults: defaults, in: context)

        #expect(log.from == "2026-12-14" && log.to == "2026-12-20")
        #expect(log.habits == ["habit-night", "habit-skin", "habit-walk"])
        #expect(log.days == [.init(habitId: "habit-walk", date: "2026-12-14"), .init(habitId: "habit-walk", date: "2026-12-16")])
    }

    @Test func trialStatsCountOnlyFromTheTrialStart() throws {
        let (container, context, _, defaults) = try setUp(); _ = container
        let fromTuesday = Self.planFixture.replacingOccurrences(of: "\"from\":\"2026-12-14\"", with: "\"from\":\"2026-12-15\"")
        try HabitExchange.importPlan(try HabitExchange.decodePlan(Data(fromTuesday.utf8)), on: date(13), defaults: defaults, in: context)
        var monday = calendar
        monday.firstWeekday = 2
        let stats = WeeklyStatsCalculator.calculate(on: date(16), options: [], history: [],
            routines: try context.fetch(FetchDescriptor<Routine>()), planLinks: try context.fetch(FetchDescriptor<HabitPlanLink>()), calendar: monday)
        let trial = try #require(stats.experimentHabits.first { $0.name == "Skincare de noche" })
        #expect(trial.scheduledDays == 2 && trial.trialDay == 2 && trial.trialDays == 21)
        #expect(trial.days.map(\.state) == [.off, .missed, .missed, .upcoming, .upcoming, .upcoming, .upcoming])
    }

    @Test func exerciseHabitStaysOnItsDailyCardEvenOnTrial() throws {
        let (container, context, daily, defaults) = try setUp(); _ = container
        let exercise = try RoutineStore.ensureDailyExercise(daily, on: date(14), in: context)
        context.insert(HabitPlanLink(stepID: UUID(), habitID: "habit-exercise", trialStartDate: date(14), trialDays: 30)) // left over from the old import
        context.insert(SlotSelectionHistory(category: .exercise, optionName: "Run", date: date(15), completedAt: date(15), calendar: calendar))
        context.insert(SlotSelectionHistory(category: .exercise, optionName: "Gym", date: date(16), calendar: calendar)) // planned, not done
        try context.save()
        let withExercise = Self.planFixture.replacingOccurrences(of: "\"habits\":[",
            with: #""habits":[{"id":"habit-exercise","title":"Exercise","kind":"trial","weekdays":[1,3,5],"trialDays":null},"#)

        try HabitExchange.importPlan(try HabitExchange.decodePlan(Data(withExercise.utf8)), on: date(14), defaults: defaults, in: context)

        let link = try #require(try context.fetch(FetchDescriptor<HabitPlanLink>()).first { $0.habitID == "habit-exercise" })
        #expect(link.stepID == exercise.id && link.trialDays == nil)
        #expect(exercise.routine === daily)
        let trial = try #require(try context.fetch(FetchDescriptor<Routine>()).first { $0.title == HabitExchange.trialRoutineTitle })
        #expect(trial.steps.map(\.title) == ["Skincare de noche"])
        let schedule = try #require(try context.fetch(FetchDescriptor<DailyStepSchedule>()).first { $0.stepID == exercise.id })
        #expect(schedule.weekdaysMask == RoutineSchedule.allDaysMask)
        let log = try HabitExchange.exportLog(calendar: calendar, defaults: defaults, in: context)
        #expect(log.days.filter { $0.habitId == "habit-exercise" } == [.init(habitId: "habit-exercise", date: "2026-12-15")])
    }

    @Test func rejectsFilesThatAreNotAHabitPlan() {
        #expect(throws: HabitExchangeError.unsupportedFile) { try HabitExchange.decodePlan(Data(#"{"format":"other"}"#.utf8)) }
        let backwards = Self.planFixture.replacingOccurrences(of: "\"from\":\"2026-12-14\"", with: "\"from\":\"2026-12-30\"")
        #expect(throws: HabitExchangeError.invalidRange) { try HabitExchange.decodePlan(Data(backwards.utf8)) }
    }
}
