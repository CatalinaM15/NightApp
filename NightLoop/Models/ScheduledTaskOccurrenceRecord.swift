import Foundation
import SwiftData

extension NightLoopSchemaV13 {
    @Model final class ScheduledTaskOccurrenceRecord {
        @Attribute(.unique) var key: String
        var taskID: UUID
        var dayKey: String
        var completedAt: Date?
        var isSkipped = false
        var overrideStart: Date?
        var overrideTitle = ""
        var overrideIcon = "checklist"
        var overrideDuration = 30

        init(taskID: UUID, dayKey: String) {
            self.taskID = taskID
            self.dayKey = dayKey
            key = "\(taskID.uuidString)-\(dayKey)"
        }
    }
}

typealias ScheduledTaskOccurrenceRecord = NightLoopSchemaV13.ScheduledTaskOccurrenceRecord
