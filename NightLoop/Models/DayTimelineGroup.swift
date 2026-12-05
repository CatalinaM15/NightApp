import Foundation

struct DayTimelineGroup: Identifiable {
    var segments: [DayTimelineSegment]

    var id: String { "group-\(segments[0].id)" }
    var isOverlapping: Bool { segments.count > 1 }
    var range: DayTimelineSegment {
        DayTimelineSegment(id: id, item: segments[0].item, startDate: segments[0].startDate,
                           endDate: segments.map(\.endDate).max()!, overlapsPrevious: false)
    }
    var height: Double { max(range.height, Double(segments.count) * 76) }

    func bubbleBounds(for segment: DayTimelineSegment, height: Double) -> (top: Double, height: Double) {
        let scale = height / range.duration
        let bubbleHeight = min(height, max(46, segment.duration * scale))
        let top = min(height - bubbleHeight, max(0, segment.startDate.timeIntervalSince(range.startDate) * scale))
        return (top, bubbleHeight)
    }
}
