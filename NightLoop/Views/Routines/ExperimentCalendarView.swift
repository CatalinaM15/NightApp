import SwiftData
import SwiftUI

struct ExperimentCalendarView: View {
    let routine: Routine
    var showsTitle = true
    @Query private var periods: [ExperimentPeriod]
    @State private var selectedDay: Date?
    @ScaledMetric(relativeTo: .caption) private var dayHeight = 26.0

    private var calendar: Calendar { .autoupdatingCurrent }
    private var start: Date {
        periods.first { $0.routineID == routine.id }?.startDate ?? ExperimentPeriod.start(for: routine)
    }
    private var duration: Int { periods.first { $0.routineID == routine.id }?.durationDays ?? 30 }
    private var leadingDays: Int {
        (calendar.component(.weekday, from: start) + 5) % 7
    }
    private var weekCount: Int { (leadingDays + duration + 6) / 7 }
    private var end: Date { calendar.date(byAdding: .day, value: duration - 1, to: start) ?? start }

    var body: some View {
        VStack(alignment: .center, spacing: 8) {
            if showsTitle {
                Text(routine.title)
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(JournalPalette.plannerAccent)
            }
            Text(start..<end, format: .interval.month(.abbreviated).day())
                .font(.caption)
                .foregroundStyle(JournalPalette.paperSecondaryInk)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 3) {
                ForEach(0..<7, id: \.self) { weekday in
                    Text(calendar.veryShortStandaloneWeekdaySymbols[(weekday + 1) % 7])
                        .font(.caption)
                        .foregroundStyle(JournalPalette.paperSecondaryInk)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(weekCount * 7), id: \.self) { cell in
                    let offset = cell - leadingDays
                    if (0..<duration).contains(offset),
                       let day = calendar.date(byAdding: .day, value: offset, to: start) {
                        dayButton(day)
                    } else {
                        Color.clear.frame(height: dayHeight)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(maxWidth: 350)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .sheet(isPresented: Binding(get: { selectedDay != nil }, set: { if !$0 { selectedDay = nil } })) {
            if let selectedDay {
                ExperimentDayEditorView(routine: routine, date: selectedDay)
            }
        }
    }

    private func dayButton(_ day: Date) -> some View {
        let future = calendar.startOfDay(for: day) > calendar.startOfDay(for: .now)
        let today = calendar.isDateInToday(day)
        let recorded = RoutineGroupCompletionStore.completedStepCount(for: routine, on: day) > 0
        let recordStatus = future ? "Upcoming" : recorded ? "Recorded" : "No record"
        let status = today ? "Today · \(recordStatus)" : recordStatus
        return Button { selectedDay = day } label: {
            Text(day.formatted(.dateTime.day()))
                .font(.caption.weight(recorded || today ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(recorded ? JournalPalette.timePickerCream : JournalPalette.paperInk)
                .frame(maxWidth: .infinity)
                .frame(height: dayHeight)
                .background {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(recorded ? JournalPalette.plannerAccent : JournalPalette.paperRule.opacity(future ? 0.06 : 0.20))
                }
                .overlay {
                    if today {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(recorded ? JournalPalette.timePickerCream : JournalPalette.plannerAccent, lineWidth: 1.5)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(status)
        .help("\(day.formatted(date: .abbreviated, time: .omitted)) · \(status)")
    }
}
