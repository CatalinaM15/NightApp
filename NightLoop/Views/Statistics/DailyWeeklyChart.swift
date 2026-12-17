import SwiftUI

struct DailyWeeklyChart: View {
    @ScaledMetric(relativeTo: .body) private var barHeight = 42.0
    let days: [DailyHabitStat]

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(days) { day in
                VStack(spacing: 5) {
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Capsule()
                        .fill(JournalPalette.paperRule.opacity(day.isFuture ? 0.14 : 0.27))
                        .overlay(alignment: .bottom) {
                            if day.completionRate > 0 {
                                Capsule()
                                    .fill(JournalPalette.plannerAccent)
                                    .frame(height: barHeight * day.completionRate)
                            }
                        }
                        .frame(width: 8, height: barHeight)
                    Text(day.isFuture || day.scheduled == 0 ? "—" : day.completionRate.formatted(.percent.precision(.fractionLength(0))))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .font(.caption)
                .foregroundStyle(JournalPalette.paperSecondaryInk)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue(status(for: day))
                .help(status(for: day))
            }
        }
    }

    private func status(for day: DailyHabitStat) -> String {
        if day.isFuture { return "Upcoming" }
        if day.scheduled == 0 { return "No habits scheduled" }
        return "\(day.completed) of \(day.scheduled) habits completed"
    }
}
