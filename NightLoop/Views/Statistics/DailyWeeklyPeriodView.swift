import SwiftUI

struct DailyWeeklyPeriodView: View {
    let period: DailyCarePeriod
    let habits: [HabitWeekStat]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(period.title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(JournalPalette.paperSecondaryInk)
                .accessibilityAddTraits(.isHeader)
            ForEach(habits) { habit in
                WeeklyHabitProgressRow(habit: habit)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var icon: String {
        switch period {
        case .morning: "sunrise"
        case .afternoon: "sun.max"
        case .night: "moon.stars"
        }
    }
}
