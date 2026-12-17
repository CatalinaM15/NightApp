import SwiftUI

struct ExperimentWeeklyStatsView: View {
    let routines: [Routine]
    let habits: [HabitWeekStat]

    var body: some View {
        if routines.isEmpty {
            Text("No active experiments.")
                .font(.subheadline)
                .foregroundStyle(JournalPalette.paperSecondaryInk)
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: 10, alignment: .top)], spacing: 10) {
                ForEach(routines) { routine in
                    let stepIDs = Set(routine.steps.map(\.id))
                    VStack(alignment: .leading, spacing: 12) {
                        Text(routine.title)
                            .font(.headline)
                            .foregroundStyle(JournalPalette.plannerAccent)
                            .accessibilityAddTraits(.isHeader)

                        ExperimentCalendarView(routine: routine, showsTitle: false)

                        ForEach(habits.filter { stepIDs.contains($0.id) }) { habit in
                            Divider()
                            WeeklyHabitProgressRow(habit: habit)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(JournalPalette.plannerSheet, in: .rect(cornerRadius: 12))
                }
            }
        }
    }
}
