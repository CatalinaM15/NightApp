import SwiftUI

struct WeeklyHabitProgressRow: View {
    let habit: HabitWeekStat

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    title.fixedSize()
                    Spacer(minLength: 0)
                    count.fixedSize()
                }
                VStack(alignment: .leading, spacing: 3) {
                    title
                    count
                }
            }

            if habit.scheduledDays > 0 {
                JournalProgressBar(value: Double(habit.completedDays) / Double(habit.scheduledDays))
                    .accessibilityHidden(true)
            }

            if let day = habit.trialDay, let total = habit.trialDays {
                Text(day >= 1 ? "Trial day \(min(day, total)) of \(total)" : "Trial has not started")
                    .font(.caption)
                    .foregroundStyle(JournalPalette.plannerAccent)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(habit.name)
            .font(.subheadline)
    }

    private var count: some View {
        Text("\(habit.completedDays) of \(habit.scheduledDays) days")
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(JournalPalette.paperSecondaryInk)
    }
}
