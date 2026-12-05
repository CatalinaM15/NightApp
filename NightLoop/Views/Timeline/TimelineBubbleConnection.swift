import Foundation
import CoreGraphics

struct TimelineBubbleConnection: Identifiable {
    let id: String
    let x: CGFloat
    let top: CGFloat
    let height: CGFloat
    let startDate: Date

    static func connections(segments: [DayTimelineSegment], frames: [String: CGRect]) -> [Self] {
        var previous: CGRect?
        var result: [Self] = []
        for segment in segments {
            guard segment.item != nil else { previous = nil; continue }
            guard let frame = frames[segment.id] else { previous = nil; continue }
            if segment.overlapsPrevious, let previous {
                let top = min(previous.maxY, frame.minY) - 8
                let bottom = max(previous.maxY, frame.minY) + 8
                result.append(Self(id: segment.id, x: frame.midX, top: top, height: bottom - top, startDate: segment.startDate))
            }
            previous = frame
        }
        return result
    }
}
