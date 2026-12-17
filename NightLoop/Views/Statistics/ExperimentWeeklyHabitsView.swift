import SwiftUI

/// The trial habits of one experiment, set beside its calendar with no card: name and week dots only.
struct ExperimentWeeklyHabitsView: View {
    let routine: Routine
    let habits: [HabitWeekStat]

    var body: some View {
        let stepIDs = Set(routine.steps.map(\.id))
        let routineHabits = habits.filter { stepIDs.contains($0.id) }
        if !routineHabits.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(routineHabits) { habit in
                    // Mirrors ExperimentCalendarView's top: name on its title line, dots on its weekday row.
                    VStack(alignment: .leading, spacing: 8) {
                        Text(habit.name).font(.subheadline).lineLimit(1).foregroundStyle(JournalPalette.plannerAccent)
                        HabitWeekDots(days: habit.days).frame(height: 16)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 8)
        }
    }
}
