import Foundation
import SwiftData

extension NightLoopSchemaV13 {
    @Model final class ScheduledTaskSchedule {
        @Attribute(.unique) var id: UUID
        var taskID: UUID
        var effectiveDay: Date
        var endsBefore: Date?
        var title: String
        var iconName: String
        var startDate: Date
        var durationMinutes: Int
        var weekdaysMask: Int
        var hour: Int
        var minute: Int

        init(taskID: UUID, draft: ScheduledTaskDraft, effectiveDay: Date, id: UUID = UUID(), calendar: Calendar = .autoupdatingCurrent) {
            self.id = id
            self.taskID = taskID
            self.effectiveDay = effectiveDay
            title = draft.title
            iconName = draft.iconName
            startDate = draft.startDate
            durationMinutes = draft.durationMinutes
            weekdaysMask = draft.repeatWeekdaysMask
            hour = calendar.component(.hour, from: draft.startDate)
            minute = calendar.component(.minute, from: draft.startDate)
        }
    }
}

typealias ScheduledTaskSchedule = NightLoopSchemaV13.ScheduledTaskSchedule
