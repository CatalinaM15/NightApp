import SwiftUI

struct DayTimelineOverlapGroup<Content: View>: View {
    let group: DayTimelineGroup
    let now: Date
    var showsEndTime = true
    @ViewBuilder let content: (DayTimelineSegment) -> Content
    @State private var contentHeight = 0.0

    var body: some View {
        let height = max(group.height, contentHeight)
        HStack(spacing: 10) {
            DayTimelineHourLabels(segment: group.range, now: now, showsEndTime: showsEndTime, height: height)
            ZStack(alignment: .topLeading) {
                ForEach(Array(group.segments.enumerated()), id: \.element.id) { index, segment in
                    let bounds = group.bubbleBounds(for: segment, height: height)
                    DayTimelineBubble(segment: segment, now: now, width: 30, height: bounds.height,
                                      showsIcon: group.segments.count <= 3)
                        .overlay { Capsule().stroke(JournalPalette.cardOpaque.opacity(0.7), lineWidth: 1) }
                        .offset(x: 16 * Double(index) / Double(group.segments.count - 1), y: bounds.top)
                }
            }
            .frame(width: 46, height: height, alignment: .topLeading)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(group.segments.count) overlapping activities")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(JournalPalette.plannerAccent)
                ForEach(group.segments) { segment in content(segment) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: Double.self) { Double($0.size.height) } action: { contentHeight = $0 }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
    }
}
