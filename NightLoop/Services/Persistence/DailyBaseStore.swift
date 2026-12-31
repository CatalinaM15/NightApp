import Foundation
import SwiftData

/// The fixed first row of Daily. Exercise is handled by `RoutineStore.ensureDailyExercise`.
enum DailyBaseSlot: String, CaseIterable {
    case medicineMorning, medicineNight, skincareMorning, skincareNight, prep, water

    enum Kind: CaseIterable { case medicine, skincare, prep, water }

    var kind: Kind {
        switch self {
        case .medicineMorning, .medicineNight: .medicine
        case .skincareMorning, .skincareNight: .skincare
        case .prep: .prep
        case .water: .water
        }
    }

    var period: DailyCarePeriod {
        switch self {
        case .medicineMorning, .skincareMorning, .water: .morning
        case .medicineNight, .skincareNight, .prep: .night
        }
    }

    /// Titles of steps she may already have; the first is used for a new one.
    var titles: [String] {
        switch self {
        case .medicineMorning, .medicineNight: ["Medicine", "Medication", "Medicina", "Meds"]
        case .skincareMorning: ["Skincare", "Skin care", "Morning skin care"]
        case .skincareNight: ["Skincare", "Skin care", "Night routine"]
        case .prep: ["Prep", "Prep tomorrow", "Prep for next day"]
        case .water: ["Water", "Agua", "Hydrate"]
        }
    }
}

@MainActor
enum DailyBaseStore {
    static let waterGoal = 8

    /// Fills every empty place, adopting a step with the same title so its history stays.
    static func ensure(_ routine: Routine, on date: Date = .now, in context: ModelContext) throws {
        var links = try context.fetch(FetchDescriptor<DailyBaseStep>())
        let groups = try context.fetch(FetchDescriptor<DailyCareStepGroup>())
        let activityLinks = try context.fetch(FetchDescriptor<DailyStepActivityLink>())
        var changed = false
        for slot in DailyBaseSlot.allCases {
            let link = links.first { $0.slot == slot.rawValue }
            if let link, routine.steps.contains(where: { $0.id == link.stepID }) { continue }
            let taken = Set(links.map(\.stepID))
            let match = routine.steps.sorted { $0.order < $1.order }.first { step in
                !taken.contains(step.id) && DailyStepActivityLink.category(for: step, in: activityLinks) == nil
                    && slot.titles.contains { $0.caseInsensitiveCompare(step.title.trimmingCharacters(in: .whitespaces)) == .orderedSame }
                    && (slot.kind == .prep || slot.kind == .water || DailyCareStepGroup.period(for: step.id, in: groups) == slot.period)
            }
            let step: NightRoutineStep
            if let match { step = match }
            else {
                step = NightRoutineStep(title: slot.titles[0], order: (routine.steps.map(\.order).max() ?? -1) + 1, routine: routine)
                context.insert(step)
                context.insert(DailyCareStepGroup(stepID: step.id, period: slot.period))
            }
            if let link { link.stepID = step.id }
            else {
                let new = DailyBaseStep(slot: slot.rawValue, stepID: step.id)
                context.insert(new)
                links.append(new)
            }
            changed = true
        }
        guard changed else { return }
        try RoutineGroupCompletionStore.synchronizeDailyCompletion(for: routine, on: date, in: context)
        try context.save()
    }

    /// Glasses are kept per day; the eighth one checks the Water step, so history and export need nothing else.
    static func setWater(_ glasses: Int, step: NightRoutineStep, in routine: Routine, on date: Date,
                         calendar: Calendar = .autoupdatingCurrent, context: ModelContext) throws {
        let key = CivilDay(date: date, calendar: calendar).key
        let count = min(max(glasses, 0), waterGoal)
        if let day = try context.fetch(FetchDescriptor<WaterDay>()).first(where: { $0.dayKey == key }) { day.glasses = count }
        else { context.insert(WaterDay(dayKey: key, glasses: count)) }
        try context.save()
        if count == waterGoal { _ = try RoutineGroupCompletionStore.complete(step, in: routine, at: date, calendar: calendar, in: context) }
        else { try RoutineGroupCompletionStore.uncomplete(step, in: routine, at: date, calendar: calendar, in: context) }
    }
}
