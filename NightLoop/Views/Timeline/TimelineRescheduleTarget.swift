import SwiftUI

struct TimelineRescheduleTarget: ViewModifier {
    let source: ScheduledTaskOccurrence?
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
            .onDrop(of: [.text], delegate: TimelineTaskDropDelegate(source: source, token: token, segment: segment,
                height: height, date: date, proposal: $proposal, accept: accept))
            .overlay(alignment: .topTrailing) {
                if let proposal, proposal.targetID == segment.id, let source {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Move to \(proposal.startDate.formatted(date: .omitted, time: .shortened))–\(proposal.startDate.addingTimeInterval(Double(source.draft.durationMinutes) * 60).formatted(date: .omitted, time: .shortened))")
                        let conflicts = ScheduledTaskRescheduling.conflicts(for: source, startingAt: proposal.startDate, items: items)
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
