import Foundation
import SwiftData

/// The five Daily circles for the small widget, read and marked the way `DailyCareView` does.
@MainActor
struct DailyWidgetState {
    private let context: ModelContext
    private let date: Date
    private let routine: Routine
    private let halves: [(slot: DailyBaseSlot, step: NightRoutineStep)]
    private let exercise: NightRoutineStep?
    private let activityLinks: [DailyStepActivityLink]
    private let history: [SlotSelectionHistory]

    init?(context: ModelContext, date: Date) throws {
        guard let routine = TodayCardsStore.routine(forSlot: 4, in: try context.fetch(FetchDescriptor<Routine>())) else { return nil }
        let schedules = try context.fetch(FetchDescriptor<DailyStepSchedule>())
        let steps = routine.steps.filter { DailyStepSchedule.includes($0.id, on: date, in: schedules) }
        let base = try context.fetch(FetchDescriptor<DailyBaseStep>())
        let links = try context.fetch(FetchDescriptor<DailyStepActivityLink>())
        self.context = context
        self.date = date
        self.routine = routine
        activityLinks = links
        history = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
        halves = DailyBaseSlot.allCases.compactMap { slot in
            guard let link = base.first(where: { $0.slot == slot.rawValue }),
                  let step = steps.first(where: { $0.id == link.stepID }) else { return nil }
            return (slot, step)
        }
        exercise = steps.first { DailyStepActivityLink.category(for: $0, in: links) == .exercise }
    }

    private var exerciseSelection: SlotSelectionHistory? {
        history.first { $0.category == RotatingCardCategory.exercise.rawValue && Calendar.autoupdatingCurrent.isDate($0.date, inSameDayAs: date) }
    }

    private func isDone(_ step: NightRoutineStep) -> Bool {
        if let category = DailyStepActivityLink.category(for: step, in: activityLinks) {
            return history.contains { $0.category == category.rawValue && $0.completedAt != nil
                && Calendar.autoupdatingCurrent.isDate($0.date, inSameDayAs: date) }
        }
        return RoutineGroupCompletionStore.isComplete(step, on: date)
    }

    private func glasses(_ step: NightRoutineStep) throws -> Int {
        let key = CivilDay(date: date).key
        let stored = try context.fetch(FetchDescriptor<WaterDay>()).first { $0.dayKey == key }?.glasses ?? 0
        return isDone(step) ? DailyBaseStore.waterGoal : min(stored, DailyBaseStore.waterGoal - 1)
    }

    func items() throws -> [WidgetDaily] {
        var items: [WidgetDaily] = []
        for (kind, title, icon) in [(DailyBaseSlot.Kind.medicine, "Medicina", "pills"), (.skincare, "Skincare", "sparkles"),
                                    (.prep, "Prep", "text.book.closed")] {
            let mine = halves.filter { $0.slot.kind == kind }
            guard !mine.isEmpty else { continue }
            let pending = mine.filter { !isDone($0.step) }
            items.append(WidgetDaily(kind: "\(kind)", title: title, iconName: icon,
                progress: Double(mine.count - pending.count) / Double(mine.count),
                startsAtBottom: !pending.isEmpty && !pending.contains { $0.slot.period == .morning },
                step: 1 / Double(mine.count)))
        }
        if exercise != nil {
            items.append(WidgetDaily(kind: "exercise", title: "Ejercicio", iconName: "dumbbell",
                progress: exerciseSelection?.completedAt == nil ? 0 : 1, step: exerciseSelection == nil ? 0 : 1))
        }
        if let water = halves.first(where: { $0.slot.kind == .water })?.step {
            items.append(WidgetDaily(kind: "water", title: "Agua", iconName: "drop",
                progress: Double(try glasses(water)) / Double(DailyBaseStore.waterGoal),
                step: 1 / Double(DailyBaseStore.waterGoal)))
        }
        return items
    }

    /// What one click on the circle does in the app.
    func tap(_ kind: String, at now: Date) throws {
        if kind == "exercise" {
            // Without a chosen activity the app just opens, to pick one.
            guard let selection = exerciseSelection else { return }
            if selection.completedAt == nil { try TodayCardsStore.complete(selection, at: now, in: context) }
            else { try TodayCardsStore.undoCompletion(selection, in: context) }
            return
        }
        let mine = halves.filter { "\($0.slot.kind)" == kind }
        guard !mine.isEmpty else { return }
        if kind == "water" {
            let count = try glasses(mine[0].step)
            if count < DailyBaseStore.waterGoal {
                try DailyBaseStore.setWater(count + 1, step: mine[0].step, in: routine, on: date, context: context)
            }
            return
        }
        let pending = mine.filter { !isDone($0.step) }
        if pending.isEmpty {
            for half in mine { try RoutineGroupCompletionStore.uncomplete(half.step, in: routine, at: date, in: context) }
        } else {
            let night = DailyCarePeriod.current(at: now) == .night
            let due = pending.first { ($0.slot.period == .night) == night } ?? pending[0]
            _ = try RoutineGroupCompletionStore.complete(due.step, in: routine, at: date, in: context)
        }
    }
}
