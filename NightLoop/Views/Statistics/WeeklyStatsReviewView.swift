import SwiftData
import SwiftUI

struct WeeklyStatsReviewView: View {
    @Query(sort: \CardOption.sortOrder) private var options: [CardOption]
    @Query(sort: \SlotSelectionHistory.date) private var history: [SlotSelectionHistory]
    @Query(sort: \Routine.cardSlot) private var routines: [Routine]
    @Query private var schedules: [DailyStepSchedule]
    @Query private var activityLinks: [DailyStepActivityLink]
    @Query private var planLinks: [HabitPlanLink]

    let date: Date
    let close: () -> Void
    let openMaintenance: (MaintenanceKind) -> Void
    @AppStorage("statisticsComingUpExpanded") private var comingUpExpanded = false
    @Query private var appointments: [DoctorAppointment]
    @Query private var maintenanceItems: [MaintenanceItem]

    private var stats: WeeklyStatsSnapshot {
        WeeklyStatsCalculator.calculate(on: date, options: options, history: history, routines: routines, schedules: schedules, activityLinks: activityLinks, planLinks: planLinks)
    }

    var body: some View {
        let stats = self.stats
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
                    DailyWeeklyStatsView(stats: stats)
                }
                statCard("Experiments", icon: "flask") {
                    ExperimentWeeklyStatsView(
                        routines: routines.filter { (5...7).contains($0.cardSlot ?? 0) },
                        habits: stats.experimentHabits
                    )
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
