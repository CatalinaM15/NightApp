import SwiftData
import SwiftUI

struct WeeklyStatsReviewView: View {
    @Query(sort: \CardOption.sortOrder) private var options: [CardOption]
    @Query(sort: \SlotSelectionHistory.date) private var history: [SlotSelectionHistory]
    @Query(sort: \Routine.cardSlot) private var routines: [Routine]
    @Query private var schedules: [DailyStepSchedule]
    @Query private var activityLinks: [DailyStepActivityLink]

    let date: Date
    let close: () -> Void

    private var stats: WeeklyStatsSnapshot {
        WeeklyStatsCalculator.calculate(on: date, options: options, history: history, routines: routines, schedules: schedules, activityLinks: activityLinks)
    }

    var body: some View {
        let stats = self.stats
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WEEKLY REVIEW").font(JournalTypography.eyebrow).tracking(1.4).foregroundStyle(JournalPalette.ember)
                        Text("Today's Cards").font(JournalTypography.journalTitle)
                        Text("\(stats.weekStart.formatted(date: .abbreviated, time: .omitted)) – \(stats.weekEnd.formatted(date: .abbreviated, time: .omitted))")
                            .font(JournalTypography.date).foregroundStyle(JournalPalette.secondaryInk)
                    }
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                        .accessibilityLabel("Return Home")
                        .buttonStyle(.plain)
                        .foregroundStyle(JournalPalette.raised)
                        .background(JournalPalette.card, in: Circle())
                        .help("Close weekly stats")
                }

                statCard("Body Care", icon: "sparkles") {
                    ForEach(stats.bodyCare) { item in
                        statLine(item.optionName, value: item.daysSinceLastCompleted.map { "\($0) day\($0 == 1 ? "" : "s") ago" } ?? "Never")
                    }
                }
                statCard("Exercise", icon: "figure.run") {
                    ratio(stats.exerciseCompletedDays)
                }
                statCard("Hobby", icon: "paintbrush.pointed") {
                    Text(stats.hobbiesDone.isEmpty ? "No hobbies completed yet this week." : "This week you did: \(stats.hobbiesDone.joined(separator: ", ")).")
                }
                statCard("Daily", icon: "heart.text.square") {
                    dailyBars(stats.dailyDays)
                    if stats.dailyHabitsScheduled == 0 {
                        Text("No routine habits scheduled yet this week.").foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 12) {
                            Text(stats.dailyCompletionRate.formatted(.percent.precision(.fractionLength(0))))
                                .font(.title2.weight(.semibold))
                            ProgressView(value: stats.dailyCompletionRate).tint(JournalPalette.raised)
                        }
                        Text("\(stats.dailyHabitsCompleted) of \(stats.dailyHabitsScheduled) habits completed")
                            .font(.caption)
                    }
                }
                statCard("Experiments", icon: "flask") {
                    if stats.experiments.isEmpty {
                        Text("No active experiments.").foregroundStyle(.secondary)
                    } else {
                        ForEach(stats.experiments) { experiment in
                            statLine(experiment.name, value: "\(experiment.completedDays)/7 · \(experiment.streakDays)-day streak")
                        }
                    }
                }
            }
            .padding(24)
        }
        .foregroundStyle(JournalPalette.ink)
        .background { LeatherJournalBackground() }
    }

    private func dailyBars(_ days: [DailyHabitStat]) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    Text(day.isFuture || day.scheduled == 0 ? "—" : day.completionRate.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(JournalPalette.paperSecondaryInk)
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 5).fill(JournalPalette.paperRule.opacity(0.25))
                        RoundedRectangle(cornerRadius: 5)
                            .fill(JournalPalette.raised)
                            .frame(height: 80 * day.completionRate)
                    }
                    .frame(height: 80)
                    .opacity(day.isFuture ? 0.35 : 1)
                    Text(day.date.formatted(.dateTime.weekday(.abbreviated)))
                        .font(.caption2)
                        .foregroundStyle(JournalPalette.paperSecondaryInk)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.date.formatted(.dateTime.weekday(.wide)))
                .accessibilityValue(day.isFuture ? "Upcoming" : day.scheduled == 0 ? "No habits scheduled" : "\(day.completed) of \(day.scheduled) habits completed")
                .help(day.isFuture ? "Upcoming" : "\(day.completed) of \(day.scheduled) habits completed")
            }
        }
    }

    private func ratio(_ completed: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(completed)/7").font(.title2.weight(.semibold))
            ProgressView(value: Double(completed), total: 7).tint(JournalPalette.raised)
        }
    }

    private func statLine(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }

    private func statCard<Content: View>(_ title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon).font(JournalTypography.sectionTitle)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }
}
