import SwiftData
import SwiftUI

struct DailyWeeklyStatsView: View {
    @Query private var groups: [DailyCareStepGroup]
    let stats: WeeklyStatsSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                if stats.dailyHabitsScheduled > 0 {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            completionRate
                            completionCount
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            completionRate
                            completionCount
                        }
                    }
                    .accessibilityElement(children: .combine)
                } else {
                    Text("No routine habits scheduled yet this week.")
                        .font(.subheadline)
                        .foregroundStyle(JournalPalette.paperSecondaryInk)
                }

                DailyWeeklyChart(days: stats.dailyDays)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(JournalPalette.plannerSheet, in: .rect(cornerRadius: 12))

            if stats.dailyHabitsScheduled > 0 {
                let habitsByPeriod = Dictionary(grouping: stats.dailyHabits) {
                    DailyCareStepGroup.period(for: $0.id, in: groups)
                }
                VStack(spacing: 6) {
                    ForEach(DailyCarePeriod.allCases) { period in
                        if let habits = habitsByPeriod[period] {
                            DailyWeeklyPeriodView(period: period, habits: habits)
                        }
                    }
                }
            }
        }
    }

    private var completionRate: some View {
        Text(stats.dailyCompletionRate, format: .percent.precision(.fractionLength(0)))
            .font(.system(.largeTitle, design: .rounded).bold())
            .monospacedDigit()
            .foregroundStyle(JournalPalette.plannerAccent)
    }

    private var completionCount: some View {
        Text("\(stats.dailyHabitsCompleted) of \(stats.dailyHabitsScheduled) habits completed")
            .font(.subheadline)
            .foregroundStyle(JournalPalette.paperSecondaryInk)
    }
}
