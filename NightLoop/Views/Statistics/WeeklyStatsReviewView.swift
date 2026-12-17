import SwiftData
import SwiftUI

struct WeeklyStatsReviewView: View {
    @Query(sort: \CardOption.sortOrder) private var options: [CardOption]
    @Query(sort: \SlotSelectionHistory.date) private var history: [SlotSelectionHistory]
    @Query(sort: \Routine.cardSlot) private var routines: [Routine]
    @Query private var schedules: [DailyStepSchedule]
    @Query private var activityLinks: [DailyStepActivityLink]
    @Query private var planLinks: [HabitPlanLink]

    @State private var experimentGridWidth: CGFloat = 0

    let date: Date
    let close: () -> Void
    let openMaintenance: (MaintenanceKind) -> Void
    @AppStorage("statisticsComingUpExpanded") private var comingUpExpanded = false
    @AppStorage("statisticsDailyHabitsExpanded") private var dailyHabitsExpanded = false
    @Query private var appointments: [DoctorAppointment]
    @Query private var maintenanceItems: [MaintenanceItem]

    private var stats: WeeklyStatsSnapshot {
        WeeklyStatsCalculator.calculate(on: date, options: options, history: history, routines: routines, schedules: schedules, activityLinks: activityLinks, planLinks: planLinks)
    }

    var body: some View {
        let stats = self.stats
        let experiments = routines.filter { ($0.cardSlot ?? 0) > 4 }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WEEKLY REVIEW").font(JournalTypography.eyebrow).tracking(1.4).foregroundStyle(JournalPalette.headerGold)
                        Text("Today's Cards").font(JournalTypography.journalTitle)
                        Text("\(stats.weekStart.formatted(date: .abbreviated, time: .omitted)) – \(stats.weekEnd.formatted(date: .abbreviated, time: .omitted))")
                            .font(JournalTypography.date).foregroundStyle(JournalPalette.secondaryInk)
                    }
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                        .accessibilityLabel("Return Home")
                        .keyboardShortcut(.cancelAction)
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
                    if stats.dailyHabitsScheduled == 0 {
                        dailyBars(stats.dailyDays)
                        Text("No routine habits scheduled yet this week.").foregroundStyle(JournalPalette.paperSecondaryInk)
                    } else {
                        Text(dailySummary(stats)).font(.headline)
                        dailyBars(stats.dailyDays)
                        Divider()
                        DisclosureGroup(isExpanded: $dailyHabitsExpanded) {
                            DailyWeeklyHabitsView(habits: stats.dailyHabits).padding(.top, 8)
                        } label: {
                            Text("Habits").font(.subheadline.weight(.semibold))
                        }
                        .tint(JournalPalette.plannerAccent)
                    }
                }
                statCard("Experiments", icon: "flask") {
                    if experiments.isEmpty {
                        Text("No active experiments.").foregroundStyle(.secondary)
                    } else {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16, alignment: .topLeading), count: experimentGridWidth >= 324 ? 2 : 1), alignment: .leading, spacing: 16) {
                            ForEach(experiments) { routine in
                                ExperimentCalendarView(routine: routine)
                                // Only habits on trial from LifePlanner get "x of y days", in their own cell right after their calendar.
                                let trialHabits = stats.experimentHabits.filter { habit in
                                    routine.steps.contains { $0.id == habit.id } && planLinks.contains { $0.stepID == habit.id }
                                }
                                if !trialHabits.isEmpty {
                                    ExperimentWeeklyHabitsView(routine: routine, habits: trialHabits)
                                }
                            }
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { experimentGridWidth = $0 }
                    }
                }
                comingUp
            }
            .padding(20)
        }
        .foregroundStyle(JournalPalette.ink)
        .background { LeatherJournalBackground() }
    }

    @ViewBuilder
    private var comingUp: some View {
        let items = MaintenanceItem.comingUp(from: maintenanceItems, on: date, appointments: appointments)
        if !items.isEmpty {
            ComingUpSectionView(items: items, appointments: appointments, date: date,
                isExpanded: $comingUpExpanded, openMaintenance: openMaintenance)
        }
    }

    private func dailySummary(_ stats: WeeklyStatsSnapshot) -> String {
        let done = "\(stats.dailyHabitsCompleted) of \(stats.dailyHabitsScheduled) habits done"
        guard let best = stats.dailyDays.filter({ !$0.isFuture && $0.completed > 0 }).max(by: { $0.completionRate < $1.completionRate }) else { return done }
        return done + " · best day " + best.date.formatted(.dateTime.weekday(.wide))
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
            JournalProgressBar(value: Double(completed) / 7)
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
