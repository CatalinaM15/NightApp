import Foundation
import SwiftData

/// File LifePlanner writes each weekend: the habits to keep (Daily) and the ones on trial.
struct HabitPlanFile: Codable, Equatable {
    struct Habit: Codable, Equatable {
        enum Kind: String, Codable { case maintain, trial }
        var id: String
        var title: String
        var kind: Kind
        /// ISO weekdays, 1 = Monday ... 7 = Sunday.
        var weekdays: [Int]
        var trialDays: Int?
    }

    static let formatName = "lifeplanner.habitPlan"
    var format: String
    var version: Int
    /// Civil dates, YYYY-MM-DD, both inclusive.
    var from: String
    var to: String
    var habits: [Habit]
}

/// File HomeBase writes back: every day a linked habit was checked, for the given habits and range.
struct HabitLogFile: Codable, Equatable {
    struct Day: Codable, Equatable, Hashable {
        var habitId: String
        var date: String
    }

    static let formatName = "homebase.habitLog"
    var format = formatName
    var version = 1
    var from: String
    var to: String
    /// Every habit this file speaks for; a habit listed here with no day was not checked in the range.
    var habits: [String]
    var days: [Day]
    /// Days she closed in Daily. A day in the range but not listed here is "no data", never "missed".
    var closedDays: [String]?
}

struct HabitPlanImportSummary: Equatable {
    var linked = 0
    var created = 0
    var moved = 0
}

enum HabitExchangeError: LocalizedError, Equatable {
    case unsupportedFile
    case invalidRange
    case missingDaily
    case noExperimentSlot
    case noPlanImported

    var errorDescription: String? {
        switch self {
        case .unsupportedFile: "This file is not a LifePlanner habit plan."
        case .invalidRange: "The habit plan has an invalid date range."
        case .missingDaily: "Set up Daily before importing habits."
        case .noExperimentSlot: "All three Experiment slots are in use. Archive one to make room for Creando."
        case .noPlanImported: "Import a LifePlanner habit plan first."
        }
    }
}

@MainActor
enum HabitExchange {
    static let trialRoutineTitle = "Creando"
    static let defaultTrialDays = 30
    static let rangeFromKey = "habitPlanFrom"
    static let rangeToKey = "habitPlanTo"

