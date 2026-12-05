import SwiftUI

struct DayTimelineActivityRow: View {
    let segment: DayTimelineSegment
    let item: DayTimelineItem
    let now: Date
    var completion: Binding<Bool>? = nil
    var edit: (() -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private var details: String {
        [item.scheduledTaskID == nil ? item.subtitle : "",
         item.startDate < segment.startDate ? "Continues from yesterday" : "",
         item.endDate > segment.endDate ? "Continues tomorrow" : "",
         segment.overlapsPrevious ? "Overlaps another activity" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        let progress = segment.progress(at: now)
        let completed = completion?.wrappedValue == true
        HStack(spacing: 10) {
            DayTimelineHourLabels(segment: segment, now: now)
            ZStack {
                JournalPalette.timelineRemaining
                if progress >= 1 {
                    JournalPalette.plannerAccent
                } else if progress > 0 {
                    LinearGradient(stops: [
                        .init(color: JournalPalette.plannerAccent, location: 0),
                        .init(color: JournalPalette.plannerAccent, location: max(0, progress - 5 / segment.height)),
                        .init(color: .clear, location: min(1, progress + 5 / segment.height)),
                        .init(color: .clear, location: 1)
                    ], startPoint: .top, endPoint: .bottom)
                }
                Image(systemName: item.iconName)
                    .font(.title.weight(.regular))
                    .foregroundStyle(progress >= 0.5 ? JournalPalette.timePickerCream : JournalPalette.plannerAccent)
            }
            .frame(width: 46, height: segment.height)
            .clipShape(Capsule())
            .anchorPreference(key: TimelineBubbleBoundsKey.self, value: .bounds) { [segment.id: $0] }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: progress)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("\(item.startDate.formatted(date: .omitted, time: .shortened))–\(item.endDate.formatted(date: .omitted, time: .shortened)) · \(DayTimelineSegment.durationLabel(item.endDate.timeIntervalSince(item.startDate)))")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                if let edit {
                    Button(action: edit) { Text(item.title).font(.title2.weight(.semibold)).strikethrough(completed).multilineTextAlignment(.leading) }
                        .buttonStyle(.plain).accessibilityLabel("Edit \(item.title)")
                } else {
                    Text(item.title).font(.title2.weight(.semibold))
                }
                if segment.contains(now) {
                    Text("\(DayTimelineSegment.durationLabel(item.endDate.timeIntervalSince(now))) remaining")
                        .font(.caption).foregroundStyle(JournalPalette.plannerAccent)
                }
                if !details.isEmpty { Text(details).font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk) }
            }
            .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let completion {
                Button { completion.wrappedValue.toggle() } label: {
                    Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                        .font(.title).frame(width: 28, height: 36)
                }
                .buttonStyle(.plain)
                .foregroundStyle(JournalPalette.plannerAccent)
                .accessibilityLabel(completed ? "Reopen \(item.title)" : "Complete \(item.title)")
                .accessibilityValue(completed ? "Completed" : "Incomplete")
            } else {
                Image(systemName: "calendar").font(.caption)
                    .foregroundStyle(JournalPalette.paperSecondaryInk)
                    .accessibilityLabel("Read-only calendar appointment")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .background(isHovered ? JournalPalette.timePickerCream.opacity(0.15) : .clear, in: RoundedRectangle(cornerRadius: 12))
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
    }
}
