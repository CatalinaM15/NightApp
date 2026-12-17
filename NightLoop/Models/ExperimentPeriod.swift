import Foundation
import SwiftData

@Model final class ExperimentPeriod {
    @Attribute(.unique) var routineID: UUID
    var startDate: Date
    var archiveRecordID: UUID?
    var durationDays: Int

    init(routineID: UUID, startDate: Date, durationDays: Int) {
        self.routineID = routineID
        self.startDate = Calendar.autoupdatingCurrent.startOfDay(for: startDate)
        self.durationDays = max(1, durationDays)
    }

    var endDate: Date {
        Calendar.autoupdatingCurrent.date(byAdding: .day, value: durationDays - 1, to: startDate) ?? startDate
    }

    static func start(for routine: Routine) -> Date {
        let parts = routine.activePeriodStartedDayKey.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return Calendar.autoupdatingCurrent.startOfDay(for: .now) }
        return Calendar.autoupdatingCurrent.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) ?? .now
    }
}
