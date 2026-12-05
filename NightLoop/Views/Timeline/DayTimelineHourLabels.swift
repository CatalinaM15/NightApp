import SwiftUI

struct DayTimelineHourLabels: View {
    let segment: DayTimelineSegment
    let now: Date

    var body: some View {
        let isCurrent = segment.contains(now)
        let currentY = segment.item == nil
            ? max(20, min(segment.height - 20, segment.height * segment.progress(at: now)))
            : segment.height * segment.progress(at: now)
        ZStack(alignment: .topTrailing) {
            if segment.item != nil {
                Text(segment.startDate, style: .time)
                    .opacity(isCurrent && currentY < 22 ? 0 : 1)
                    .offset(y: -6)
                Text(segment.endDate, style: .time)
                    .opacity(isCurrent && segment.height - currentY < 22 ? 0 : 1)
                    .offset(y: segment.height - 6)
            }
            if isCurrent {
                Text(now, style: .time)
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(JournalPalette.plannerAccent)
                    .offset(y: currentY - 7)
                    .accessibilityLabel("Current time \(now.formatted(date: .omitted, time: .shortened))")
            }
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(JournalPalette.paperSecondaryInk)
        .frame(width: 48, height: segment.height, alignment: .topTrailing)
    }
}
