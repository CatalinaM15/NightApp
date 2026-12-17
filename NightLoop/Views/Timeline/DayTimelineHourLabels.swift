import SwiftUI

struct DayTimelineHourLabels: View {
    let segment: DayTimelineSegment
    let now: Date
    var showsEndTime = true
    var height: Double? = nil

    var body: some View {
        let isCurrent = segment.contains(now)
        let height = height ?? segment.height
        let currentY = segment.item == nil
            ? max(20, min(height - 20, height * segment.progress(at: now)))
            : height * segment.progress(at: now)
        ZStack(alignment: .topTrailing) {
            if segment.item != nil {
                Text(segment.startDate, style: .time)
                    .opacity(isCurrent && currentY < 22 ? 0 : 1)
                    .offset(y: -6)
                if showsEndTime {
                    Text(segment.endDate, style: .time)
                        .opacity(isCurrent && height - currentY < 22 ? 0 : 1)
                        .offset(y: height - 6)
                }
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
        .frame(width: 48, height: height, alignment: .topTrailing)
    }
}
