import SwiftUI

struct DayTimelineGapRow: View {
    let segment: DayTimelineSegment
    let now: Date
    let addTask: (ScheduledTaskDraft) -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            DayTimelineHourLabels(segment: segment, now: now)
            Color.clear.frame(width: 46, height: segment.height)
            VStack(alignment: .leading, spacing: 10) {
                if segment.showsFreeTime(at: now) {
                    let remaining = segment.freeDuration(at: now)
                    let duration = DayTimelineSegment.durationLabel(remaining)
                    Text(remaining < 3600 ? "\(duration) break" : "Free until \(segment.endDate.formatted(date: .omitted, time: .shortened)) · \(duration)")
                        .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                }
                if segment.offersAddTask(at: now) {
                    Button {
                        if let draft = segment.taskDraft(at: .now) { addTask(draft) }
                    } label: {
                        Label("Add task here", systemImage: "plus")
                            .font(.caption.weight(.medium))
                            .padding(.vertical, 4)
                            .foregroundStyle(JournalPalette.plannerAccent.opacity(isHovered ? 1 : 0.85))
                            .underline(isHovered)
                    }
                    .buttonStyle(.plain)
                    .disabled(segment.taskDraft(at: now) == nil)
                    .onHover { isHovered = $0 }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: segment.height)
        .padding(.horizontal, 4)
    }
}
