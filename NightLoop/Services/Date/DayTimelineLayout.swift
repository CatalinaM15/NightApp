import Foundation

enum DayTimelineLayout {
    static func groups(in segments: [DayTimelineSegment]) -> [DayTimelineGroup] {
        var result: [DayTimelineGroup] = []
        for segment in segments {
            if segment.item != nil, segment.overlapsPrevious, let previous = result.last, previous.range.item != nil {
                result[result.count - 1].segments.append(segment)
            } else {
                result.append(DayTimelineGroup(segments: [segment]))
            }
        }
        return result
    }

    static func weekDays(containing date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
    }

    static func segments(
        for items: [DayTimelineItem], on date: Date, calendar: Calendar = .autoupdatingCurrent
    ) -> [DayTimelineSegment] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        let items = items.filter {
            $0.endDate > $0.startDate && $0.startDate < day.end && $0.endDate > day.start
        }.sorted {
            if $0.startDate != $1.startDate { return $0.startDate < $1.startDate }
            return $0.id < $1.id
        }
        var result: [DayTimelineSegment] = []
        var frontier = day.start
        for item in items {
            let start = max(item.startDate, day.start)
            let end = min(item.endDate, day.end)
            if start > frontier {
                result.append(DayTimelineSegment(id: "gap-before-\(item.id)", item: nil,
                    startDate: frontier, endDate: start, overlapsPrevious: false))
            }
            result.append(DayTimelineSegment(id: "activity-\(item.id)", item: item,
                startDate: start, endDate: end, overlapsPrevious: start < frontier))
            frontier = max(frontier, end)
        }
        if frontier < day.end {
            result.append(DayTimelineSegment(id: "gap-end", item: nil,
                startDate: frontier, endDate: day.end, overlapsPrevious: false))
        }
        return result
    }

    static func currentSegmentID(in segments: [DayTimelineSegment], at now: Date) -> String? {
        segments.first(where: { $0.contains(now) })?.id
    }
}
