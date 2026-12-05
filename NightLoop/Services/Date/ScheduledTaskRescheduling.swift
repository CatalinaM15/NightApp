import Foundation

enum ScheduledTaskRescheduling {
    static func conflicts(for occurrence: ScheduledTaskOccurrence, startingAt start: Date, items: [DayTimelineItem]) -> [DayTimelineItem] {
        let end = start.addingTimeInterval(Double(occurrence.draft.durationMinutes) * 60)
        return items.filter { $0.occurrenceID != occurrence.id && $0.startDate < end && $0.endDate > start }
    }

    static func proposedStart(in segment: DayTimelineSegment, fraction: Double, on date: Date,
                              calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        guard fraction.isFinite, segment.duration > 0,
              let range = calendar.dayRange(containing: date),
              let last = calendar.date(byAdding: .minute, value: -5, to: range.upperBound) else { throw ScheduledTaskError.invalidDate }
        let raw = segment.startDate.addingTimeInterval(segment.duration * min(1, max(0, fraction)))
        guard let minute = calendar.dateInterval(of: .minute, for: raw)?.start else { throw ScheduledTaskError.invalidDate }
        let remainder = Double(calendar.component(.minute, from: raw) % 5) + raw.timeIntervalSince(minute) / 60
        let shift = Int((remainder / 5).rounded()) * 5 - calendar.component(.minute, from: raw) % 5
        guard let snapped = calendar.date(byAdding: .minute, value: shift, to: minute) else { throw ScheduledTaskError.invalidDate }
        return max(range.lowerBound, min(last, snapped))
    }
}
