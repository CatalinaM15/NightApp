import SwiftData
import SwiftUI

struct ExperimentCalendarView: View {
    let routine: Routine
    @Query private var periods: [ExperimentPeriod]
    @State private var selectedDay: Date?

    private var calendar: Calendar { .autoupdatingCurrent }
    private var start: Date {
        periods.first { $0.routineID == routine.id }?.startDate ?? ExperimentPeriod.start(for: routine)
    }
    private var duration: Int { periods.first { $0.routineID == routine.id }?.durationDays ?? 30 }
    private var leadingDays: Int {
        (calendar.component(.weekday, from: start) + 5) % 7
    }
    private var weekCount: Int { (leadingDays + duration + 6) / 7 }

    var body: some View {
        VStack(alignment: .center, spacing: 8) {
            Text(routine.title)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(JournalPalette.plannerAccent)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(16), spacing: 2), count: 7), alignment: .leading, spacing: 2) {
                ForEach(0..<7, id: \.self) { weekday in
                    Text(["L", "M", "X", "J", "V", "S", "D"][weekday])
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(JournalPalette.plannerAccent.opacity(0.6))
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                }
                ForEach(0..<(weekCount * 7), id: \.self) { cell in
                    let offset = cell - leadingDays
                    if (0..<duration).contains(offset),
                       let day = calendar.date(byAdding: .day, value: offset, to: start) {
                        dayButton(day)
                    } else {
                        Color.clear.frame(width: 16, height: 16)
                            .accessibilityHidden(true)
                    }
                }
            }
            .frame(width: 124, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        .padding(.vertical, 8)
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
            RoundedRectangle(cornerRadius: 3)
                .fill(recorded ? JournalPalette.plannerAccent : (future ? Color.white : Color.black).opacity(0.05))
                .overlay {
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(recorded ? JournalPalette.timePickerCream : JournalPalette.plannerAccent.opacity(today ? 1 : 0.8))
                        .offset(y: today ? -1 : 0)
                }
                .overlay(alignment: .bottom) {
                    if today {
                        Circle()
                            .fill(recorded ? JournalPalette.timePickerCream : JournalPalette.plannerAccent)
                            .frame(width: 2, height: 2)
                            .padding(.bottom, 1)
                            .accessibilityHidden(true)
                    }
                }
                .frame(width: 16, height: 16)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityValue(status)
        .help("\(day.formatted(date: .abbreviated, time: .omitted)) · \(status)")
    }
}