    static func decodePlan(_ data: Data) throws -> HabitPlanFile {
        guard let plan = try? JSONDecoder().decode(HabitPlanFile.self, from: data),
              plan.format == HabitPlanFile.formatName, plan.version == 1 else { throw HabitExchangeError.unsupportedFile }
        guard let from = date(plan.from), let to = date(plan.to), from <= to else { throw HabitExchangeError.invalidRange }
        guard plan.habits.allSatisfy({ !$0.id.isEmpty && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw HabitExchangeError.unsupportedFile
        }
        return plan
    }

    /// Links, creates or moves steps. Never deletes a step or a completion: a habit missing from the plan stays where it is.
    @discardableResult
    static func importPlan(
        _ plan: HabitPlanFile,
        dailyPeriods: [String: DailyCarePeriod] = [:],
        on date: Date = .now,
        calendar: Calendar = .autoupdatingCurrent,
        defaults: UserDefaults = .standard,
        in context: ModelContext
    ) throws -> HabitPlanImportSummary {
        let routines = try context.fetch(FetchDescriptor<Routine>())
        guard let daily = TodayCardsStore.routine(forSlot: 4, in: routines) else { throw HabitExchangeError.missingDaily }
        var links = try context.fetch(FetchDescriptor<HabitPlanLink>())
        let groups = try context.fetch(FetchDescriptor<DailyCareStepGroup>())
        let schedules = try context.fetch(FetchDescriptor<DailyStepSchedule>())
        let planStart = self.date(plan.from) ?? calendar.startOfDay(for: date)
        var trial = routines.first { (5...7).contains($0.cardSlot ?? 0) && same($0.title, trialRoutineTitle) }
        var summary = HabitPlanImportSummary()
        let activityLinks = try context.fetch(FetchDescriptor<DailyStepActivityLink>())

        let base = try context.fetch(FetchDescriptor<DailyBaseStep>())
        let baseIDs = Set(base.map(\.stepID))

        for habit in plan.habits {
            let title = habit.title.trimmingCharacters(in: .whitespacesAndNewlines)
            // Activity cards and the fixed minimum day keep their own Daily step, trial or not: link it and leave its schedule alone.
            // An existing link to a fixed step wins; otherwise its title, or another name of that fixed place.
            let linked = links.first { $0.habitID == habit.id }?.stepID
            let alias = base.first { DailyBaseSlot(rawValue: $0.slot)?.titles.contains { same($0, title) } == true }?.stepID
            if let activity = daily.steps.first(where: { $0.id == linked && baseIDs.contains($0.id) })
                ?? daily.steps.first(where: { same($0.title, title) && (baseIDs.contains($0.id) || DailyStepActivityLink.category(for: $0, in: activityLinks) != nil) })
                ?? daily.steps.first(where: { $0.id == alias }) {
                if let link = links.first(where: { $0.habitID == habit.id }) {
                    if link.stepID != activity.id { link.stepID = activity.id; summary.linked += 1 }
                    link.trialStartDate = nil
                    link.trialDays = nil
                } else {
                    let link = HabitPlanLink(stepID: activity.id, habitID: habit.id)
                    context.insert(link); links.append(link)
                    summary.linked += 1
                }
                continue
            }
            var createdStepID: UUID?
            if habit.kind == .trial && trial == nil {
                trial = try makeTrialRoutine(firstStep: title, on: date, in: context)
                createdStepID = trial?.steps.first?.id
            }
            guard let target = habit.kind == .maintain ? daily : trial else { continue }
            let link = links.first { $0.habitID == habit.id }
            let allSteps = routines.flatMap(\.steps) + (trial?.steps ?? [])
            let linkedIDs = Set(links.map(\.stepID))
            let step: NightRoutineStep
            if let link, let linked = allSteps.first(where: { $0.id == link.stepID }) {
                step = linked
            } else if let match = (target.steps + daily.steps + (trial?.steps ?? [])).first(where: { !linkedIDs.contains($0.id) && same($0.title, title) }) {
                // First import: adopt the step she already has under this title so its history stays in one place.
                step = match
                if match.id == createdStepID { summary.created += 1 } else { summary.linked += 1 }
            } else {
                step = NightRoutineStep(title: title, order: (target.steps.map(\.order).max() ?? -1) + 1, routine: target)
                context.insert(step)
                summary.created += 1
            }
            if step.routine !== target {
                step.order = (target.steps.map(\.order).max() ?? -1) + 1
                step.routine = target // completions follow the step, so history is kept
                summary.moved += 1
            }
            step.title = title
            if target === daily {
                let mask = weekdayMask(habit.weekdays)
                if let schedule = schedules.first(where: { $0.stepID == step.id }) { schedule.weekdaysMask = mask }
                else { context.insert(DailyStepSchedule(stepID: step.id, draft: DailyStepScheduleDraft(weekdaysMask: mask))) }
                let period = dailyPeriods[habit.id]
                if let group = groups.first(where: { $0.stepID == step.id }) {
                    if let period { group.period = period.rawValue }
                } else {
                    context.insert(DailyCareStepGroup(stepID: step.id, period: period ?? .night))
                }
            }
            let entry = link ?? HabitPlanLink(stepID: step.id, habitID: habit.id)
            if link == nil { context.insert(entry); links.append(entry) }
            entry.stepID = step.id
            if habit.kind == .trial {
                entry.trialStartDate = entry.trialStartDate ?? planStart
                entry.trialDays = max(1, habit.trialDays ?? entry.trialDays ?? defaultTrialDays)
            } else {
                entry.trialStartDate = nil
                entry.trialDays = nil
            }
        }
        try RoutineGroupCompletionStore.synchronizeDailyCompletion(for: daily, on: date, calendar: calendar, in: context)
        try context.save()
        defaults.set(plan.from, forKey: rangeFromKey)
        defaults.set(plan.to, forKey: rangeToKey)
        return summary
    }

    /// Every checked day of every linked habit inside the last imported plan's range.
    static func exportLog(
        calendar: Calendar = .autoupdatingCurrent,
        defaults: UserDefaults = .standard,
        in context: ModelContext
    ) throws -> HabitLogFile {
        guard let from = defaults.string(forKey: rangeFromKey), let to = defaults.string(forKey: rangeToKey) else {
            throw HabitExchangeError.noPlanImported
        }
        let steps = Dictionary(try context.fetch(FetchDescriptor<NightRoutineStep>()).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let activityLinks = try context.fetch(FetchDescriptor<DailyStepActivityLink>())
        let cardDays = try context.fetch(FetchDescriptor<SlotSelectionHistory>()).filter { $0.completedAt != nil }
        let base = try context.fetch(FetchDescriptor<DailyBaseStep>())
        let schedules = try context.fetch(FetchDescriptor<DailyStepSchedule>())
        var habits: [String] = []
        var days = Set<HabitLogFile.Day>()
        for link in try context.fetch(FetchDescriptor<HabitPlanLink>()) {
            guard let step = steps[link.stepID], !habits.contains(link.habitID) else { continue }
            habits.append(link.habitID)
            // A Daily activity step is checked through its card, not through step completions.
            let category = step.routine?.cardSlot == 4 ? DailyStepActivityLink.category(for: step, in: activityLinks) : nil
            let dates = category.map { category in cardDays.filter { $0.category == category.rawValue }.map(\.date) }
                ?? step.completions.map(\.date)
            // Halves that share a name ("Medication") are one habit: done only when every scheduled half is.
            // Differently named halves are separate habits, so the linked one counts alone.
            let kind = base.first { $0.stepID == step.id }.flatMap { DailyBaseSlot(rawValue: $0.slot)?.kind }
            let halves = base.filter { DailyBaseSlot(rawValue: $0.slot)?.kind == kind && $0.stepID != step.id }
                .compactMap { steps[$0.stepID] }
                .filter { same($0.title, step.title) }
                .map { half in (id: half.id, days: Set(half.completions.map { CivilDay(date: $0.date, calendar: calendar).key })) }
            for date in dates {
                let key = CivilDay(date: date, calendar: calendar).key
                guard halves.allSatisfy({ $0.days.contains(key) || !DailyStepSchedule.includes($0.id, on: date, in: schedules, calendar: calendar) }) else { continue }
                if key >= from && key <= to { days.insert(.init(habitId: link.habitID, date: key)) }
            }
        }
        let closed = try context.fetch(FetchDescriptor<ClosedDay>()).map(\.dayKey).filter { $0 >= from && $0 <= to }
        return HabitLogFile(from: from, to: to, habits: habits.sorted(),
                            days: days.sorted { ($0.habitId, $0.date) < ($1.habitId, $1.date) }, closedDays: closed.sorted())
    }

    private static func makeTrialRoutine(firstStep: String, on date: Date, in context: ModelContext) throws -> Routine {
        let routines = try context.fetch(FetchDescriptor<Routine>())
        guard let number = (1...3).first(where: { TodayCardsStore.routine(forSlot: $0 + 4, in: routines) == nil }) else {
            throw HabitExchangeError.noExperimentSlot
        }
        try TodayCardsStore.createExperiment(number: number, title: trialRoutineTitle, iconName: "leaf",
                                             steps: [RoutineStepDraft(title: firstStep)], on: date, in: context)
        guard let routine = try context.fetch(FetchDescriptor<Routine>()).first(where: { $0.cardSlot == number + 4 }) else {
            throw HabitExchangeError.noExperimentSlot
        }
        return routine
    }

    static func weekdayMask(_ isoWeekdays: [Int]) -> Int {
        let mask = isoWeekdays.reduce(0) { mask, day in
            (1...7).contains(day) ? mask | (RoutineWeekday(rawValue: day - 1)?.bit ?? 0) : mask
        }
        return mask == 0 ? RoutineSchedule.allDaysMask : mask
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespacesAndNewlines)
            .compare(b.trimmingCharacters(in: .whitespacesAndNewlines), options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    static func date(_ key: String, calendar: Calendar = .autoupdatingCurrent) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, key.count == 10 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
