import SwiftUI

struct DailyWeeklyPeriodView: View {
    let period: DailyCarePeriod
    let habits: [HabitWeekStat]

    var body: some View {
        let completed = habits.reduce(0) { $0 + $1.completedDays }
        let scheduled = habits.reduce(0) { $0 + $1.scheduledDays }
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(habits) { habit in
                    Divider()
                    WeeklyHabitProgressRow(habit: habit)
                }
            }
            .padding(.top, 4)
        } label: {
            LabeledContent {
                Text("\(completed) / \(scheduled)")
                    .monospacedDigit()
                    .foregroundStyle(JournalPalette.paperSecondaryInk)
                    .accessibilityLabel("\(completed) of \(scheduled) habits completed")
            } label: {
                Label(period.title, systemImage: icon)
                    .font(.subheadline.bold())
            }
        }
        .padding(10)
        .tint(JournalPalette.plannerAccent)
        .background(JournalPalette.plannerSheet.opacity(0.65), in: .rect(cornerRadius: 10))
    }

    private var icon: String {
        switch period {
        case .morning: "sunrise"
        case .afternoon: "sun.max"
        case .night: "moon.stars"
        }
    }
}
