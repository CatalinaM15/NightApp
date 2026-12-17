import Foundation

struct BodyCareStat: Identifiable, Equatable {
    let optionName: String
    let daysSinceLastCompleted: Int?
    var id: String { optionName }
}

struct ExperimentWeeklyStat: Identifiable, Equatable {
    let id: UUID
    let name: String
    let completedDays: Int
    let streakDays: Int
}

struct HabitWeekStat: Identifiable, Equatable {
    let id: UUID
    let name: String
    let completedDays: Int
    let scheduledDays: Int
    var trialDay: Int? = nil
    var trialDays: Int? = nil
    var days: [HabitDay] = []
}

/// One day of a habit's week: done, missed, not scheduled ("off") or still ahead.
struct HabitDay: Identifiable, Equatable {
    enum State { case done, missed, off, upcoming }
    let date: Date
    let state: State
    var id: Date { date }
}

struct DailyHabitStat: Identifiable, Equatable {
    let date: Date
    let completed: Int
    let scheduled: Int
    let isFuture: Bool
    var id: Date { date }
    var completionRate: Double { scheduled == 0 ? 0 : Double(completed) / Double(scheduled) }
}

struct WeeklyStatsSnapshot: Equatable {
    let weekStart: Date
    let weekEnd: Date
    let bodyCare: [BodyCareStat]
    let exerciseCompletedDays: Int
    let hobbiesDone: [String]
    let dailyDays: [DailyHabitStat]
    let dailyHabitsCompleted: Int
    let dailyHabitsScheduled: Int
    var dailyCompletionRate: Double {
        dailyHabitsScheduled == 0 ? 0 : Double(dailyHabitsCompleted) / Double(dailyHabitsScheduled)
    }
    let experiments: [ExperimentWeeklyStat]
    var dailyHabits: [HabitWeekStat] = []
    var experimentHabits: [HabitWeekStat] = []
}

@MainActor
enum WeeklyStatsCalculator {
    static func calculate(
        on date: Date,
        options: [CardOption],
        history: [SlotSelectionHistory],
        routines: [Routine],
        schedules: [DailyStepSchedule] = [],
        activityLinks: [DailyStepActivityLink] = [],
        planLinks: [HabitPlanLink] = [],
        calendar inputCalendar: Calendar = .autoupdatingCurrent
    ) -> WeeklyStatsSnapshot {
        let calendar = inputCalendar
        let today = calendar.startOfDay(for: date)
        let range = calendar.weekRange(containing: today)
        let weekStart = range?.lowerBound ?? today
        let weekEndExclusive = range?.upperBound ?? today
        let weekEnd = calendar.date(byAdding: .day, value: -1, to: weekEndExclusive) ?? weekStart

        let bodyOptions = TodayCardsStore.options(for: .bodyCare, in: options)
        let bodyStats = bodyOptions.map { option in
            let latest = history
                .filter {
                    $0.category == RotatingCardCategory.bodyCare.rawValue &&
                    $0.optionName == option.name
                }
                .compactMap(\.completedAt)
                .map { calendar.startOfDay(for: $0) }
                .filter { $0 <= today }
                .max()
            let days = latest.flatMap {
                calendar.dateComponents([.day], from: $0, to: today).day
            }
            return BodyCareStat(optionName: option.name, daysSinceLastCompleted: days)
        }

        let completedThisWeek: (RotatingCardCategory) -> [SlotSelectionHistory] = { category in
            history.filter {
                $0.category == category.rawValue && $0.completedAt != nil &&
                $0.date >= weekStart && $0.date < weekEndExclusive
            }
        }
        let exerciseDays = Set(completedThisWeek(.exercise).map { calendar.startOfDay(for: $0.date) }).count
        let hobbies = Array(Set(completedThisWeek(.hobby).map(\.optionName))).sorted()

        let dailyCare = TodayCardsStore.routine(forSlot: 4, in: routines)
        // shortcut: Past days use the current habit schedule; snapshot daily plans if historical schedule edits must be preserved.
        let habits = dailyCare?.steps.filter { DailyStepActivityLink.category(for: $0, in: activityLinks) == nil } ?? []
        let dailyDays: [DailyHabitStat] = (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: weekStart) else { return nil }
            guard day <= today, let dailyCare,
                  CivilDay(date: day, calendar: calendar).key >= dailyCare.activePeriodStartedDayKey,
                  dailyCare.isScheduled(on: day, calendar: calendar) else {
                return DailyHabitStat(date: day, completed: 0, scheduled: 0, isFuture: day > today)
            }
            let scheduled = habits.filter { DailyStepSchedule.includes($0.id, on: day, in: schedules, calendar: calendar) }
            let completed = scheduled.filter { RoutineGroupCompletionStore.isComplete($0, on: day, calendar: calendar) }.count
            return DailyHabitStat(date: day, completed: completed, scheduled: scheduled.count, isFuture: false)
        }
        let experiments = routines
            .filter { (5...7).contains($0.cardSlot ?? 0) }
            .sorted { ($0.cardSlot ?? 0) < ($1.cardSlot ?? 0) }
            .map { routine in
                ExperimentWeeklyStat(
                    id: routine.id,
                    name: routine.title,
                    completedDays: completedDays(for: routine, from: weekStart, to: weekEndExclusive, calendar: calendar),
                    streakDays: streak(for: routine, on: today, calendar: calendar)
                )
            }

