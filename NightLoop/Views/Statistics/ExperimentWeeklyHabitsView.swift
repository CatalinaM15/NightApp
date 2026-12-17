import SwiftUI

struct ExperimentWeeklyHabitsView: View {
    let routines: [Routine]
    let habits: [HabitWeekStat]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(routines) { routine in
                let stepIDs = Set(routine.steps.map(\.id))
                let routineHabits = habits.filter { stepIDs.contains($0.id) }
                if !routineHabits.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(routine.title)
                            .font(.subheadline.bold())
                            .foregroundStyle(JournalPalette.plannerAccent)
                            .accessibilityAddTraits(.isHeader)

                        ForEach(routineHabits) { habit in
                            Divider()
                            WeeklyHabitProgressRow(habit: habit)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(JournalPalette.plannerSheet.opacity(0.65), in: .rect(cornerRadius: 10))
                }
            }
        }
    }
}
