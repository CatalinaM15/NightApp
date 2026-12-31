import SwiftUI

struct DayTimelineActivityRow: View {
    let segment: DayTimelineSegment
    let item: DayTimelineItem
    let now: Date
    var completion: Binding<Bool>? = nil
    var edit: (() -> Void)? = nil
    var showsEndTime = true
    var showsTrack = true
    var showsInlineIcon = false
    @State private var isHovered = false

    private var details: String {
        [item.scheduledTaskID == nil ? item.subtitle : "",
         item.startDate < segment.startDate ? "Continues from yesterday" : "",
         item.endDate > segment.endDate ? "Continues tomorrow" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        let completed = item.dayMarker == nil && completion?.wrappedValue == true
        HStack(spacing: 10) {
            if showsTrack {
                DayTimelineHourLabels(segment: segment, now: now, showsEndTime: showsEndTime)
                DayTimelineBubble(segment: segment, now: now)
            } else if showsInlineIcon {
                Image(systemName: item.iconName)
                    .font(.callout).foregroundStyle(item.dayMarker == nil ? JournalPalette.plannerAccent : JournalPalette.dayMarker)
                    .frame(width: 18)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("\(item.startDate.formatted(date: .omitted, time: .shortened))–\(item.endDate.formatted(date: .omitted, time: .shortened)) · \(DayTimelineSegment.durationLabel(item.endDate.timeIntervalSince(item.startDate)))")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                if let edit {
                    Button(action: edit) { Text(item.title).font(.system(.title3, design: .rounded, weight: .semibold)).strikethrough(completed).multilineTextAlignment(.leading) }
                        .buttonStyle(.plain).accessibilityLabel("Edit \(item.title)")
                } else {
                    Text(item.title).font(.system(.title3, design: .rounded, weight: .semibold)).strikethrough(completed)
                }
                if segment.contains(now) {
                    Text("\(DayTimelineSegment.durationLabel(item.endDate.timeIntervalSince(now))) remaining")
                        .font(.caption).foregroundStyle(JournalPalette.plannerAccent)
                }
                if !details.isEmpty {
                    HStack(spacing: 5) {
                        if let calendarID = item.calendarID {
                            Circle().fill(JournalPalette.calendarAccent(for: calendarID)).frame(width: 8, height: 8)
                        }
                        Text(details).font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                    }
                }
            }
            .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
            .frame(maxWidth: .infinity, alignment: .leading)
            if item.dayMarker != nil {
                Color.clear.frame(width: 32, height: 36).accessibilityHidden(true)
            } else if let completion {
                Button { completion.wrappedValue.toggle() } label: {
                    Image(systemName: completed ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 21)).frame(width: 32, height: 36)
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