        let week = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        func habitStat(_ step: NightRoutineStep, counts: (Date) -> Bool) -> HabitWeekStat {
            let days = week.map { day in
                HabitDay(date: day, state: day > today ? .upcoming : !counts(day) ? .off
                    : RoutineGroupCompletionStore.isComplete(step, on: day, calendar: calendar) ? .done : .missed)
            }
            return HabitWeekStat(id: step.id, name: step.title, completedDays: days.filter { $0.state == .done }.count,
                                 scheduledDays: days.filter { $0.state == .done || $0.state == .missed }.count, days: days)
        }
        let dailyHabits = habits.sorted { $0.order < $1.order }.map { step in
            habitStat(step) {
                CivilDay(date: $0, calendar: calendar).key >= (dailyCare?.activePeriodStartedDayKey ?? "")
                    && (dailyCare?.isScheduled(on: $0, calendar: calendar) ?? false)
                    && DailyStepSchedule.includes(step.id, on: $0, in: schedules, calendar: calendar)
            }
        }
        let experimentHabits = routines
            .filter { (5...7).contains($0.cardSlot ?? 0) }
            .sorted { ($0.cardSlot ?? 0) < ($1.cardSlot ?? 0) }
            .flatMap { $0.steps.sorted { $0.order < $1.order } }
            .map { step in
                let start = planLinks.first { $0.stepID == step.id }?.trialStartDate.map { calendar.startOfDay(for: $0) }
                var stat = habitStat(step) { $0 >= (start ?? .distantPast) } // a trial only counts from its first day
                if let link = planLinks.first(where: { $0.stepID == step.id }), let start = link.trialStartDate, let total = link.trialDays {
                    stat.trialDay = (calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: today).day ?? 0) + 1
                    stat.trialDays = total
                }
                return stat
            }

        return WeeklyStatsSnapshot(
            weekStart: weekStart,
            weekEnd: weekEnd,
            bodyCare: bodyStats,
            exerciseCompletedDays: exerciseDays,
            hobbiesDone: hobbies,
            dailyDays: dailyDays,
            dailyHabitsCompleted: dailyDays.reduce(0) { $0 + $1.completed },
            dailyHabitsScheduled: dailyDays.reduce(0) { $0 + $1.scheduled },
            experiments: experiments,
            dailyHabits: dailyHabits,
            experimentHabits: experimentHabits
        )
    }

    private static func completedDays(
        for routine: Routine,
        from start: Date,
        to end: Date,
        calendar: Calendar
    ) -> Int {
        Set(routine.completions.compactMap { completion -> Date? in
            let day = calendar.startOfDay(for: completion.completedAt)
            return day >= start && day < end ? day : nil
        }).count
    }

    private static func streak(for routine: Routine, on today: Date, calendar: Calendar) -> Int {
        let completed = Set(routine.completions.map { calendar.startOfDay(for: $0.completedAt) })
        var cursor = completed.contains(today)
            ? today
            : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var result = 0
        while completed.contains(cursor) {
            result += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return result
    }
}
