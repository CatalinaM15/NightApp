import SwiftUI

struct TimelineRescheduleTarget: ViewModifier {
    let source: ScheduledTaskOccurrence?
    var allDaySource: AllDayTask? = nil
    var calendarSource: NightLoopCalendarEvent? = nil
    let token: UUID
    let segment: DayTimelineSegment
    let date: Date
    let items: [DayTimelineItem]
    @Binding var proposal: ScheduledTaskDropProposal?
    let accept: (String, Date) -> Void
    @State private var height = 1.0

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { height = $0 }
            .onDrop(of: [.text], delegate: TimelineTaskDropDelegate(source: source, allDaySource: allDaySource, calendarSource: calendarSource, token: token, segment: segment,
                height: height, date: date, proposal: $proposal, accept: accept))
            .overlay(alignment: .topTrailing) {
                if let proposal, proposal.targetID == segment.id, source != nil || allDaySource != nil || calendarSource != nil {
                    VStack(alignment: .leading, spacing: 3) {
                        let duration = calendarSource.map(\.timelineDragDuration) ?? Double(allDaySource == nil ? source?.draft.durationMinutes ?? 30 : 30) * 60
                        let end = proposal.startDate.addingTimeInterval(duration)
                        Text("\(allDaySource == nil && calendarSource?.isAllDay != true ? "Move" : "Schedule") to \(proposal.startDate.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))")
                        let conflicts = items.filter { (source == nil || $0.occurrenceID != source?.id) && $0.id != calendarSource?.id && $0.startDate < end && $0.endDate > proposal.startDate }
                        if !conflicts.isEmpty {
                            Text("Coincide con: \(conflicts.map(\.title).joined(separator: ", "))")
                                .font(.caption2)
                        }
                    }
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(JournalPalette.plannerAccent)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(JournalPalette.timePickerCream, in: Capsule())
                        .shadow(color: .black.opacity(0.1), radius: 4, y: 2)
                        .allowsHitTesting(false)
                }
            }
    }
}
