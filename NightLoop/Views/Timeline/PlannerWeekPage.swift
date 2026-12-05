import SwiftUI

struct PlannerWeekPage: View {
    let week: Date
    let selectedDate: Date
    let select: (Date) -> Void
    @State private var hoveredDay: Date?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(DayTimelineLayout.weekDays(containing: week), id: \.self) { day in
                let isSelected = Calendar.autoupdatingCurrent.isDate(day, inSameDayAs: selectedDate)
                Button { select(day) } label: {
                    VStack(spacing: 6) {
                        Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption2)
                        Text(day.formatted(.dateTime.day())).font(.headline.monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .foregroundStyle(isSelected ? JournalPalette.plannerAccent : JournalPalette.timePickerCream)
                    .background(isSelected ? JournalPalette.timePickerCream : JournalPalette.timePickerCream.opacity(hoveredDay == day ? 0.1 : 0), in: Capsule())
                    .shadow(color: .black.opacity(isSelected ? 0.15 : 0), radius: 6, y: 3)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { hoveredDay = $0 ? day : nil }
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}
